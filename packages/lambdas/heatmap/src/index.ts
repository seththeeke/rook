import type {
  APIGatewayProxyEventV2WithJWTAuthorizer,
  APIGatewayProxyResultV2,
} from 'aws-lambda';
import { QueryCommand } from '@aws-sdk/lib-dynamodb';
import { ddb, WORKOUTS_TABLE, WorkoutStatus, getUserId } from '@rook/shared';
import * as res from '@rook/shared';
import { loadCatalog } from './catalog';
import {
  HEATMAP_RANGES,
  calculateDashboardHeatmap,
  calculatePlanHeatmap,
  calculateWorkoutHeatmap,
  type HeatmapExerciseInput,
  type HeatmapWorkoutInput,
  type PlanWorkoutInput,
} from './heatmap-calculation-service';
import { MAX_PLAN_WORKOUTS, parseSchedule, validatePlanDates } from '@rook/shared';

const MAX_EXERCISES = 50;
const DAY_MS = 24 * 60 * 60 * 1000;

export const handler = async (
  event: APIGatewayProxyEventV2WithJWTAuthorizer
): Promise<APIGatewayProxyResultV2> => {
  const method = event.requestContext.http.method;
  const path = event.rawPath ?? event.requestContext.http.path ?? '';
  const userId = getUserId(event);
  console.log('[heatmap] request', { method, path, userId });

  try {
    if (method === 'GET' && path === '/heatmap/me') {
      const now = new Date();
      const workouts = await completedWorkoutsSince(userId, Math.max(...HEATMAP_RANGES), now);
      const catalog = await loadCatalog(workouts.flatMap((w) => w.exercises.map((e) => e.exerciseId)));
      return res.ok(calculateDashboardHeatmap(workouts, catalog, now));
    }

    if (method === 'POST' && path === '/heatmap/workout') {
      const parsed = parseWorkoutBody(event.body, event.isBase64Encoded);
      if (typeof parsed === 'string') return res.badRequest(parsed);
      const catalog = await loadCatalog(parsed.map((e) => e.exerciseId));
      return res.ok(calculateWorkoutHeatmap(parsed, catalog));
    }

    if (method === 'POST' && path === '/heatmap/plan') {
      const parsed = parsePlanBody(event.body, event.isBase64Encoded);
      if (typeof parsed === 'string') return res.badRequest(parsed);
      const catalog = await loadCatalog(parsed.workouts.flatMap((w) => w.exercises.map((e) => e.exerciseId)));
      return res.ok(calculatePlanHeatmap(parsed.workouts, catalog, parsed.startDate, parsed.endDate));
    }

    return res.notFound('Route');
  } catch (err) {
    return res.serverError(err);
  }
};

/** Completed workouts with `completedAt` in the last `days` days, via `userId-completedAt-index`. */
async function completedWorkoutsSince(userId: string, days: number, now: Date): Promise<HeatmapWorkoutInput[]> {
  const start = new Date(now.getTime() - days * DAY_MS).toISOString();
  const workouts: HeatmapWorkoutInput[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const out = await ddb.send(
      new QueryCommand({
        TableName: WORKOUTS_TABLE,
        IndexName: 'userId-completedAt-index',
        KeyConditionExpression: 'userId = :uid AND completedAt BETWEEN :start AND :end',
        ProjectionExpression: '#status, completedAt, exercises',
        ExpressionAttributeNames: { '#status': 'status' },
        ExpressionAttributeValues: { ':uid': userId, ':start': start, ':end': now.toISOString() },
        ExclusiveStartKey: lastKey,
      })
    );
    for (const item of out.Items ?? []) {
      if (item.status !== WorkoutStatus.COMPLETED) continue;
      workouts.push({
        completedAt: String(item.completedAt),
        exercises: Array.isArray(item.exercises) ? (item.exercises as HeatmapExerciseInput[]) : [],
      });
    }
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  return workouts;
}

function parseJson(body: string | undefined, isBase64Encoded?: boolean): unknown | string {
  if (!body) return 'Request body is required';
  try {
    return JSON.parse(isBase64Encoded ? Buffer.from(body, 'base64').toString('utf8') : body);
  } catch {
    return 'Request body must be valid JSON';
  }
}

/** Validates an exercises array; `label` prefixes error messages (e.g. "workouts[0].exercises"). */
function parseExercises(exercises: unknown, label: string): HeatmapExerciseInput[] | string {
  if (!Array.isArray(exercises)) return `${label} must be an array`;
  if (exercises.length > MAX_EXERCISES) return `${label} may contain at most ${MAX_EXERCISES} items`;
  const out: HeatmapExerciseInput[] = [];
  for (const [i, raw] of exercises.entries()) {
    if (typeof raw !== 'object' || raw === null) return `${label}[${i}] must be an object`;
    const e = raw as Record<string, unknown>;
    if (typeof e.exerciseId !== 'string' || e.exerciseId.trim() === '') {
      return `${label}[${i}].exerciseId is required`;
    }
    for (const field of ['sets', 'reps', 'durationSeconds'] as const) {
      const v = e[field];
      if (v != null && (typeof v !== 'number' || !Number.isFinite(v) || v < 0)) {
        return `${label}[${i}].${field} must be a non-negative number`;
      }
    }
    if (e.modality != null && typeof e.modality !== 'string') return `${label}[${i}].modality must be a string`;
    if (e.skipped != null && typeof e.skipped !== 'boolean') return `${label}[${i}].skipped must be a boolean`;
    out.push({
      exerciseId: e.exerciseId,
      modality: e.modality as string | null | undefined,
      sets: e.sets as number | null | undefined,
      reps: e.reps as number | null | undefined,
      durationSeconds: e.durationSeconds as number | null | undefined,
      skipped: e.skipped as boolean | null | undefined,
    });
  }
  return out;
}

/** Validates the POST /heatmap/workout body; returns the exercises or an error message. */
export function parseWorkoutBody(
  body: string | undefined,
  isBase64Encoded?: boolean
): HeatmapExerciseInput[] | string {
  const json = parseJson(body, isBase64Encoded);
  if (typeof json === 'string') return json;
  return parseExercises((json as { exercises?: unknown } | null)?.exercises, 'exercises');
}

/** Validates the POST /heatmap/plan body (a draft or saved plan; names are not needed). */
export function parsePlanBody(
  body: string | undefined,
  isBase64Encoded?: boolean
): { startDate: string; endDate: string; workouts: PlanWorkoutInput[] } | string {
  const json = parseJson(body, isBase64Encoded);
  if (typeof json === 'string') return json;
  const b = (json ?? {}) as Record<string, unknown>;
  const dateError = validatePlanDates(b.startDate, b.endDate);
  if (dateError) return dateError;
  if (!Array.isArray(b.workouts)) return 'workouts must be an array';
  if (b.workouts.length > MAX_PLAN_WORKOUTS) return `workouts may contain at most ${MAX_PLAN_WORKOUTS} items`;
  const workouts: PlanWorkoutInput[] = [];
  for (const [i, raw] of b.workouts.entries()) {
    const w = raw as Record<string, unknown> | null;
    if (typeof w !== 'object' || w === null) return `workouts[${i}] must be an object`;
    const schedule = parseSchedule(w.schedule, `workouts[${i}].schedule`);
    if (typeof schedule === 'string') return schedule;
    const exercises = parseExercises(w.exercises, `workouts[${i}].exercises`);
    if (typeof exercises === 'string') return exercises;
    workouts.push({ schedule, exercises });
  }
  return { startDate: b.startDate as string, endDate: b.endDate as string, workouts };
}
