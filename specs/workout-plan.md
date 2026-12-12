# Workout Plans: Spec

Status: **in development**: backend deployed 2026-12-12; iOS UI built behind `FeatureFlags.workoutPlans`
(`ios-app/Rook/App/FeatureFlags.swift`, currently `true`). Design questions resolved 2026-12-12 (P1–P6). Builds on
[muscle-heatmap-spec.md](muscle-heatmap-spec.md) (heatmap math, endpoints, iOS components).

## Goal

Introduce a new primitive, the **Workout Plan**: a way to *simulate* what you might train over a period of time.
A plan is a named set of fully composed workouts, each scheduled on days of the week (e.g. Push on Mon/Wed/Fri,
Pull on Tue/Thu), with a start and end date. While a plan is being built, a **30-day muscle heatmap** updates
live to show the coverage that schedule would produce.

v1 scope:

- Create a plan from the existing **+** (New Workout) screen.
- View saved plans from the **Profile** screen (a list, then a plan detail with its heatmap).
- Edit a plan (from its detail screen) and delete a plan (swipe in the list, or from the detail screen) (P5).
- Plans are not executed, tracked, or scheduled into the calendar. They don't create workout instances, affect
  metrics, goals, streaks, or the feed.

## Concepts

| Term | Meaning |
|------|---------|
| **Plan** | `name`, `startDate`, `endDate`, and one or more plan workouts (P6). |
| **Plan workout** | A named workout (e.g. "Push") made of exercises (same shape as `WorkoutExercise`: exerciseId, modality, sets, reps, durationSeconds), plus a **schedule**. |
| **Schedule** | Either **assigned days**: a set of weekdays (Mon–Sun), or **frequency**: N times per week (1–7) without fixed days (P2). |
| **Occurrence** | One simulated session of a plan workout on a specific date within the plan. |

Dates are calendar day keys (`YYYY-MM-DD`) in the user's local calendar, like other day fields in the app, so a
plan never shifts across time zones.

## Data model

Plans reuse the **`repwise-workouts`** table (no new table) as a two-level hierarchy under the user's partition:

| Item | PK | SK |
|------|----|----|
| Plan header | `USER#<userId>` | `PLAN#<planId>` |
| Plan workout | `USER#<userId>` | `PLAN#<planId>#WORKOUT#<orderIndex, 2 digits>#<planWorkoutId>` |

```ts
// shared/src/models.ts
interface WorkoutPlan {            // header row
  PK: string; SK: string;
  planId: string;
  ownerId: string;                 // NOT `userId`: see "Table safety"
  name: string;                    // 1–60 chars
  startDate: string;               // YYYY-MM-DD
  endDate: string;                 // YYYY-MM-DD, ≥ startDate, ≤ startDate + 365 days
  workoutCount: number;
  createdAt: string; updatedAt: string;
}

interface PlanWorkout {            // child row, one per plan workout
  PK: string; SK: string;
  planId: string;
  planWorkoutId: string;
  orderIndex: number;
  name: string;                    // e.g. "Push", 1–40 chars
  schedule:
    | { type: 'days'; days: Weekday[] }          // Weekday = 'mon' | 'tue' | … | 'sun', 1–7 unique
    | { type: 'frequency'; timesPerWeek: number }; // 1–7
  exercises: PlanExercise[];       // 1–50; { exerciseId, exerciseName, modality, sets?, reps?, durationSeconds?, orderIndex }
}
```

**Why `USER#<userId>` as the partition rather than `PK: PLAN#<planId>`** (the suggestion in the request):

- Listing a user's plans is one `Query(PK = USER#id, begins_with(SK, 'PLAN#'))`, with no new GSI.
- Fetching one plan with all its workouts is one `Query(begins_with(SK, 'PLAN#<planId>'))`; the header sorts first.
- Ownership is enforced by the key itself (the partition comes from the JWT `sub`).
- **Account deletion is free:** `cleanup-user-data` already deletes every `USER#<userId>` row in the workouts
  table.
- It mirrors workout instances (`USER#<userId>` / `WORKOUT#…`), and the `PLAN#` prefix never collides with the
  `WORKOUT#` prefix the workout list queries use.

Writes use `TransactWriteItems` (header + ≤ 45 children; see P6 for the ceiling), so a plan is never
half-saved. Editing (P5) puts the header and every workout row and deletes rows for removed workouts, all in one
transaction (≤ 1 + 45 + 45 items).

### Table safety (shared table)

The workouts table has a stream and three GSIs, so plan rows must stay invisible to them:

- **Stream / metrics-processor** only acts on `MODIFY` where `status` becomes `completed`. Plan rows have
  **no `status` attribute**.
- **`userId-completedAt-index`** (heatmap, goals, metrics): plan rows carry **`ownerId`, not `userId`**, and no
  `completedAt`, so they are never indexed there.
- **`muscleGroup-index` / `equipment-index`** (catalog): plan rows never carry `muscleGroup` or
  `equipmentPrimary` attributes (exercise snapshots stay nested in the `exercises` list).
- The unpaginated catalog Scan (see bug tracker) reads the whole table's first 1 MB page; plan rows add to the
  table size and bring that bug closer. Fix that bug before or with this feature.

## Heatmap: 30-day plan coverage

Reuses `heatmap-calculation-service.ts` with **no change to the existing math**. A plan is expanded into the
workouts it would produce in its first 30 days, then scored exactly like the dashboard's 30-day window
(mean weekly weighted sets against `WEEKLY_TARGET = 10`), so a plan's heatmap is directly comparable with the
dashboard's "30d" heatmap of what you actually did.

```
window      = [startDate, startDate + 30 days) ∩ [startDate, endDate]          (D = 30)
occurrences(pw):
  days schedule:       every date in window whose weekday ∈ pw.schedule.days
  frequency schedule:  timesPerWeek × (window length in days / 7)   (fractional; no fixed dates)
T(m)        = Σ_pw  occurrences(pw) × L(pw, m)                                  (L = per-workout load, Algorithm §2)
weekly(m)   = T(m) / (30 / 7)
score(m)    = min(100, round(100 × weekly(m) / WEEKLY_TARGET))
```

- The window is always 30 days, even for a shorter plan, so a 2-week plan shows as lower coverage. This is
  deliberate: it matches the dashboard's 30-day reading (P4).
- New pure function `calculatePlanHeatmap(planWorkouts, catalog, startDate, endDate)` in the service, unit
  tested with worked examples (Push M/W/F + Pull T/Th over 30 days).

Worked example: Push (Bench 3×8 → Middle Chest 3) on Mon/Wed/Fri starting on a Monday. A 30-day window holds 13
Mon/Wed/Fri dates, so `T(Middle Chest) = 39`, `weekly = 39 / 4.29 = 9.1` → score **91**.

## API

| Method & path | Lambda | Purpose |
|---------------|--------|---------|
| `POST /heatmap/plan` | `heatmap` | Stateless 30-day heatmap of a draft or saved plan (body = plan content). Used live while building. |
| `POST /plans` | `plans` (new) | Create a plan (header + workouts) in one transaction. Returns the plan. |
| `GET /plans` | `plans` | The user's plans (headers only, newest `startDate` first). |
| `GET /plans/{planId}` | `plans` | One plan with its workouts. 404 if not the caller's. |
| `PUT /plans/{planId}` | `plans` | Replace a plan (header + all workouts) in one transaction; deletes removed workout rows (P5). |
| `DELETE /plans/{planId}` | `plans` | Delete a plan and its workouts (P5). 404 if not the caller's. |

- `POST /heatmap/plan` request: `{ startDate, endDate, workouts: [{ schedule, exercises: [...] }] }`; response
  `{ weeklyTarget, days: 30, sessionCount, muscles: [{ muscle, score, weeklySets }], unmappedExerciseIds }`.
  Validation: 1–45 workouts (P6), 1–50 exercises each, dates valid. Same debounce pattern as Review Workout.
- The saved plan detail screen also calls `POST /heatmap/plan` with the plan's content, so there is one
  calculation path and nothing about the heatmap is stored (D1 of the heatmap spec: weight/formula changes apply
  immediately).
- New `packages/lambdas/plans` Lambda (one Lambda per domain), read/write on `repwise-workouts`; routes added
  in `rook-stack.ts`.
- `cleanup-user-data` needs no change (covered by the `USER#` partition delete); add an integration test
  asserting plans are gone after account deletion.

## iOS

**Create (from +).** New option card on the New Workout screen: "Plan a schedule", subtitle "Simulate a few
weeks of training". It opens a plan builder flow:

1. **Plan details**: name, start date (default today), end date (default start + 4 weeks).
2. **Workouts**: a list of plan workouts with "Add workout". Each workout row shows its name, schedule chips
   (M T W T F S S) and exercise count. Adding or editing a workout:
   - Name field; schedule picker: a segmented "Days / Times per week" control, then weekday toggles or a 1–7 stepper (P2).
   - Exercises: reuse the manual builder's catalog search (`SelectExercisesView`) and the Review Workout row
     editors (sets/reps/duration), or "Start from a past workout" (reuses the past-workout picker) to prefill
     them (P3). No AI in v1.
3. **Coverage**: the 30-day `MuscleHeatmapView` under the workouts list, updated live (debounced) as workouts,
   schedules or exercises change, with the "i" sheet explaining the plan calculation and the same
   "not a recommendation" notice. A one-line summary: "13 sessions in the first 30 days".
4. **Save** (disabled until valid). On success, a toast plus navigation to the plan detail.

The plan builder uses its own `PlanBuilderModel` (RookFeatures); it does not touch `BuilderModel` or start a
workout.

**View (from Profile).** A "Workout Plans" card on the Profile screen lists plans (name, date range, workout
count), with an empty state pointing at **+**, and swipe-to-delete (with confirmation). Tapping a plan opens
**Plan detail**: dates, each workout with its schedule and exercises, and the 30-day heatmap, with **Edit**
(reopens the plan builder prefilled; Save replaces the plan) and **Delete plan** (confirmation) actions (P5).

### Implementation notes (2026-12-12)

- **Feature flag.** `FeatureFlags.workoutPlans` is a hard-coded `static let`. It gates both entry points (the
  "Plan a schedule" card and the Profile "Workout Plans" card); with it off, nothing reaches the plan screens,
  so an app build can ship without plans while the backend endpoints stay deployed.
- **New Workout entry.** The card's subtitle is "Map out workouts for the weeks ahead". Saving closes the
  New Workout flow and shows a "Plan saved" toast (rather than opening plan detail): the user is already
  inside a full-screen cover, and the plan appears at the top of the Profile card.
- **Profile.** The card shows the three newest plans plus **New Plan** and **See all N plans**; swipe to
  delete lives on the full list (no confirmation there, since it's an explicit swipe; delete from plan detail
  asks first). Plan detail's actions are in a "…" menu.
- **Exercise picker.** The manual builder's catalog list was extracted into `ExercisePickerList` and is shared
  by the builder and the plan workout editor.
- **Models.** `PlanBuilderModel`, `PlanWorkoutEditorModel`, `PlanHeatmapModel`, `PlansListModel` and
  `PlanDetailModel` live in `RookFeatures/WorkoutPlans.swift`; the backend is `packages/lambdas/plans`.

### Follow-ups (2026-12-12)

- **One active plan at a time.** Plans may not overlap: create and edit return **409** with a message naming
  the conflicting plan and its dates when any day of `[startDate, endDate]` (inclusive) is shared with another
  of the user's plans. Adjacent plans (one ends the day before the next starts) are fine. The check reads the
  user's plan headers before the write; two simultaneous saves from one account could both pass, which is
  acceptable for a user's own data.
- **Quick start "In plan".** New Workout's Quick start lists the active plan's workouts first (today's
  scheduled ones first, then plan order), with the same row style plus an "In plan" tag and a subtitle of
  "Today" or the schedule. Starting one copies its exercises and targets, like repeating a past workout.
- **Dashboard.** Muscle Focus shows **View Plan** (opens the active plan's detail) when a plan covers today,
  otherwise **Create Plan** (opens the plan builder). Both are behind `FeatureFlags.workoutPlans`.

## Out of scope (v1)

- Following a plan: starting today's planned workout, reminders, calendar placement, adherence tracking.
- Comparing plan coverage with actual training (overlaying the dashboard heatmap).
- Sharing plans or showing them in the feed; AI-generated plans.
- Heatmap windows other than the first 30 days.

## Testing

- Calculation service: plan expansion (weekday counting across the window, frequency schedules, plans shorter
  than 30 days, end date cut-off), worked example above.
- `plans` Lambda: validation, ownership (another user's planId → 404), transactional create, edit replaces
  and removes dropped workouts, delete removes children. Integration test file `11-plans.test.ts` (run with permission, against deployed API).
- iOS: `PlanBuilderModel` validation, debounce, save; decoding fixtures; Profile list empty/loaded/error states.

## Decisions

- **P1. Keys**: plans live under the user's partition: `PK USER#<userId>`, `SK PLAN#<planId>` (header) and
  `PLAN#<planId>#WORKOUT#<nn>#<planWorkoutId>` (children). Confirmed 2026-12-12.
- **P2. Schedules**: both types in v1: assigned weekdays (`{ type: 'days', days }`) and frequency
  (`{ type: 'frequency', timesPerWeek }`). Frequency workouts count fractional sessions in the heatmap
  (`timesPerWeek × window days / 7`) and show as "3× per week" (no day chips) in the UI.
- **P3. Composing workouts**: manual catalog picker, plus "Start from a past workout" to prefill a plan workout's
  exercises (and name, from the workout title). No AI in v1.
- **P4. Heatmap window**: always the first 30 days from the start date, clipped to the end date, scored as mean
  weekly weighted sets over 30/7 weeks against 10 sets/week (so plans shorter than 30 days show lower coverage).
- **P5. Lifecycle**: create, view, **edit and delete** in v1. Edit reopens the plan builder prefilled; saving
  replaces the header and all workout rows in one transaction. Delete removes the header and children.
- **P6. Limits**: **no product limit on workouts per plan**: multiple workouts on the same day (two-a-days,
  a separate cardio session alongside a lift) are allowed and simply add together in the heatmap. A
  **technical ceiling of 45 workouts** keeps every save one atomic transaction (edit worst case
  1 header + 45 puts + 45 deletes ≤ 100 items); it is a safeguard, not surfaced as a product rule.
  1–50 exercises per workout; plan length ≤ 1 year (end ≤ start + 365 days); start dates in the past are allowed;
  plan name 1–60 chars, workout name 1–40 chars; unlimited plans per user (listed newest start date first).

## Open questions

None. All resolved (see Decisions).
