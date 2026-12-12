import { QueryCommand, ScanCommand } from '@aws-sdk/lib-dynamodb';
import { WORKOUTS_TABLE, ddb } from './ddb';
import type { ExerciseCatalogItem } from './models';

const EXERCISE_PK_PREFIX = 'EXERCISE#';
const METADATA_SK = 'METADATA';

export interface QueryCatalogParams {
  muscleGroup?: string;
  muscleGroups?: string[];
  search?: string;
  modality?: string;
  /** Filter to exercises that have at least one of these equipment types in their equipment array. */
  equipmentTypes?: string[];
  limit?: number;
}

function filterByEquipment(
  items: ExerciseCatalogItem[],
  equipmentTypes?: string[]
): ExerciseCatalogItem[] {
  if (!equipmentTypes?.length) return items;

  /**
   * Gym equipment categories (stored on Gym) must be mapped to the catalog's
   * `equipment[]` token vocabulary (e.g. `free_weights` -> `barbell`).
   *
   * Also supports passing catalog tokens directly (e.g. `barbell` stays `barbell`).
   */
  const toCatalogTokens = (raw: string): string[] => {
    const t = raw.toLowerCase();
    switch (t) {
      // Gym categories (from packages/web/src/constants/equipment.ts)
      case 'dumbbells':
        return ['dumbbell'];
      case 'free_weights':
        return ['barbell'];
      case 'cables':
        return ['cable'];
      case 'weight_rack':
        // Catalog currently doesn't appear to store an explicit "rack/bench" token.
        // Treat "weight rack" as free weights so common rack-derived movements (barbell) remain included.
        return ['barbell'];
      case 'cardio':
        return ['cardio'];
      case 'machines':
        return ['machine'];
      default:
        // If the caller already provided catalog tokens, keep them as-is.
        return [t];
    }
  };

  const set = new Set(
    equipmentTypes.flatMap((t) => toCatalogTokens(String(t)))
  );
  return items.filter((i) => {
    const eq = (i.equipment ?? []) as string[];
    return eq.some((e) => set.has(String(e).toLowerCase()));
  });
}

const isCatalogItem = (i: Record<string, unknown>) =>
  i.SK === METADATA_SK && String(i.PK).startsWith(EXERCISE_PK_PREFIX);

/**
 * Catalog rows from a catalog GSI (`muscleGroup-index` or `equipment-index`), following every page.
 */
export async function queryCatalogIndex(
  indexName: 'muscleGroup-index' | 'equipment-index',
  value: string
): Promise<ExerciseCatalogItem[]> {
  const keyName = indexName === 'muscleGroup-index' ? 'muscleGroup' : 'equipmentPrimary';
  const items: ExerciseCatalogItem[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const out = await ddb.send(
      new QueryCommand({
        TableName: WORKOUTS_TABLE,
        IndexName: indexName,
        KeyConditionExpression: '#k = :v',
        ExpressionAttributeNames: { '#k': keyName },
        ExpressionAttributeValues: { ':v': value },
        ExclusiveStartKey: lastKey,
      })
    );
    items.push(...((out.Items ?? []).filter(isCatalogItem) as ExerciseCatalogItem[]));
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  return items;
}

/** The full catalog is cached per warm Lambda: the scan reads the whole workouts table (catalog + workouts). */
const FULL_CATALOG_TTL_MS = 5 * 60 * 1000;
let fullCatalogCache: { items: ExerciseCatalogItem[]; expiresAt: number } | undefined;

/**
 * Every catalog row. The catalog shares `repwise-workouts` with workout instances (and plans), so the Scan
 * must follow `LastEvaluatedKey`: a single page (1 MB) would silently drop exercises once the table grows.
 */
export async function scanFullCatalog(now = Date.now()): Promise<ExerciseCatalogItem[]> {
  if (fullCatalogCache && fullCatalogCache.expiresAt > now) return fullCatalogCache.items;
  const items: ExerciseCatalogItem[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const out = await ddb.send(
      new ScanCommand({
        TableName: WORKOUTS_TABLE,
        FilterExpression: 'begins_with(PK, :prefix) AND SK = :sk',
        ExpressionAttributeValues: { ':prefix': EXERCISE_PK_PREFIX, ':sk': METADATA_SK },
        ExclusiveStartKey: lastKey,
      })
    );
    items.push(...((out.Items ?? []) as ExerciseCatalogItem[]));
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  fullCatalogCache = { items, expiresAt: now + FULL_CATALOG_TTL_MS };
  return items;
}

/**
 * Query exercise catalog by muscle group(s) or full scan with optional filters.
 * Used by AI Lambda for candidate set; mirrors exercise Lambda query logic.
 */
export async function queryCatalog(
  params: QueryCatalogParams
): Promise<ExerciseCatalogItem[]> {
  if (params.muscleGroup) {
    let items = await queryCatalogIndex('muscleGroup-index', params.muscleGroup);
    items = filterByEquipment(items, params.equipmentTypes);
    return items.slice(0, params.limit ?? 100);
  }
  if (params.muscleGroups?.length) {
    const all: ExerciseCatalogItem[] = [];
    for (const mg of params.muscleGroups) {
      const items = await queryCatalogIndex('muscleGroup-index', mg);
      for (const item of items) {
        if (!all.some((e) => e.exerciseId === item.exerciseId)) all.push(item);
      }
    }
    let filtered = filterByEquipment(all, params.equipmentTypes);
    return filtered.slice(0, params.limit ?? 100);
  }
  let items = [...(await scanFullCatalog())];
  if (params.search?.trim()) {
    const q = params.search.trim().toLowerCase();
    items = items.filter((i) => i.name?.toLowerCase().includes(q));
  }
  if (params.modality) {
    items = items.filter((i) => i.modality === params.modality);
  }
  items = filterByEquipment(items, params.equipmentTypes);
  const limit = params.limit ?? 100;
  return items.slice(0, limit);
}
