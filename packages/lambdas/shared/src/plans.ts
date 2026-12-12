import { WEEKDAYS, type PlanSchedule, type Weekday } from './models';

/** Workout plans: shared validation (specs/workout-plan.md). */

/** Technical ceiling so every plan save is one ≤100-item transaction (spec P6). */
export const MAX_PLAN_WORKOUTS = 45;
export const MAX_EXERCISES_PER_WORKOUT = 50;
/** endDate may be at most startDate + 365 days (spec P6). */
export const MAX_PLAN_SPAN_DAYS = 365;

const DAY_MS = 24 * 60 * 60 * 1000;

/** Parses a `YYYY-MM-DD` day key as a calendar date (UTC midnight, so no time-zone shift). */
export function parseDayKey(key: string): Date | undefined {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(key)) return undefined;
  const d = new Date(`${key}T00:00:00.000Z`);
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== key ? undefined : d;
}

/** Validates start/end day keys; returns an error message or undefined. */
export function validatePlanDates(startDate: unknown, endDate: unknown): string | undefined {
  if (typeof startDate !== 'string' || !parseDayKey(startDate)) return 'startDate must be YYYY-MM-DD';
  if (typeof endDate !== 'string' || !parseDayKey(endDate)) return 'endDate must be YYYY-MM-DD';
  const days = (parseDayKey(endDate)!.getTime() - parseDayKey(startDate)!.getTime()) / DAY_MS;
  if (days < 0) return 'endDate must not be before startDate';
  if (days > MAX_PLAN_SPAN_DAYS) return 'A plan can be at most one year long';
  return undefined;
}

/** Validates a schedule; returns it or an error message prefixed with `label`. */
export function parseSchedule(raw: unknown, label: string): PlanSchedule | string {
  const s = raw as Record<string, unknown> | null;
  if (typeof s !== 'object' || s === null) return `${label} must be an object`;
  if (s.type === 'days') {
    const days = s.days;
    if (!Array.isArray(days) || days.length === 0 || days.length > 7) return `${label}.days must list 1–7 weekdays`;
    if (!days.every((d) => WEEKDAYS.includes(d as Weekday))) return `${label}.days must be weekdays (mon–sun)`;
    if (new Set(days).size !== days.length) return `${label}.days must not repeat`;
    return { type: 'days', days: WEEKDAYS.filter((d) => days.includes(d)) };
  }
  if (s.type === 'frequency') {
    const n = s.timesPerWeek;
    if (typeof n !== 'number' || !Number.isInteger(n) || n < 1 || n > 7) {
      return `${label}.timesPerWeek must be an integer from 1 to 7`;
    }
    return { type: 'frequency', timesPerWeek: n };
  }
  return `${label}.type must be "days" or "frequency"`;
}
