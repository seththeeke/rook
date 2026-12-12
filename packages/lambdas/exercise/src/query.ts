import {
  queryCatalogIndex,
  scanFullCatalog,
  type ExerciseCatalogItem,
} from '@rook/shared';

export interface QueryExercisesParams {
  muscleGroup?: string;
  equipment?: string;
  modality?: string;
  search?: string;
}

/** Catalog search for GET /exercises. All reads follow every page (shared helpers in @rook/shared). */
export async function queryExercises(
  params: QueryExercisesParams
): Promise<ExerciseCatalogItem[]> {
  if (params.muscleGroup) return queryCatalogIndex('muscleGroup-index', params.muscleGroup);
  if (params.equipment) return queryCatalogIndex('equipment-index', params.equipment);
  let items = [...(await scanFullCatalog())];
  if (params.search?.trim()) {
    const q = params.search.trim().toLowerCase();
    items = items.filter((i) => i.name?.toLowerCase().includes(q));
  }
  if (params.modality) {
    items = items.filter((i) => i.modality === params.modality);
  }
  return items;
}
