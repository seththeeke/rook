import { describe, expect, it } from 'vitest';
import { HeatmapMuscle as M } from '@rook/shared';
import {
  calculateDashboardHeatmap,
  calculateRange,
  calculateWorkoutHeatmap,
  effectiveSets,
  repFactor,
  scoreAgainst,
  workoutLoad,
  type CatalogLookup,
  type HeatmapWorkoutInput,
} from '../src/heatmap-calculation-service';
import { parseWorkoutBody } from '../src/index';

const catalog: CatalogLookup = new Map([
  ['bench', { modality: 'sets_reps', muscleTargets: [
    { muscle: M.MIDDLE_CHEST, weight: 1 },
    { muscle: M.FRONT_DELTOIDS, weight: 0.33 },
    { muscle: M.TRICEPS, weight: 0.33 },
  ] }],
  ['pushup', { modality: 'sets_reps', muscleTargets: [
    { muscle: M.MIDDLE_CHEST, weight: 1 },
    { muscle: M.TRICEPS, weight: 0.33 },
  ] }],
  ['curl', { modality: 'sets_reps', muscleTargets: [
    { muscle: M.BICEPS, weight: 1 },
    { muscle: M.FOREARMS, weight: 0.33 },
  ] }],
  ['dip', { modality: 'sets_reps', muscleTargets: [{ muscle: M.MIDDLE_CHEST, weight: 0.33 }] }],
  ['plank', { modality: 'duration', muscleTargets: [{ muscle: M.ABS, weight: 1 }] }],
  ['sauna', { modality: 'duration', muscleTargets: [] }],
  ['unmapped', { modality: 'sets_reps' }],
]);

const byMuscle = <T extends { muscle: string }>(list: T[]) => Object.fromEntries(list.map((m) => [m.muscle, m]));

describe('repFactor', () => {
  it('discounts below 6 and above 30 reps', () => {
    expect(repFactor(5)).toBe(0.75);
    expect(repFactor(6)).toBe(1);
    expect(repFactor(30)).toBe(1);
    expect(repFactor(31)).toBe(0.75);
    expect(repFactor(undefined)).toBe(1);
    expect(repFactor(null)).toBe(1);
  });
});

describe('effectiveSets', () => {
  it('uses sets × repFactor for sets_reps and burnout', () => {
    expect(effectiveSets({ exerciseId: 'bench', sets: 3, reps: 8 }, catalog.get('bench'))).toBe(3);
    expect(effectiveSets({ exerciseId: 'bench', modality: 'burnout', sets: 2, reps: 40 }, catalog.get('bench'))).toBe(1.5);
    expect(effectiveSets({ exerciseId: 'bench', reps: 8 }, catalog.get('bench'))).toBe(0);
  });

  it('counts duration as a flat sets ?? 1 regardless of length', () => {
    expect(effectiveSets({ exerciseId: 'plank', durationSeconds: 1800 }, catalog.get('plank'))).toBe(1);
    expect(effectiveSets({ exerciseId: 'plank', sets: 3, durationSeconds: 60 }, catalog.get('plank'))).toBe(3);
  });

  it('falls back to catalog modality when the input has none', () => {
    expect(effectiveSets({ exerciseId: 'plank', reps: 2 }, catalog.get('plank'))).toBe(1);
  });

  it('is zero for skipped, unknown, unmapped and empty-target exercises', () => {
    expect(effectiveSets({ exerciseId: 'bench', sets: 3, reps: 8, skipped: true }, catalog.get('bench'))).toBe(0);
    expect(effectiveSets({ exerciseId: 'nope', sets: 3, reps: 8 }, undefined)).toBe(0);
    expect(effectiveSets({ exerciseId: 'unmapped', sets: 3, reps: 8 }, catalog.get('unmapped'))).toBe(0);
    expect(effectiveSets({ exerciseId: 'sauna', sets: 1 }, catalog.get('sauna'))).toBe(0);
  });

  it('ignores negative or non-finite sets', () => {
    expect(effectiveSets({ exerciseId: 'bench', sets: -3, reps: 8 }, catalog.get('bench'))).toBe(0);
    expect(effectiveSets({ exerciseId: 'bench', sets: NaN, reps: 8 }, catalog.get('bench'))).toBe(0);
  });
});

describe('scoreAgainst', () => {
  it('clamps to 100, floors positive load at 1, and is 0 for no load', () => {
    expect(scoreAgainst(12, 6)).toBe(100);
    expect(scoreAgainst(0.01, 6)).toBe(1);
    expect(scoreAgainst(0, 6)).toBe(0);
    expect(scoreAgainst(3, 6)).toBe(50);
  });
});

describe('calculateWorkoutHeatmap', () => {
  it('matches the spec worked example', () => {
    const result = calculateWorkoutHeatmap(
      [
        { exerciseId: 'bench', sets: 3, reps: 8 },
        { exerciseId: 'pushup', sets: 3, reps: 15 },
        { exerciseId: 'curl', sets: 3, reps: 4 },
      ],
      catalog
    );
    const m = byMuscle(result.muscles);
    expect(result.sessionTarget).toBe(6);
    expect(m.middle_chest).toEqual({ muscle: 'middle_chest', score: 100, weightedSets: 6 });
    expect(m.triceps).toEqual({ muscle: 'triceps', score: 33, weightedSets: 1.98 });
    expect(m.front_deltoids.score).toBe(17);
    expect(m.biceps).toEqual({ muscle: 'biceps', score: 38, weightedSets: 2.25 });
    expect(m.forearms.score).toBe(12);
    expect(result.muscles[0].muscle).toBe('middle_chest');
  });

  it('sums primary and secondary contributions before comparing (3×1 + 6×0.33 → 83)', () => {
    const result = calculateWorkoutHeatmap(
      [
        { exerciseId: 'pushup', sets: 3, reps: 10 },
        { exerciseId: 'dip', sets: 6, reps: 10 },
      ],
      catalog
    );
    expect(byMuscle(result.muscles).middle_chest.score).toBe(83);
  });

  it('omits zero-load muscles and reports unmapped/unknown exercises once (not empty-target ones)', () => {
    const result = calculateWorkoutHeatmap(
      [
        { exerciseId: 'unmapped', sets: 3, reps: 8 },
        { exerciseId: 'unmapped', sets: 3, reps: 8 },
        { exerciseId: 'nope', sets: 3, reps: 8 },
        { exerciseId: 'sauna', durationSeconds: 1200 },
      ],
      catalog
    );
    expect(result.muscles).toEqual([]);
    expect(result.unmappedExerciseIds).toEqual(['unmapped', 'nope']);
  });

  it('returns an empty heatmap for no exercises', () => {
    expect(calculateWorkoutHeatmap([], catalog)).toEqual({ sessionTarget: 6, muscles: [], unmappedExerciseIds: [] });
  });
});

describe('window aggregation', () => {
  const now = new Date('2026-12-12T12:00:00.000Z');
  const daysAgo = (d: number) => new Date(now.getTime() - d * 86_400_000).toISOString();
  const chestDay = (completedAt: string): HeatmapWorkoutInput => ({
    completedAt,
    exercises: [
      { exerciseId: 'bench', sets: 3, reps: 8 },
      { exerciseId: 'pushup', sets: 3, reps: 15 },
    ],
  });

  it('matches the spec worked example (8 chest days in 30 days)', () => {
    const workouts = Array.from({ length: 8 }, (_, i) => chestDay(daysAgo(i * 3 + 1)));
    const r30 = calculateRange(workouts, catalog, 30, now);
    const m = byMuscle(r30.muscles);
    expect(r30.workoutCount).toBe(8);
    expect(m.middle_chest.weeklySets).toBe(11.2);
    expect(m.middle_chest.score).toBe(100);
    expect(m.triceps.weeklySets).toBe(3.7);
    expect(m.triceps.score).toBe(37);

    const r90 = calculateRange(workouts, catalog, 90, now);
    expect(byMuscle(r90.muscles).middle_chest.weeklySets).toBe(3.73);
    expect(byMuscle(r90.muscles).middle_chest.score).toBe(37);
  });

  it('includes only workouts inside each window', () => {
    const workouts = [chestDay(daysAgo(10)), chestDay(daysAgo(45)), chestDay(daysAgo(80)), chestDay(daysAgo(100))];
    const result = calculateDashboardHeatmap(workouts, catalog, now);
    expect(result.weeklyTarget).toBe(10);
    expect(result.generatedAt).toBe(now.toISOString());
    expect(result.ranges['30'].workoutCount).toBe(1);
    expect(result.ranges['60'].workoutCount).toBe(2);
    expect(result.ranges['90'].workoutCount).toBe(3);
    expect(result.ranges['90'].days).toBe(90);
  });

  it('returns empty muscle lists when there are no workouts', () => {
    const result = calculateDashboardHeatmap([], catalog, now);
    expect(Object.keys(result.ranges)).toEqual(['30', '60', '90']);
    expect(result.ranges['30']).toEqual({ days: 30, workoutCount: 0, muscles: [] });
  });

  it('per-workout load equals workoutLoad', () => {
    const load = workoutLoad(chestDay(now.toISOString()).exercises, catalog);
    expect(load.get(M.MIDDLE_CHEST)).toBe(6);
  });
});

describe('parseWorkoutBody', () => {
  it('accepts a valid body with nulls', () => {
    const body = JSON.stringify({
      exercises: [{ exerciseId: 'bench', modality: 'sets_reps', sets: 3, reps: 8, durationSeconds: null, skipped: false }],
    });
    expect(parseWorkoutBody(body)).toEqual([
      { exerciseId: 'bench', modality: 'sets_reps', sets: 3, reps: 8, durationSeconds: null, skipped: false },
    ]);
  });

  it('accepts base64 bodies', () => {
    const body = Buffer.from(JSON.stringify({ exercises: [] })).toString('base64');
    expect(parseWorkoutBody(body, true)).toEqual([]);
  });

  it('rejects malformed input', () => {
    expect(parseWorkoutBody(undefined)).toMatch(/required/);
    expect(parseWorkoutBody('{')).toMatch(/JSON/);
    expect(parseWorkoutBody('{}')).toMatch(/array/);
    expect(parseWorkoutBody(JSON.stringify({ exercises: [{}] }))).toMatch(/exerciseId/);
    expect(parseWorkoutBody(JSON.stringify({ exercises: [{ exerciseId: 'x', sets: -1 }] }))).toMatch(/sets/);
    expect(parseWorkoutBody(JSON.stringify({ exercises: [{ exerciseId: 'x', reps: '8' }] }))).toMatch(/reps/);
    expect(parseWorkoutBody(JSON.stringify({ exercises: [{ exerciseId: 'x', skipped: 'no' }] }))).toMatch(/skipped/);
    const tooMany = Array.from({ length: 51 }, () => ({ exerciseId: 'x' }));
    expect(parseWorkoutBody(JSON.stringify({ exercises: tooMany }))).toMatch(/at most 50/);
  });
});
