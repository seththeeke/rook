import type {
  APIGatewayProxyEventV2WithJWTAuthorizer,
  APIGatewayProxyResultV2,
} from 'aws-lambda';
import { randomUUID } from 'crypto';
import { QueryCommand, TransactWriteCommand } from '@aws-sdk/lib-dynamodb';
import {
  ddb,
  WORKOUTS_TABLE,
  getUserId,
  type PlanWorkout,
  type PlanWorkoutItem,
  type WorkoutPlan,
  type WorkoutPlanItem,
  type WorkoutPlanSummary,
} from '@rook/shared';
import * as res from '@rook/shared';
import { PLAN_SK_PREFIX, isHeaderSk, isPlanId, planSk, planWorkoutSk, userPk } from './keys';
import { parsePlanInput, type PlanInput } from './validation';
import { findOverlap, overlapMessage } from './overlap';

/** Workout plans (specs/workout-plan.md): create, list, get, replace, delete. */
export const handler = async (
  event: APIGatewayProxyEventV2WithJWTAuthorizer
): Promise<APIGatewayProxyResultV2> => {
  const method = event.requestContext.http.method;
  const path = event.rawPath ?? event.requestContext.http.path ?? '';
  const planId = event.pathParameters?.planId;
  const userId = getUserId(event);
  console.log('[plans] request', { method, path, userId, planId });

  try {
    if (path === '/plans') {
      if (method === 'GET') return res.ok(await listPlans(userId));
      if (method === 'POST') {
        const input = parsePlanInput(event.body, event.isBase64Encoded);
        if (typeof input === 'string') return res.badRequest(input);
        const clash = await overlapping(userId, input);
        if (clash) return conflict(overlapMessage(clash));
        return res.created(await savePlan(userId, randomUUID(), input));
      }
    }

    if (planId !== undefined) {
      if (!isPlanId(planId)) return res.notFound('Plan');
      const existing = await loadPlanRows(userId, planId);
      if (!existing.header) return res.notFound('Plan');

      if (method === 'GET') return res.ok(toPlan(existing.header, existing.workouts));
      if (method === 'PUT') {
        const input = parsePlanInput(event.body, event.isBase64Encoded);
        if (typeof input === 'string') return res.badRequest(input);
        const clash = await overlapping(userId, input, planId);
        if (clash) return conflict(overlapMessage(clash));
        return res.ok(await savePlan(userId, planId, input, existing));
      }
      if (method === 'DELETE') {
        await transact([existing.header, ...existing.workouts].map((row) => ({
          Delete: { TableName: WORKOUTS_TABLE, Key: { PK: row.PK, SK: row.SK } },
        })));
        return res.noContent();
      }
    }

    return res.notFound('Route');
  } catch (err) {
    return res.serverError(err);
  }
};

/**
 * Only one plan may be active on any day (no overlapping date ranges). Checked against the caller's other
 * plans before writing; two simultaneous saves from the same account could both pass, which is acceptable
 * for a single user's own data.
 */
async function overlapping(userId: string, input: PlanInput, exceptPlanId?: string) {
  return findOverlap(await listPlans(userId), input.startDate, input.endDate, exceptPlanId);
}

const conflict = (message: string) => ({ statusCode: 409, body: JSON.stringify({ error: message }) });

/** The caller's plans (headers only), newest start date first. */
async function listPlans(userId: string): Promise<WorkoutPlanSummary[]> {
  const headers: WorkoutPlanItem[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const out = await ddb.send(
      new QueryCommand({
        TableName: WORKOUTS_TABLE,
        KeyConditionExpression: 'PK = :pk AND begins_with(SK, :prefix)',
        // Headers only on the wire; workout rows (with their exercise lists) are filtered out server-side.
        FilterExpression: 'attribute_exists(workoutCount)',
        ExpressionAttributeValues: { ':pk': userPk(userId), ':prefix': PLAN_SK_PREFIX },
        ExclusiveStartKey: lastKey,
      })
    );
    headers.push(...((out.Items ?? []) as WorkoutPlanItem[]).filter((i) => isHeaderSk(i.SK)));
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  return headers
    .map(toSummary)
    .sort((a, b) => b.startDate.localeCompare(a.startDate) || b.createdAt.localeCompare(a.createdAt));
}

interface PlanRows {
  header?: WorkoutPlanItem;
  workouts: PlanWorkoutItem[];
}

/** One query returns the header (sorts first) and every workout row of the plan. */
async function loadPlanRows(userId: string, planId: string): Promise<PlanRows> {
  const rows: Record<string, unknown>[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const out = await ddb.send(
      new QueryCommand({
        TableName: WORKOUTS_TABLE,
        KeyConditionExpression: 'PK = :pk AND begins_with(SK, :sk)',
        ExpressionAttributeValues: { ':pk': userPk(userId), ':sk': planSk(planId) },
        ExclusiveStartKey: lastKey,
      })
    );
    rows.push(...(out.Items ?? []));
    lastKey = out.LastEvaluatedKey;
  } while (lastKey);
  const mine = rows.filter((r) => r.planId === planId);
  return {
    header: mine.find((r) => isHeaderSk(String(r.SK))) as WorkoutPlanItem | undefined,
    workouts: (mine.filter((r) => !isHeaderSk(String(r.SK))) as unknown as PlanWorkoutItem[])
      .sort((a, b) => a.orderIndex - b.orderIndex),
  };
}

/**
 * Writes a plan in one transaction: header + every workout row, and (on replace) deletes rows of workouts
 * that are no longer in the plan. Workout IDs are regenerated on every save; they identify rows, not edits.
 */
async function savePlan(userId: string, planId: string, input: PlanInput, existing?: PlanRows): Promise<WorkoutPlan> {
  const now = new Date().toISOString();
  const pk = userPk(userId);
  const header: WorkoutPlanItem = {
    PK: pk,
    SK: planSk(planId),
    planId,
    ownerId: userId,
    name: input.name,
    startDate: input.startDate,
    endDate: input.endDate,
    workoutCount: input.workouts.length,
    createdAt: existing?.header?.createdAt ?? now,
    updatedAt: now,
  };
  const workouts: PlanWorkoutItem[] = input.workouts.map((w, orderIndex) => {
    const planWorkoutId = randomUUID();
    return {
      PK: pk,
      SK: planWorkoutSk(planId, orderIndex, planWorkoutId),
      planId,
      planWorkoutId,
      orderIndex,
      name: w.name,
      schedule: w.schedule,
      exercises: w.exercises,
    };
  });
  const newSks = new Set(workouts.map((w) => w.SK));
  await transact([
    {
      Put: {
        TableName: WORKOUTS_TABLE,
        Item: header,
        // Create must not overwrite; replace must still exist (a concurrent delete wins).
        ConditionExpression: existing ? 'attribute_exists(PK)' : 'attribute_not_exists(PK)',
      },
    },
    ...workouts.map((Item) => ({ Put: { TableName: WORKOUTS_TABLE, Item } })),
    ...(existing?.workouts ?? [])
      .filter((old) => !newSks.has(old.SK))
      .map((old) => ({ Delete: { TableName: WORKOUTS_TABLE, Key: { PK: old.PK, SK: old.SK } } })),
  ]);
  return toPlan(header, workouts);
}

async function transact(items: NonNullable<ConstructorParameters<typeof TransactWriteCommand>[0]['TransactItems']>) {
  if (items.length === 0) return;
  await ddb.send(new TransactWriteCommand({ TransactItems: items }));
}

function toSummary(h: WorkoutPlanItem): WorkoutPlanSummary {
  return {
    planId: h.planId,
    name: h.name,
    startDate: h.startDate,
    endDate: h.endDate,
    workoutCount: h.workoutCount,
    createdAt: h.createdAt,
    updatedAt: h.updatedAt,
  };
}

function toPlan(header: WorkoutPlanItem, rows: PlanWorkoutItem[]): WorkoutPlan {
  const workouts: PlanWorkout[] = rows.map((w) => ({
    planWorkoutId: w.planWorkoutId,
    orderIndex: w.orderIndex,
    name: w.name,
    schedule: w.schedule,
    exercises: w.exercises,
  }));
  return { ...toSummary(header), workouts };
}
