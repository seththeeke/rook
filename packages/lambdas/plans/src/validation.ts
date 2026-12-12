import {
  ExerciseModality,
  MAX_EXERCISES_PER_WORKOUT,
  MAX_PLAN_WORKOUTS,
  parseSchedule,
  validatePlanDates,
  type PlanExercise,
  type PlanSchedule,
} from '@rook/shared';

/** A validated plan from POST /plans or PUT /plans/{planId}. */
export interface PlanInput {
  name: string;
  startDate: string;
  endDate: string;
  workouts: {
    name: string;
    schedule: PlanSchedule;
    exercises: PlanExercise[];
  }[];
}

const MAX_PLAN_NAME = 60;
const MAX_WORKOUT_NAME = 40;
const MAX_EXERCISE_NAME = 120;
const MODALITIES = new Set<string>(Object.values(ExerciseModality));

function trimmedName(value: unknown, max: number, label: string): string | { error: string } {
  if (typeof value !== 'string') return { error: `${label} is required` };
  const name = value.trim();
  if (name.length === 0) return { error: `${label} is required` };
  if (name.length > max) return { error: `${label} must be at most ${max} characters` };
  return name;
}

function optionalCount(value: unknown, max: number): number | undefined | { error: true } {
  if (value == null) return undefined;
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0 || value > max) return { error: true };
  return value;
}

/** Validates a plan body (names, dates, 1–45 workouts with 1–50 exercises each). Returns the plan or an error. */
export function parsePlanInput(body: string | undefined, isBase64Encoded?: boolean): PlanInput | string {
  if (!body) return 'Request body is required';
  let json: unknown;
  try {
    json = JSON.parse(isBase64Encoded ? Buffer.from(body, 'base64').toString('utf8') : body);
  } catch {
    return 'Request body must be valid JSON';
  }
  const b = (json ?? {}) as Record<string, unknown>;

  const name = trimmedName(b.name, MAX_PLAN_NAME, 'name');
  if (typeof name !== 'string') return name.error;
  const dateError = validatePlanDates(b.startDate, b.endDate);
  if (dateError) return dateError;

  if (!Array.isArray(b.workouts) || b.workouts.length === 0) return 'workouts must contain at least one workout';
  if (b.workouts.length > MAX_PLAN_WORKOUTS) return `workouts may contain at most ${MAX_PLAN_WORKOUTS} items`;

  const workouts: PlanInput['workouts'] = [];
  for (const [i, raw] of b.workouts.entries()) {
    const label = `workouts[${i}]`;
    const w = raw as Record<string, unknown> | null;
    if (typeof w !== 'object' || w === null) return `${label} must be an object`;
    const workoutName = trimmedName(w.name, MAX_WORKOUT_NAME, `${label}.name`);
    if (typeof workoutName !== 'string') return workoutName.error;
    const schedule = parseSchedule(w.schedule, `${label}.schedule`);
    if (typeof schedule === 'string') return schedule;
    if (!Array.isArray(w.exercises) || w.exercises.length === 0) return `${label}.exercises must contain at least one exercise`;
    if (w.exercises.length > MAX_EXERCISES_PER_WORKOUT) {
      return `${label}.exercises may contain at most ${MAX_EXERCISES_PER_WORKOUT} items`;
    }
    const exercises: PlanExercise[] = [];
    for (const [j, rawEx] of w.exercises.entries()) {
      const exLabel = `${label}.exercises[${j}]`;
      const e = rawEx as Record<string, unknown> | null;
      if (typeof e !== 'object' || e === null) return `${exLabel} must be an object`;
      if (typeof e.exerciseId !== 'string' || e.exerciseId.trim() === '') return `${exLabel}.exerciseId is required`;
      const exerciseName = trimmedName(e.exerciseName, MAX_EXERCISE_NAME, `${exLabel}.exerciseName`);
      if (typeof exerciseName !== 'string') return exerciseName.error;
      if (typeof e.modality !== 'string' || !MODALITIES.has(e.modality)) return `${exLabel}.modality is invalid`;
      const sets = optionalCount(e.sets, 100);
      const reps = optionalCount(e.reps, 1000);
      const durationSeconds = optionalCount(e.durationSeconds, 86_400);
      if (typeof sets === 'object') return `${exLabel}.sets must be a whole number from 0 to 100`;
      if (typeof reps === 'object') return `${exLabel}.reps must be a whole number from 0 to 1000`;
      if (typeof durationSeconds === 'object') return `${exLabel}.durationSeconds must be a whole number of seconds`;
      exercises.push({
        exerciseId: e.exerciseId,
        exerciseName,
        modality: e.modality,
        ...(sets !== undefined && { sets }),
        ...(reps !== undefined && { reps }),
        ...(durationSeconds !== undefined && { durationSeconds }),
        orderIndex: j,
      });
    }
    workouts.push({ name: workoutName, schedule, exercises });
  }
  return { name, startDate: b.startDate as string, endDate: b.endDate as string, workouts };
}
