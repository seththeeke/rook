import { BatchGetCommand } from '@aws-sdk/lib-dynamodb';
import { ddb, WORKOUTS_TABLE, type MuscleTarget } from '@rook/shared';
import type { CatalogLookup, CatalogMuscleInfo } from './heatmap-calculation-service';

/** Catalog rows rarely change; a short TTL picks up backfilled weights without a redeploy. */
const CACHE_TTL_MS = 15 * 60 * 1000;
const BATCH_GET_LIMIT = 100;
const MAX_ATTEMPTS = 5;

interface CacheEntry {
  info: CatalogMuscleInfo | undefined;
  expiresAt: number;
}

const cache = new Map<string, CacheEntry>();

/**
 * Loads modality + muscleTargets for the given exercise IDs (BatchGet on `EXERCISE#<id>`/`METADATA`),
 * served from a module-level cache across warm invocations. Unknown IDs map to undefined.
 */
export async function loadCatalog(exerciseIds: Iterable<string>, now = Date.now()): Promise<CatalogLookup> {
  const ids = [...new Set(exerciseIds)].filter((id) => id.length > 0);
  const missing = ids.filter((id) => {
    const hit = cache.get(id);
    return !hit || hit.expiresAt <= now;
  });

  for (let i = 0; i < missing.length; i += BATCH_GET_LIMIT) {
    const chunk = missing.slice(i, i + BATCH_GET_LIMIT);
    const found = await batchGet(chunk);
    for (const id of chunk) cache.set(id, { info: found.get(id), expiresAt: now + CACHE_TTL_MS });
  }

  const lookup = new Map<string, CatalogMuscleInfo>();
  for (const id of ids) {
    const info = cache.get(id)?.info;
    if (info) lookup.set(id, info);
  }
  return lookup;
}

async function batchGet(ids: string[]): Promise<Map<string, CatalogMuscleInfo>> {
  const found = new Map<string, CatalogMuscleInfo>();
  let keys: Record<string, unknown>[] = ids.map((id) => ({ PK: `EXERCISE#${id}`, SK: 'METADATA' }));
  for (let attempt = 0; keys.length > 0; attempt++) {
    if (attempt >= MAX_ATTEMPTS) throw new Error(`catalog BatchGet left ${keys.length} unprocessed keys`);
    if (attempt > 0) await new Promise((r) => setTimeout(r, 50 * 2 ** attempt));
    const out = await ddb.send(
      new BatchGetCommand({
        RequestItems: {
          [WORKOUTS_TABLE]: {
            Keys: keys,
            ProjectionExpression: 'exerciseId, modality, muscleTargets',
          },
        },
      })
    );
    for (const item of out.Responses?.[WORKOUTS_TABLE] ?? []) {
      found.set(String(item.exerciseId), {
        modality: item.modality as string | undefined,
        muscleTargets: item.muscleTargets as MuscleTarget[] | undefined,
      });
    }
    keys = (out.UnprocessedKeys?.[WORKOUTS_TABLE]?.Keys ?? []) as Record<string, unknown>[];
  }
  return found;
}
