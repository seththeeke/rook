# Bug Tracker

# Running list of bugs

[] - When choosing a workout from a previous workout screen, you get an error but then it still navigates to the builder with a workout details
[x] - (fixed 2026-12-12: shared `scanFullCatalog`/`queryCatalogIndex` follow every page; full catalog cached 5 min per warm Lambda) `queryCatalog` (shared/src/catalogQuery.ts) and `exercise/src/query.ts` scan `repwise-workouts` for catalog rows without following `LastEvaluatedKey`. The table also holds every workout instance, so once it passes ~1 MB (186 KB on 2026-12-12) exercise search and the AI builder will silently miss catalog exercises. Fix: paginate, or keep catalog rows under a queryable key.
