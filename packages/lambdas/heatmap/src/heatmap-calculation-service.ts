/**
 * Muscle heatmap calculation: pure functions, no I/O. Implements the "Algorithm" section of
 * specs/muscle-heatmap-spec.md exactly; change the spec alongside any change here.
 *
 *   S(x)        effective sets of one workout exercise (rep-adjusted; duration = sets ?? 1)
 *   L(W, m)     Σ S(x) × w(e_x, m)                         load of muscle m in workout W
 *   workout     score = min(100, round(100 × L / SESSION_TARGET))
 *   window D    weekly = Σ_W L(W, m) / (D / 7); score = min(100, round(100 × weekly / WEEKLY_TARGET))
 *   plan        first PLAN_WINDOW_DAYS of the plan, each workout × its occurrences, scored like window D = 30
 *               (specs/workout-plan.md, "Heatmap: 30-day plan coverage")
 */
import {
  ExerciseModality,
  type HeatmapMuscle,
  type MuscleTarget,
  type DashboardHeatmapResponse,
  type HeatmapRange,
  parseDayKey,
  type PlanHeatmapResponse,
  type PlanSchedule,
  type Weekday,
  type WorkoutHeatmapResponse,
} from '@rook/shared';

/** Weighted sets of one muscle in one workout that score 100. */
export const SESSION_TARGET = 6;
/** Mean weighted sets per muscle per week that score 100 over a 30/60/90-day window. */
export const WEEKLY_TARGET = 10;
export const HEATMAP_RANGES = [30, 60, 90] as const;

/** Rep-factor bands: very low and very high rep sets count a bit less. */
export const LOW_REP_THRESHOLD = 6;
export const HIGH_REP_THRESHOLD = 30;
export const OUT_OF_RANGE_REP_FACTOR = 0.75;

const DAY_MS = 24 * 60 * 60 * 1000;

/** The subset of a workout exercise the calculation needs. */
export interface HeatmapExerciseInput {
  exerciseId: string;
  modality?: string | null;
  sets?: number | null;
  reps?: number | null;
  durationSeconds?: number | null;
  skipped?: boolean | null;
}

export interface HeatmapWorkoutInput {
  completedAt: string;
  exercises: HeatmapExerciseInput[];
}

/** Catalog facts per exercise: `muscleTargets` undefined = not mapped yet; `[]` = targets nothing. */
export interface CatalogMuscleInfo {
  modality?: string;
  muscleTargets?: MuscleTarget[];
}

export type CatalogLookup = ReadonlyMap<string, CatalogMuscleInfo>;

export type MuscleLoad = Map<HeatmapMuscle, number>;

/** r(reps): 0.75 below 6 or above 30 reps, otherwise (or when unknown) 1. */
export function repFactor(reps: number | null | undefined): number {
  if (reps == null) return 1;
  if (reps < LOW_REP_THRESHOLD || reps > HIGH_REP_THRESHOLD) return OUT_OF_RANGE_REP_FACTOR;
  return 1;
}

/** S(x): effective sets for one exercise, before muscle weights are applied. */
export function effectiveSets(exercise: HeatmapExerciseInput, catalog?: CatalogMuscleInfo): number {
  if (exercise.skipped) return 0;
  if (!catalog?.muscleTargets?.length) return 0;
  const modality = exercise.modality ?? catalog.modality;
  if (modality === ExerciseModality.DURATION) return nonNegative(exercise.sets ?? 1);
  return nonNegative(exercise.sets ?? 0) * repFactor(exercise.reps);
}

/** L(W, ·): per-muscle load for a list of exercises (one workout). Zero-load muscles are absent. */
export function workoutLoad(exercises: HeatmapExerciseInput[], catalog: CatalogLookup): MuscleLoad {
  const load: MuscleLoad = new Map();
  for (const exercise of exercises) {
    const info = catalog.get(exercise.exerciseId);
    const sets = effectiveSets(exercise, info);
    if (sets <= 0) continue;
    for (const target of info?.muscleTargets ?? []) {
      if (!(target.weight > 0)) continue;
      load.set(target.muscle, (load.get(target.muscle) ?? 0) + sets * target.weight);
    }
  }
  return load;
}

/** Maps a load to 1–100 against a target: clamped to 100, and any positive load scores at least 1. */
export function scoreAgainst(load: number, target: number): number {
  if (!(load > 0)) return 0;
  return Math.min(100, Math.max(1, Math.round((100 * load) / target)));
}

/** Per-workout heatmap (Review Workout). */
export function calculateWorkoutHeatmap(
  exercises: HeatmapExerciseInput[],
  catalog: CatalogLookup
): WorkoutHeatmapResponse {
  const load = workoutLoad(exercises, catalog);
  const muscles = [...load.entries()]
    .map(([muscle, sets]) => ({
      muscle,
      score: scoreAgainst(sets, SESSION_TARGET),
      weightedSets: round2(sets),
    }))
    .filter((m) => m.score > 0)
    .sort(byScoreThenName);
  const unmapped = new Set<string>();
  for (const exercise of exercises) {
    if (catalog.get(exercise.exerciseId)?.muscleTargets === undefined) unmapped.add(exercise.exerciseId);
  }
  return { sessionTarget: SESSION_TARGET, muscles, unmappedExerciseIds: [...unmapped] };
}

/** Aggregate heatmap for one window of `days` ending at `now`. */
export function calculateRange(
  workouts: HeatmapWorkoutInput[],
  catalog: CatalogLookup,
  days: number,
  now: Date
): HeatmapRange {
  const startIso = new Date(now.getTime() - days * DAY_MS).toISOString();
  const endIso = now.toISOString();
  const total: MuscleLoad = new Map();
  let workoutCount = 0;
  for (const workout of workouts) {
    if (workout.completedAt < startIso || workout.completedAt > endIso) continue;
    workoutCount += 1;
    for (const [muscle, sets] of workoutLoad(workout.exercises, catalog)) {
      total.set(muscle, (total.get(muscle) ?? 0) + sets);
    }
  }
  const weeks = days / 7;
  const muscles = [...total.entries()]
    .map(([muscle, sets]) => {
      const weekly = sets / weeks;
      return { muscle, score: scoreAgainst(weekly, WEEKLY_TARGET), weeklySets: round2(weekly) };
    })
    .filter((m) => m.score > 0)
    .sort(byScoreThenName);
  return { days, workoutCount, muscles };
}

/** Dashboard heatmap: all three windows from the same (≥ 90-day) list of completed workouts. */
export function calculateDashboardHeatmap(
  workouts: HeatmapWorkoutInput[],
  catalog: CatalogLookup,
  now: Date
): DashboardHeatmapResponse {
  const ranges: Record<string, HeatmapRange> = {};
  for (const days of HEATMAP_RANGES) ranges[String(days)] = calculateRange(workouts, catalog, days, now);
  return { generatedAt: now.toISOString(), weeklyTarget: WEEKLY_TARGET, ranges };
}

/** A plan's coverage preview always spans its first 30 days (workout-plan spec P4). */
export const PLAN_WINDOW_DAYS = 30;
export { parseDayKey };

export interface PlanWorkoutInput {
  schedule: PlanSchedule;
  exercises: HeatmapExerciseInput[];
}

const WEEKDAY_BY_UTC_DAY: Weekday[] = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'];

/** Days in the preview window: the first 30 days of the plan, cut off by its (inclusive) end date. */
export function planWindowLength(startDate: string, endDate: string): number {
  const start = parseDayKey(startDate);
  const end = parseDayKey(endDate);
  if (!start || !end || end < start) return 0;
  const planDays = Math.round((end.getTime() - start.getTime()) / DAY_MS) + 1;
  return Math.min(PLAN_WINDOW_DAYS, planDays);
}

/** Sessions of one plan workout in the window: matching weekdays, or timesPerWeek × weeks (fractional). */
export function occurrences(schedule: PlanSchedule, startDate: string, windowDays: number): number {
  if (windowDays <= 0) return 0;
  if (schedule.type === 'frequency') return nonNegative(schedule.timesPerWeek) * (windowDays / 7);
  const start = parseDayKey(startDate);
  if (!start) return 0;
  const days = new Set(schedule.days);
  let count = 0;
  for (let i = 0; i < windowDays; i++) {
    const weekday = WEEKDAY_BY_UTC_DAY[new Date(start.getTime() + i * DAY_MS).getUTCDay()];
    if (days.has(weekday)) count += 1;
  }
  return count;
}

/** 30-day coverage heatmap of a plan (draft or saved). */
export function calculatePlanHeatmap(
  workouts: PlanWorkoutInput[],
  catalog: CatalogLookup,
  startDate: string,
  endDate: string
): PlanHeatmapResponse {
  const windowDays = planWindowLength(startDate, endDate);
  const total: MuscleLoad = new Map();
  let sessionCount = 0;
  for (const workout of workouts) {
    const n = occurrences(workout.schedule, startDate, windowDays);
    if (n <= 0) continue;
    sessionCount += n;
    for (const [muscle, sets] of workoutLoad(workout.exercises, catalog)) {
      total.set(muscle, (total.get(muscle) ?? 0) + n * sets);
    }
  }
  const weeks = PLAN_WINDOW_DAYS / 7;
  const muscles = [...total.entries()]
    .map(([muscle, sets]) => {
      const weekly = sets / weeks;
      return { muscle, score: scoreAgainst(weekly, WEEKLY_TARGET), weeklySets: round2(weekly) };
    })
    .filter((m) => m.score > 0)
    .sort(byScoreThenName);
  const unmapped = new Set<string>();
  for (const workout of workouts) {
    for (const exercise of workout.exercises) {
      if (catalog.get(exercise.exerciseId)?.muscleTargets === undefined) unmapped.add(exercise.exerciseId);
    }
  }
  return {
    days: PLAN_WINDOW_DAYS,
    weeklyTarget: WEEKLY_TARGET,
    sessionCount: Math.round(sessionCount * 10) / 10,
    muscles,
    unmappedExerciseIds: [...unmapped],
  };
}

function nonNegative(n: number): number {
  return Number.isFinite(n) && n > 0 ? n : 0;
}

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

function byScoreThenName(a: { muscle: string; score: number }, b: { muscle: string; score: number }): number {
  return b.score - a.score || a.muscle.localeCompare(b.muscle);
}
