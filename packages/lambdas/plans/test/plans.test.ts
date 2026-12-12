import { describe, expect, it } from 'vitest';
import { parsePlanInput } from '../src/validation';
import { isHeaderSk, isPlanId, planSk, planWorkoutSk, userPk } from '../src/keys';

const id = '3f2a9c1e-8b7d-4e6f-9a01-23456789abcd';
const exercise = { exerciseId: 'chest-barbell-bench-press', exerciseName: 'Barbell Bench Press', modality: 'sets_reps', sets: 3, reps: 8 };
const valid = {
  name: '  Push / Pull  ',
  startDate: '2026-12-14',
  endDate: '2027-01-11',
  workouts: [
    { name: 'Push', schedule: { type: 'days', days: ['fri', 'mon', 'wed'] }, exercises: [exercise] },
    { name: 'Cardio', schedule: { type: 'frequency', timesPerWeek: 2 }, exercises: [{ exerciseId: 'cardio-treadmill-run', exerciseName: 'Treadmill Run', modality: 'duration', durationSeconds: 1800 }] },
  ],
};
const parse = (o: unknown) => parsePlanInput(JSON.stringify(o));

describe('keys', () => {
  it('builds the hierarchy under the user partition', () => {
    expect(userPk('u1')).toBe('USER#u1');
    expect(planSk(id)).toBe(`PLAN#${id}`);
    expect(planWorkoutSk(id, 3, 'w9')).toBe(`PLAN#${id}#WORKOUT#03#w9`);
    expect(isHeaderSk(planSk(id))).toBe(true);
    expect(isHeaderSk(planWorkoutSk(id, 0, 'w'))).toBe(false);
    expect(isHeaderSk('WORKOUT#2026-12-12T00:00:00Z#x')).toBe(false);
  });

  it('only accepts UUID plan IDs (no begins_with widening)', () => {
    expect(isPlanId(id)).toBe(true);
    expect(isPlanId('')).toBe(false);
    expect(isPlanId('3f2a')).toBe(false);
    expect(isPlanId(`${id}#WORKOUT`)).toBe(false);
  });
});

describe('parsePlanInput', () => {
  it('normalizes a valid plan', () => {
    const plan = parse(valid);
    expect(typeof plan).toBe('object');
    if (typeof plan === 'string') return;
    expect(plan.name).toBe('Push / Pull');
    // Weekdays are stored in calendar order.
    expect(plan.workouts[0].schedule).toEqual({ type: 'days', days: ['mon', 'wed', 'fri'] });
    expect(plan.workouts[0].exercises[0]).toEqual({ ...exercise, orderIndex: 0 });
    expect(plan.workouts[1].exercises[0]).toEqual({
      exerciseId: 'cardio-treadmill-run', exerciseName: 'Treadmill Run', modality: 'duration', durationSeconds: 1800, orderIndex: 0,
    });
  });

  it('allows many workouts, including several on one day, up to the 45 ceiling', () => {
    const w = valid.workouts[0];
    expect(typeof parse({ ...valid, workouts: Array.from({ length: 45 }, () => w) })).toBe('object');
    expect(parse({ ...valid, workouts: Array.from({ length: 46 }, () => w) })).toMatch(/at most 45/);
  });

  it('rejects invalid plans', () => {
    expect(parsePlanInput(undefined)).toMatch(/required/);
    expect(parsePlanInput('{')).toMatch(/JSON/);
    expect(parse({ ...valid, name: '   ' })).toMatch(/name is required/);
    expect(parse({ ...valid, name: 'x'.repeat(61) })).toMatch(/at most 60/);
    expect(parse({ ...valid, endDate: '2026-12-13' })).toMatch(/before startDate/);
    expect(parse({ ...valid, endDate: '2027-12-15' })).toMatch(/one year/);
    expect(parse({ ...valid, workouts: [] })).toMatch(/at least one workout/);
    const one = (w: unknown) => parse({ ...valid, workouts: [w] });
    expect(one({ ...valid.workouts[0], name: 'y'.repeat(41) })).toMatch(/workouts\[0\]\.name must be at most 40/);
    expect(one({ ...valid.workouts[0], exercises: [] })).toMatch(/at least one exercise/);
    expect(one({ ...valid.workouts[0], exercises: Array.from({ length: 51 }, () => exercise) })).toMatch(/at most 50/);
    expect(one({ ...valid.workouts[0], schedule: { type: 'days', days: ['mon', 'mon'] } })).toMatch(/repeat/);
    expect(one({ ...valid.workouts[0], exercises: [{ ...exercise, modality: 'yoga' }] })).toMatch(/modality/);
    expect(one({ ...valid.workouts[0], exercises: [{ ...exercise, sets: 2.5 }] })).toMatch(/sets/);
    expect(one({ ...valid.workouts[0], exercises: [{ ...exercise, exerciseName: '' }] })).toMatch(/exerciseName/);
  });
});

import { findOverlap, overlapMessage } from '../src/overlap';

describe('findOverlap', () => {
  const plans = [
    { planId: 'a', name: 'Winter', startDate: '2026-12-14', endDate: '2027-01-10' },
    { planId: 'b', name: 'Spring', startDate: '2027-03-01', endDate: '2027-03-31' },
  ];

  it('flags any shared day, including touching endpoints', () => {
    expect(findOverlap(plans, '2027-01-10', '2027-02-01')?.planId).toBe('a');
    expect(findOverlap(plans, '2026-12-01', '2026-12-14')?.planId).toBe('a');
    expect(findOverlap(plans, '2026-12-20', '2026-12-21')?.planId).toBe('a');
    expect(findOverlap(plans, '2026-01-01', '2027-12-31')?.planId).toBe('a');
    expect(findOverlap(plans, '2027-03-15', '2027-03-15')?.planId).toBe('b');
  });

  it('allows adjacent plans and ignores the plan being edited', () => {
    expect(findOverlap(plans, '2027-01-11', '2027-02-28')).toBeUndefined();
    expect(findOverlap(plans, '2026-12-14', '2027-01-20', 'a')).toBeUndefined();
  });

  it('names the other plan and its dates', () => {
    expect(overlapMessage(plans[0])).toContain('"Winter" (Dec 14, 2026 – Jan 10, 2027)');
  });
});
