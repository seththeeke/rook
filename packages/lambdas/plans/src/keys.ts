/**
 * Plan keys in `repwise-workouts` (specs/workout-plan.md, P1):
 *   header   PK USER#<userId>   SK PLAN#<planId>
 *   workout  PK USER#<userId>   SK PLAN#<planId>#WORKOUT#<nn>#<planWorkoutId>
 */
export const PLAN_SK_PREFIX = 'PLAN#';

export const userPk = (userId: string) => `USER#${userId}`;
export const planSk = (planId: string) => `${PLAN_SK_PREFIX}${planId}`;
export const planWorkoutSk = (planId: string, orderIndex: number, planWorkoutId: string) =>
  `${planSk(planId)}#WORKOUT#${String(orderIndex).padStart(2, '0')}#${planWorkoutId}`;

/** True for a header row (SK is exactly `PLAN#<id>`), false for a workout row. */
export const isHeaderSk = (sk: string) => sk.startsWith(PLAN_SK_PREFIX) && !sk.includes('#WORKOUT#');

/** Plan IDs are server-generated UUIDs; anything else can't exist and must not widen a begins_with query. */
export const isPlanId = (id: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(id);
