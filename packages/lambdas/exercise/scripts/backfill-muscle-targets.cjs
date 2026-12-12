/**
 * Backfills `muscleTargets` (weighted heatmap muscles) onto catalog exercises from muscle-targets.json.
 * See specs/muscle-heatmap-spec.md (D3, D10).
 *
 * Dry run by default: prints each change and writes nothing. Pass --apply to write. Before writing it
 * saves the current catalog items to a backup folder (printed) so the change can be reverted.
 * Only the `muscleTargets` attribute is written (UpdateItem SET, conditional on the row existing), so
 * the muscleGroup/equipment GSIs and every other field are untouched.
 *
 * Requires @rook/shared to be built (`pnpm --filter @rook/shared build`) for the HeatmapMuscle enum.
 *
 * Usage (from packages/lambdas/exercise):
 *   node scripts/backfill-muscle-targets.cjs [--apply]
 *   WORKOUTS_TABLE defaults to repwise-workouts; AWS_REGION to us-east-1.
 */
const { mkdirSync, readFileSync, writeFileSync } = require('fs');
const { join } = require('path');
const { tmpdir } = require('os');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, ScanCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const { HeatmapMuscle } = require('@rook/shared');

const REGION = process.env.AWS_REGION || 'us-east-1';
const WORKOUTS_TABLE = process.env.WORKOUTS_TABLE || 'repwise-workouts';
const apply = process.argv.includes('--apply');

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({ region: REGION }), {
  marshallOptions: { removeUndefinedValues: true },
});

function loadMapping() {
  const mapping = JSON.parse(readFileSync(join(__dirname, 'muscle-targets.json'), 'utf-8'));
  const valid = new Set(Object.values(HeatmapMuscle));
  const errors = [];
  for (const [id, targets] of Object.entries(mapping)) {
    if (!Array.isArray(targets)) {
      errors.push(`${id}: targets must be an array`);
      continue;
    }
    const seen = new Set();
    for (const t of targets) {
      if (!valid.has(t.muscle)) errors.push(`${id}: unknown muscle "${t.muscle}"`);
      if (typeof t.weight !== 'number' || !(t.weight > 0 && t.weight <= 1)) {
        errors.push(`${id}: weight for ${t.muscle} must be in (0, 1], got ${t.weight}`);
      }
      if (seen.has(t.muscle)) errors.push(`${id}: duplicate muscle ${t.muscle}`);
      seen.add(t.muscle);
    }
  }
  if (errors.length) {
    console.error('muscle-targets.json is invalid:\n  ' + errors.join('\n  '));
    process.exit(1);
  }
  return mapping;
}

async function scanCatalog() {
  const items = [];
  let lastKey;
  do {
    const out = await ddb.send(
      new ScanCommand({
        TableName: WORKOUTS_TABLE,
        FilterExpression: 'begins_with(PK, :prefix) AND SK = :sk',
        ExpressionAttributeValues: { ':prefix': 'EXERCISE#', ':sk': 'METADATA' },
        ExclusiveStartKey: lastKey,
      })
    );
    items.push(...(out.Items ?? []));
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  return items;
}

const fmt = (targets) =>
  targets === undefined
    ? '(none)'
    : targets.length === 0
      ? '[]'
      : targets.map((t) => `${t.muscle}${t.weight === 1 ? '' : `×${t.weight}`}`).join(', ');

async function main() {
  const mapping = loadMapping();
  const catalog = await scanCatalog();
  console.log(`Table ${WORKOUTS_TABLE}: ${catalog.length} catalog rows; mapping has ${Object.keys(mapping).length} entries.\n`);

  const catalogIds = new Set(catalog.map((i) => i.exerciseId));
  const missingFromMapping = catalog.filter((i) => !(i.exerciseId in mapping)).map((i) => i.exerciseId);
  const missingFromCatalog = Object.keys(mapping).filter((id) => !catalogIds.has(id));

  const changes = [];
  for (const item of catalog) {
    const next = mapping[item.exerciseId];
    if (next === undefined) continue;
    if (JSON.stringify(item.muscleTargets) === JSON.stringify(next)) continue;
    changes.push({ item, next });
    console.log(`${item.exerciseId} (${item.name})\n  before: ${fmt(item.muscleTargets)}\n  after:  ${fmt(next)}`);
  }

  console.log(`\n${changes.length} rows to update; ${catalog.length - missingFromMapping.length - changes.length} already up to date.`);
  if (missingFromMapping.length) {
    console.log(`WARNING: ${missingFromMapping.length} catalog rows have no mapping (left unchanged): ${missingFromMapping.join(', ')}`);
  }
  if (missingFromCatalog.length) {
    console.log(`Note: ${missingFromCatalog.length} mapping entries have no catalog row (ignored): ${missingFromCatalog.join(', ')}`);
  }

  if (!apply) {
    console.log('\nDRY RUN: nothing was written. Re-run with --apply to make these changes.');
    return;
  }
  if (changes.length === 0) return;

  const backupDir = join(tmpdir(), 'rook-muscle-targets', new Date().toISOString().replace(/[:.]/g, '-'));
  mkdirSync(backupDir, { recursive: true });
  writeFileSync(join(backupDir, 'backup.json'), JSON.stringify(changes.map((c) => c.item), null, 2));
  console.log(`\nBackup of original catalog rows: ${join(backupDir, 'backup.json')}`);

  for (const { item, next } of changes) {
    await ddb.send(
      new UpdateCommand({
        TableName: WORKOUTS_TABLE,
        Key: { PK: item.PK, SK: item.SK },
        UpdateExpression: 'SET muscleTargets = :t',
        ConditionExpression: 'attribute_exists(PK)',
        ExpressionAttributeValues: { ':t': next },
      })
    );
  }
  console.log(`Updated ${changes.length} rows.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
