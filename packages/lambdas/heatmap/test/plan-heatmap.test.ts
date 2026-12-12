import { describe, expect, it } from 'vitest';
import { HeatmapMuscle as M } from '@rook/shared';
import {
  calculatePlanHeatmap,
  occurrences,
  parseDayKey,
  planWindowLength,
  type CatalogLookup,
} from '../src/heatmap-calculation-service';
import { parsePlanBody } from '../src/index';

const catalog: CatalogLookup = new Map([
  ['bench', { modality: 'sets_reps', muscleTargets: [{ muscle: M.MIDDLE_CHEST, weight: 1 }, { muscle: M.TRICEPS, weight: 0.33 }] }],
  ['row', { modality: 'sets_reps', muscleTargets: [{ muscle: M.UPPER_BACK, weight: 1 }] }],
]);
const push = { exercises: [{ exerciseId: 'bench', sets: 3, reps: 8 }] };
const pull = { exercises: [{ exerciseId: 'row', sets: 3, reps: 8 }] };
// 2026-12-14 is a Monday.
const MONDAY = '2026-12-14';

describe('day keys and windows', () => {
  it('parses only real calendar dates', () => {
    expect(parseDayKey('2026-12-14')?.toISOString()).toBe('2026-12-14T00:00:00.000Z');
    expect(parseDayKey('2026-02-30')).toBeUndefined();
    expect(parseDayKey('12/14/2026')).toBeUndefined();
  });

  it('caps the window at 30 days and at the inclusive end date', () => {
    expect(planWindowLength(MONDAY, '2027-03-14')).toBe(30);
    expect(planWindowLength(MONDAY, '2026-12-27')).toBe(14);
    expect(planWindowLength(MONDAY, MONDAY)).toBe(1);
    expect(planWindowLength(MONDAY, '2026-12-13')).toBe(0);
  });

  it('counts weekday occurrences and fractional frequency sessions', () => {
    expect(occurrences({ type: 'days', days: ['mon', 'wed', 'fri'] }, MONDAY, 30)).toBe(13);
    expect(occurrences({ type: 'days', days: ['tue', 'thu'] }, MONDAY, 30)).toBe(9);
    expect(occurrences({ type: 'days', days: ['mon', 'wed', 'fri'] }, MONDAY, 14)).toBe(6);
    expect(occurrences({ type: 'frequency', timesPerWeek: 3 }, MONDAY, 30)).toBeCloseTo(12.857, 3);
    expect(occurrences({ type: 'frequency', timesPerWeek: 3 }, MONDAY, 0)).toBe(0);
  });
});

describe('calculatePlanHeatmap', () => {
  it('matches the spec worked example (Push M/W/F → Middle Chest 91)', () => {
    const r = calculatePlanHeatmap([{ ...push, schedule: { type: 'days', days: ['mon', 'wed', 'fri'] } }], catalog, MONDAY, '2027-03-14');
    expect(r.days).toBe(30);
    expect(r.weeklyTarget).toBe(10);
    expect(r.sessionCount).toBe(13);
    const chest = r.muscles.find((m) => m.muscle === 'middle_chest')!;
    expect(chest.weeklySets).toBe(9.1);
    expect(chest.score).toBe(91);
  });

  it('adds workouts together, including two on the same day', () => {
    const r = calculatePlanHeatmap(
      [
        { ...push, schedule: { type: 'days', days: ['mon', 'wed', 'fri'] } },
        { ...pull, schedule: { type: 'days', days: ['tue', 'thu'] } },
        { ...push, schedule: { type: 'days', days: ['mon'] } },
      ],
      catalog, MONDAY, '2027-03-14'
    );
    expect(r.sessionCount).toBe(27);
    // (13 + 5 Mondays) × 3 sets / (30/7) = 12.6/week → 100
    expect(r.muscles.find((m) => m.muscle === 'middle_chest')!.score).toBe(100);
    // 9 × 3 / (30/7) = 6.3 → 63
    expect(r.muscles.find((m) => m.muscle === 'upper_back')!.score).toBe(63);
  });

  it('shows shorter plans as lower coverage over the fixed 30-day window', () => {
    const r = calculatePlanHeatmap([{ ...push, schedule: { type: 'days', days: ['mon', 'wed', 'fri'] } }], catalog, MONDAY, '2026-12-27');
    expect(r.sessionCount).toBe(6);
    expect(r.muscles.find((m) => m.muscle === 'middle_chest')!.score).toBe(42);
  });

  it('handles frequency schedules and reports unmapped exercises', () => {
    const r = calculatePlanHeatmap(
      [{ schedule: { type: 'frequency', timesPerWeek: 3 }, exercises: [{ exerciseId: 'bench', sets: 3, reps: 8 }, { exerciseId: 'mystery', sets: 3 }] }],
      catalog, MONDAY, '2027-03-14'
    );
    expect(r.sessionCount).toBe(12.9);
    expect(r.muscles.find((m) => m.muscle === 'middle_chest')!.score).toBe(90);
    expect(r.unmappedExerciseIds).toEqual(['mystery']);
  });

  it('is empty for no workouts', () => {
    expect(calculatePlanHeatmap([], catalog, MONDAY, '2027-03-14')).toEqual({
      days: 30, weeklyTarget: 10, sessionCount: 0, muscles: [], unmappedExerciseIds: [],
    });
  });
});

describe('parsePlanBody', () => {
  const body = (o: unknown) => JSON.stringify(o);
  const valid = { startDate: MONDAY, endDate: '2027-01-11', workouts: [{ schedule: { type: 'days', days: ['mon'] }, exercises: [{ exerciseId: 'bench', sets: 3, reps: 8 }] }] };

  it('accepts a valid plan and an empty draft', () => {
    expect(parsePlanBody(body(valid))).toMatchObject({ startDate: MONDAY, workouts: [{ schedule: { type: 'days', days: ['mon'] } }] });
    expect(parsePlanBody(body({ ...valid, workouts: [] }))).toMatchObject({ workouts: [] });
  });

  it('rejects bad dates, schedules and sizes', () => {
    expect(parsePlanBody(body({ ...valid, startDate: '2026-13-01' }))).toMatch(/startDate/);
    expect(parsePlanBody(body({ ...valid, endDate: '2026-12-01' }))).toMatch(/before startDate/);
    // end ≤ start + 365 days is allowed; one day more is not.
    expect(parsePlanBody(body({ ...valid, endDate: '2027-12-14' }))).toMatchObject({ endDate: '2027-12-14' });
    expect(parsePlanBody(body({ ...valid, endDate: '2027-12-15' }))).toMatch(/one year/);
    const sched = (schedule: unknown) => body({ ...valid, workouts: [{ schedule, exercises: [] }] });
    expect(parsePlanBody(sched({ type: 'days', days: [] }))).toMatch(/1–7 weekdays/);
    expect(parsePlanBody(sched({ type: 'days', days: ['mon', 'mon'] }))).toMatch(/repeat/);
    expect(parsePlanBody(sched({ type: 'days', days: ['funday'] }))).toMatch(/weekdays/);
    expect(parsePlanBody(sched({ type: 'frequency', timesPerWeek: 8 }))).toMatch(/1 to 7/);
    expect(parsePlanBody(sched({ type: 'monthly' }))).toMatch(/type/);
    const many = Array.from({ length: 46 }, () => valid.workouts[0]);
    expect(parsePlanBody(body({ ...valid, workouts: many }))).toMatch(/at most 45/);
    expect(parsePlanBody(body({ ...valid, workouts: [{ schedule: { type: 'days', days: ['mon'] }, exercises: [{}] }] }))).toMatch(/workouts\[0\]\.exercises\[0\]\.exerciseId/);
  });
});
