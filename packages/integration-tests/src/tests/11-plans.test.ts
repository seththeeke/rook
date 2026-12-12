import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { getTestToken, getTestToken2 } from '../helpers/auth';
import { makeClient } from '../helpers/client';

// Workout plans (specs/workout-plan.md). Creates one plan for the test user and deletes it at the end.
describe.skipIf(!process.env.API_BASE_URL)('Workout plans', () => {
  let client: ReturnType<typeof makeClient>;
  let planId: string | undefined;

  const bench = { exerciseId: 'chest-barbell-bench-press', exerciseName: 'Barbell Bench Press', modality: 'sets_reps', sets: 3, reps: 8 };
  const plan = {
    name: 'Integration test plan',
    startDate: '2026-12-14',
    endDate: '2027-01-11',
    workouts: [
      { name: 'Push', schedule: { type: 'days', days: ['fri', 'mon', 'wed'] }, exercises: [bench] },
      { name: 'Run', schedule: { type: 'frequency', timesPerWeek: 2 }, exercises: [{ exerciseId: 'cardio-treadmill-run', exerciseName: 'Treadmill Run', modality: 'duration', durationSeconds: 1800 }] },
    ],
  };

  beforeAll(async () => {
    client = makeClient(await getTestToken());
  });

  afterAll(async () => {
    if (planId) await client.delete(`/plans/${planId}`);
  });

  it('POST /heatmap/plan simulates the first 30 days', async () => {
    const res = await client.post('/heatmap/plan', { startDate: '2026-12-14', endDate: '2027-03-14', workouts: [plan.workouts[0]] });
    expect(res.status).toBe(200);
    expect(res.data.days).toBe(30);
    expect(res.data.sessionCount).toBe(13);
    const chest = res.data.muscles.find((m: { muscle: string }) => m.muscle === 'middle_chest');
    expect(chest?.score).toBe(91);
  });

  it('POST /plans creates a plan with weekdays in calendar order', async () => {
    const res = await client.post('/plans', plan);
    expect(res.status).toBe(201);
    planId = res.data.planId;
    expect(res.data.workoutCount).toBe(2);
    expect(res.data.workouts[0].schedule.days).toEqual(['mon', 'wed', 'fri']);
  });

  it('POST /plans rejects an invalid plan', async () => {
    const res = await client.post('/plans', { ...plan, endDate: '2026-12-01' });
    expect(res.status).toBe(400);
  });

  it('POST /plans rejects a plan overlapping an existing one (409)', async () => {
    const res = await client.post('/plans', { ...plan, startDate: '2027-01-11', endDate: '2027-02-01' });
    expect(res.status).toBe(409);
    expect(res.data.error).toMatch(/overlap/);
  });

  it('GET /plans lists summaries without workouts', async () => {
    const res = await client.get('/plans');
    expect(res.status).toBe(200);
    const found = res.data.find((p: { planId: string }) => p.planId === planId);
    expect(found?.workoutCount).toBe(2);
    expect(found?.workouts).toBeUndefined();
  });

  it('PUT /plans/:id replaces workouts and keeps createdAt', async () => {
    const before = await client.get(`/plans/${planId}`);
    const res = await client.put(`/plans/${planId}`, { ...plan, name: 'Renamed', workouts: [plan.workouts[0]] });
    expect(res.status).toBe(200);
    expect(res.data.name).toBe('Renamed');
    expect(res.data.createdAt).toBe(before.data.createdAt);
    const after = await client.get(`/plans/${planId}`);
    expect(after.data.workouts.map((w: { name: string }) => w.name)).toEqual(['Push']);
  });

  it('another user cannot read the plan', async () => {
    if (!process.env.TEST_USER_2_EMAIL || !process.env.TEST_USER_2_PASSWORD) return;
    const other = makeClient(await getTestToken2());
    expect((await other.get(`/plans/${planId}`)).status).toBe(404);
    expect((await other.delete(`/plans/${planId}`)).status).toBe(404);
  });

  it('DELETE /plans/:id removes the plan', async () => {
    expect((await client.delete(`/plans/${planId}`)).status).toBe(204);
    expect((await client.get(`/plans/${planId}`)).status).toBe(404);
    planId = undefined;
  });
});
