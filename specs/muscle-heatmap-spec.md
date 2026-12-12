# Muscle Heatmap — Spec

Status: **in development**. Backend deployed and catalog backfilled 2026-12-12; iOS in progress.

## Goal

Show which muscles a workout (or a period of training) hits, as a heatmap on a human body figure.

1. **Dashboard widget**: aggregate across completed workouts for the last 30 / 60 / 90 days.
2. **Review Workout screen**: per-workout heatmap under the exercise list, recalculated live as exercises are added, removed, swapped or their sets/reps change.

## Muscle segments (static, client + shared enum)

Upper Chest, Middle Chest, Lower Chest, Front Deltoids, Side Deltoids, Rear Deltoids, Traps, Lats,
Upper Back, Lower Back, Biceps, Triceps, Forearms, Abs, Obliques, Serratus Anterior, Glutes,
Hip Abductors, Hip Flexors, Adductors, Quads, Hamstrings, Calves, Tibialis Anterior.

Color: score 1–100 mapped to a gradient green → yellow → red (red = most intensity).

## Current state (findings)

- `ExerciseCatalogItem` has `muscleGroup` (primary, coarse, feeds `muscleGroup-index` GSI) and
  `muscleGroups: string[]` (coarse, ~25 loose terms: `back`, `core`, `shoulders`, `full body`, `cardio`…).
  165 catalog exercises; 144 `sets_reps`, 21 `duration`.
- `WorkoutExercise` stores one `sets`, `reps`, `weight`, `durationSeconds` per exercise (no per-set rows).
- Review Workout (`ios-app/Rook/Features/Builder/BuilderViews.swift` `ReviewWorkoutView`) runs before the
  workout instance exists; the instance is created on "Start Workout".
- Workouts table has GSI `userId-completedAt-index` (used by metrics-processor and goal helpers).

## Decisions

### D1. Aggregation is computed on demand (no persisted heatmap data)

- The dashboard endpoint queries the user's completed workouts in the window via the
  `userId-completedAt-index` GSI (projection `ALL`, so one paginated query returns full items, no BatchGet),
  loads catalog muscle weights (cached in Lambda memory across warm invocations), and computes in memory.
- Nothing is written. Changing exercise weights or the formula takes effect on the next request; no backfill
  of derived data, no metrics-processor change.
- **Latency must be observable** in the account for this Lambda specifically (see D2).

### D2. Dedicated `heatmap` Lambda; latency via built-in metrics only

- New package `packages/lambdas/heatmap` (`@rook/heatmap`), `NodejsFunction` like the others, hosting both
  endpoints. `heatmap-calculation-service.ts` lives in this package and is used by both handlers.
- Latency is tracked with the default `AWS/Lambda` `Duration` metric for this function (isolated because the
  function serves only this feature). No EMF/custom metrics and no alarm for now.
- Read-only IAM: `repwise-workouts` table + `userId-completedAt-index` GSI.

### D3. Catalog gets a new `muscleTargets` field with an explicit weight on every entry

```ts
// shared/src/enums.ts
export enum HeatmapMuscle { UPPER_CHEST = 'upper_chest', MIDDLE_CHEST = 'middle_chest', /* …all 24 segments */ }

// shared/src/models.ts — ExerciseCatalogItem
muscleTargets?: { muscle: HeatmapMuscle; weight: number }[]; // weight in (0, 1]; primary = 1, secondary = 0.33
```

- Existing `muscleGroup` / `muscleGroups` are **unchanged**: they still drive the `muscleGroup-index` GSI,
  exercise search filters, the AI builder catalog query and the iOS builder.
- Weight is stored on every entry. Current convention: primary = `1`, secondary = `0.33`. Changing the
  secondary default later means re-running the catalog update script (165 rows), not a code change.
- `muscleTargets` is optional on the type so exercises not yet mapped don't break; the service skips them.

### D4. Volume unit is rep-adjusted effective sets

```
muscleLoad[m] = Σ_exercises  effectiveSets(ex) × weight(ex, m)
effectiveSets(ex) = sets × repFactor(reps)        // sets_reps and burnout modalities
repFactor(reps) = reps < 6 ? 0.75 : reps <= 30 ? 1.0 : 0.75
```

- Rationale: set counts have external benchmarks (≈10–20 hard sets per muscle per week), so "red" can be
  anchored to published guidance rather than arbitrary thresholds. The rep factor slightly discounts very
  low and very high rep work.
- `weight` (load lifted) is **not** used; lbs/kg and bodyweight exercises need no special handling.
- `repFactor` bands live as constants in `heatmap-calculation-service.ts`.
- Skipped exercises (`skipped: true`) contribute nothing.

### D5. Duration exercises count as a flat `sets ?? 1` effective sets

- `effectiveSets(ex) = ex.sets ?? 1` for `duration` modality, regardless of `durationSeconds` (no rep factor).
  A 30-minute run and a 60-second plank each count as one set (per logged set) toward their targets.
- Sauna / recovery exercises get an empty `muscleTargets` and therefore contribute nothing.

### D6. Per-workout score is absolute against a fixed weighted-set threshold

- Red (score 100) = **6 weighted effective sets** for a muscle in one workout (`SESSION_TARGET = 6`).
- The threshold applies to the **weighted** load: primary and secondary contributions sum before comparing.
  Example: 3 sets where chest is primary + 6 sets where chest is secondary → `3×1 + 6×0.33 = 4.98` → score 83.
- Secondary weight stays **0.33** (confirmed; not 0.5).
- Scores are clamped to 100. Muscles with zero load are omitted from the response and render neutral gray.
- The full math is documented in **Algorithm** below; it is the contract for `heatmap-calculation-service.ts`.

### D7. Every heatmap has an "i" info affordance with a plain-language explanation + disclaimer

- Both the dashboard widget and the Review Workout heatmap show an `info.circle` button opening a sheet that
  explains, in simple terms, how the score is calculated (sets × how much the exercise works that muscle,
  compared with a fixed amount; for the dashboard, averaged over the period).
- The sheet includes a notice: the heatmap **is not a recommendation**; it only reflects volume over time
  against a fixed threshold, and users should do what is comfortable for their body.
- Exact copy is in **UX copy** below.

### D8. Aggregate score = mean weekly weighted sets against a weekly target of 10

- The 30/60/90 window is converted to a weekly rate so all three ranges are directly comparable.
- Red (score 100) = **10 weighted effective sets per muscle per week** (`WEEKLY_TARGET = 10`, the bottom of
  the commonly cited 10–20 sets/week productive range).
- Weeks with no training lower the average (intended: it reflects actual volume over time).

### D9. Endpoints (both on the `heatmap` Lambda, Cognito JWT auth, routes added in `rook-stack.ts`)

**`GET /heatmap/me`**: dashboard; all three windows in one response.

- One paginated query on `userId-completedAt-index` for the last 90 days (`status = completed` filtered in
  code); 30 and 60 are computed from the same items.

```json
{
  "generatedAt": "2026-12-12T15:04:05.000Z",
  "weeklyTarget": 10,
  "ranges": {
    "30": { "days": 30, "workoutCount": 9,  "muscles": [{ "muscle": "middle_chest", "score": 100, "weeklySets": 11.2 }] },
    "60": { "days": 60, "workoutCount": 17, "muscles": [ ... ] },
    "90": { "days": 90, "workoutCount": 24, "muscles": [ ... ] }
  }
}
```

**`POST /heatmap/workout`**: Review Workout; stateless (the instance does not exist yet).

```json
// request
{ "exercises": [{ "exerciseId": "chest-barbell-bench-press", "modality": "sets_reps",
                  "sets": 3, "reps": 8, "durationSeconds": null, "skipped": false }] }
// response
{ "sessionTarget": 6,
  "muscles": [{ "muscle": "middle_chest", "score": 100, "weightedSets": 6.0 }],
  "unmappedExerciseIds": [] }
```

- Validation: `exercises` is an array of 0–50 items; `exerciseId` string required; numeric fields
  non-negative. Empty list → `muscles: []`. 400 on malformed input.
- Unknown exercise IDs and catalog exercises **without** a `muscleTargets` attribute contribute nothing and are
  listed in `unmappedExerciseIds` (so gaps in the backfill are visible). An explicit `muscleTargets: []`
  (e.g. sauna) is intentional and is not reported as unmapped.
- `muscles` lists only muscles with load > 0, sorted by score descending; `weeklySets` / `weightedSets` are
  rounded to 2 decimals.
- Client calls this on every change to the exercise list or sets/reps/duration, debounced ~400 ms; it keeps
  showing the previous heatmap while a request is in flight.

**Catalog loading**: the Lambda BatchGets only the exercise IDs it needs (`EXERCISE#<id>`/`METADATA`,
projecting `exerciseId, modality, muscleTargets`) and caches each one in module memory for 15 minutes, so catalog
weight updates are picked up without a redeploy. (It deliberately avoids scanning the workouts table, which also
holds every workout instance.)

### D10. Backfill from a hand-authored, reviewed mapping file

- `packages/lambdas/exercise/scripts/muscle-targets.json`: `{ "<exerciseId>": [{ "muscle": "upper_chest", "weight": 1 }, …] }`
  for all 165 catalog exercises, authored per exercise (not derived mechanically from the coarse groups) and
  reviewed in the PR diff. Exercises can have multiple primaries (e.g. compound / full-body moves).
  Recovery (sauna) maps to `[]`.
- The same targets are merged into `full-exercise-database.json` and `catalog-minimal.json` so fresh seeds
  carry them.
- `packages/lambdas/exercise/scripts/backfill-muscle-targets.cjs` (pattern of `correct-logged-exercise.cjs`):
  - Dry run by default: prints per-exercise before/after `muscleTargets`; writes nothing.
  - `--apply`: saves a backup of the current catalog items to a printed folder first, then `UpdateItem`
    `SET muscleTargets = :t` per exercise (touches no other attribute, so the GSI is unaffected).
  - Reports catalog rows in DynamoDB missing from the mapping, and mapping entries with no catalog row.
  - Validates every muscle against `HeatmapMuscle` and every weight in `(0, 1]` before writing.
  - Running it with `--apply` against production is an owner action (asked before running).

### D11. iOS body figure: original vector paths, front and back side by side

- A reusable `MuscleHeatmapView` (RookKit UI layer) shows **front and back figures side by side**, a
  green → yellow → red legend, and the `info.circle` button (D7). The same view is used on the dashboard and on Review Workout.
- Each of the 24 muscles is an original SwiftUI `Shape` built from path data authored in-repo (no third-party
  body-map assets or dependencies). Muscles visible from both sides (e.g. side delts, forearms, calves) are
  drawn in both figures with the same color. A static `HeatmapMuscle` → display name / front/back region
  table lives in RookKit alongside the paths.
- Fill: score color per algorithm §6; muscles absent from the response are neutral gray (`Theme.border` tone).
- Tap a muscle → small callout with name, score and sets (`weeklySets` on dashboard, `weightedSets` on review).
- Accessibility: each muscle shape is an accessibility element ("Middle chest, score 100, 11.2 sets per week");
  untrained muscles read "not trained".

### D12. Placement, default range, states

- **Dashboard**: card titled "Muscle Focus" placed after the Week strip:
  Stats → Personal Records → Week → **Muscle Focus** → Recent Exercises → Recent Workouts.
  Segmented picker `30d | 60d | 90d`, default 30d, last choice persisted (`@AppStorage`). Footer:
  "N workouts · target 10 sets/week". Fetched alongside the other dashboard data; its failure does not fail
  the dashboard. The card shows its own inline error with a retry button.
- **Review Workout**: a new section directly **after the exercise list**, above the AI replace / "Add more
  exercises" actions. No range picker; footer: "Red = 6 weighted sets in this workout".
- **Empty states**: dashboard with 0 workouts in range shows a gray figure with "No completed workouts in the
  last N days". Review with 0 mapped exercises shows a gray figure with no message.
- **Loading**: dashboard card skeleton on first load; Review keeps the previous colors while a debounced
  request is in flight (no flicker).
- **Demo mode** (`ios-app/Rook/App/DemoMode.swift`): returns fixture responses for both endpoints.

## Algorithm

Notation: `M` = the 24 heatmap muscles. For a catalog exercise `e`, `w(e, m) ∈ [0, 1]` is the stored weight
for muscle `m` (0 if `m` is not in `e.muscleTargets`).

**1. Effective sets of one workout exercise `x`** (exercise `e = x.exerciseId`):

```
if x.skipped or e has no muscleTargets:      S(x) = 0
else if x.modality == duration:              S(x) = x.sets ?? 1
else (sets_reps, burnout):                   S(x) = (x.sets ?? 0) × r(x.reps)

r(reps) = 0.75   if reps < 6
          1.0    if 6 ≤ reps ≤ 30
          0.75   if reps > 30
          1.0    if reps is missing
```

**2. Load of muscle `m` in workout `W`:**

```
L(W, m) = Σ_{x ∈ W.exercises}  S(x) × w(e_x, m)
```

**3. Per-workout score** (Review Workout):

```
score(W, m) = min(100, round(100 × L(W, m) / SESSION_TARGET))     SESSION_TARGET = 6
if L(W, m) = 0, m is omitted (rendered gray); otherwise score is at least 1
```

Worked example: Bench Press 3×8 (Middle Chest 1, Front Delts 0.33, Triceps 0.33)
+ Push-ups 3×15 (Middle Chest 1, Triceps 0.33) + Dumbbell Curl 3×4 (Biceps 1, Forearms 0.33):
`L(Middle Chest) = 3 + 3 = 6 → 100`; `L(Triceps) = 0.99 + 0.99 = 1.98 → 33`;
`L(Front Delts) = 0.99 → 17`; `L(Biceps) = 3 × 0.75 = 2.25 → 38`; `L(Forearms) = 2.25 × 0.33 = 0.74 → 12`.

**4. Aggregate score over a window of `D ∈ {30, 60, 90}` days** (dashboard):

```
window      = [now − D days, now]        (UTC, compared against completedAt)
𝒲           = user's workouts with status = completed and completedAt ∈ window
T(m)        = Σ_{W ∈ 𝒲} L(W, m)                    total weighted sets over the window
weekly(m)   = T(m) / (D / 7)                         mean weighted sets per week
score(m)    = min(100, round(100 × weekly(m) / WEEKLY_TARGET))      WEEKLY_TARGET = 10
if T(m) = 0, m is omitted (rendered gray); otherwise score is at least 1
```

Worked example (D = 30, so D/7 ≈ 4.29 weeks): 8 workouts each giving Middle Chest 6 → `T = 48`,
`weekly = 11.2 → 100`. The same 8 workouts give Triceps 1.98 each → `T = 15.84`, `weekly = 3.7 → 37`.
Over D = 90 with no further training, Middle Chest drops to `48 / 12.86 = 3.7 → 37`.

**5. Constants** (all in `heatmap-calculation-service.ts`):
`SESSION_TARGET = 6`, `WEEKLY_TARGET = 10`, rep-factor bands `<6 → 0.75`, `6–30 → 1.0`, `>30 → 0.75`.
Muscle weights live on catalog items (primary `1`, secondary `0.33`).

**6. Color mapping** (client): score `s ∈ [1, 100]` → linear interpolation green (`s = 1`) → yellow
(`s = 50`) → red (`s = 100`). Omitted muscles render neutral gray.

## UX copy

Info sheet (title: **"How this heatmap works"**):

> Each exercise works some muscles a lot (main muscles) and others a little (helper muscles). We count your
> sets for every exercise: a set counts fully toward its main muscles and about one third toward its helper
> muscles. Very low-rep (under 6) and very high-rep (over 30) sets count a bit less.
>
> **This workout:** a muscle turns fully red at 6 counted sets in the workout.
>
> **Last 30 / 60 / 90 days:** we add up the counted sets for each muscle, divide by the number of weeks, and
> a muscle turns fully red at 10 counted sets per week on average. Weeks off lower the average.
>
> Gray means the muscle wasn't trained.

Notice (visually distinct, footnote style, at the bottom of the sheet):

> This heatmap is not a recommendation. It only shows your training volume over time compared with a fixed
> amount. Do what feels comfortable and right for your body.

The sheet shows only the section relevant to where it was opened (workout vs. period), plus the shared
first paragraph and the notice.

## Implementation plan

**Shared (`packages/lambdas/shared/src`)**
- `enums.ts`: `HeatmapMuscle` (24 values, snake_case).
- `models.ts`: `MuscleTarget { muscle: HeatmapMuscle; weight: number }`; `ExerciseCatalogItem.muscleTargets?`;
  response types `WorkoutHeatmapResponse`, `DashboardHeatmapResponse`, `HeatmapMuscleScore`.

**Backend (`packages/lambdas/heatmap`, new `@rook/heatmap`)**
- `src/heatmap-calculation-service.ts`: pure functions, no I/O: `effectiveSets`, `repFactor`,
  `workoutLoad(exercises, targetsById)`, `scoreWorkout(load)`, `scoreWindow(workouts, days, now)`, and the
  constants. Implements the **Algorithm** section exactly.
- `src/catalog.ts`: module-level `exerciseId → muscleTargets` cache (15 min TTL), loaded from the catalog.
- `src/index.ts`: routes `GET /heatmap/me` and `POST /heatmap/workout`; GSI query for the last 90 days.
  `POST /heatmap/plan` (workout plans, see [workout-plan.md](workout-plan.md)) shares the same calculation.
- CDK (`rook-stack.ts`): new `NodejsFunction`, read-only grants on `repwise-workouts` (+ index), two
  `api.addRoute(…, true)` calls.

**Catalog**
- `exercise/scripts/muscle-targets.json`, updated seed JSONs, `backfill-muscle-targets.cjs` (D10).

**iOS (`ios-app/`)**
- RookModels: `HeatmapMuscle`, response models. RookNetworking: `Endpoint.dashboardHeatmap`,
  `Endpoint.workoutHeatmap`.
- RookFeatures: dashboard model loads heatmap; `BuilderModel` debounces heatmap requests on exercise changes.
- UI: `MuscleHeatmapView` (figure paths, legend, callout, info sheet), `MuscleFocusCard` on the dashboard,
  heatmap section in `ReviewWorkoutView`.
- Unit tests: decoding fixtures; score → color mapping.

**Docs**: route list in `backend-spec.md`; mention in README feature list after release.

## Testing

- **Calculation service**: the repo has no unit-test setup. Add a small Vitest suite inside
  `packages/lambdas/heatmap` for the pure service (rep factor bands, duration, skipped, clamping, omission of
  zero-load muscles, the worked examples above, window boundaries). It needs no AWS access.
- **Integration** (`packages/integration-tests/src/tests/10-heatmap.test.ts`, run against the deployed API
  only with permission): POST with known catalog exercises returns expected muscles/scores; validation 400s;
  GET returns three ranges whose `workoutCount` is non-decreasing 30 ≤ 60 ≤ 90.
- **Latency**: watch `AWS/Lambda Duration` (p50/p95) for the heatmap function after release (D2).
  Baseline at first deploy (2026-12-12, 512 MB, most active account with 18 workouts in 90 days):
  cold start ≈ 610 ms (344 ms init), warm `GET /heatmap/me` ≈ 165 ms, warm `POST /heatmap/workout` ≈ 86 ms.

## Rollout

1. Ship shared types + `heatmap` Lambda + routes (deploy via `/deploy-stack`).
2. Run the backfill dry run, review, then `--apply` (owner approval).
3. Verify with `POST /heatmap/workout` and `GET /heatmap/me` for a real account.
4. Ship the iOS build. Older app builds are unaffected (new endpoints and a new optional catalog field only).

## Out of scope

- Heatmap on completed-workout detail / history screens (the POST endpoint could support it later).
- Using lifted weight (tonnage) or per-set data; per-user targets; custom weights per user.
- Custom metrics (EMF) and alarms; persisted or cached aggregates.

## Open questions

None. All resolved.
