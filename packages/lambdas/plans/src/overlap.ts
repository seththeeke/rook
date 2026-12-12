/** The plan whose dates overlap `[startDate, endDate]` (inclusive day keys), ignoring `exceptPlanId`. */
export function findOverlap<T extends { planId: string; startDate: string; endDate: string }>(
  plans: T[],
  startDate: string,
  endDate: string,
  exceptPlanId?: string
): T | undefined {
  // YYYY-MM-DD keys compare correctly as strings.
  return plans.find((p) => p.planId !== exceptPlanId && p.startDate <= endDate && startDate <= p.endDate);
}

/** "Dec 14, 2026" for messages (day keys are calendar days, so format in UTC). */
export function displayDay(key: string): string {
  const d = new Date(`${key}T00:00:00Z`);
  return d.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' });
}

export function overlapMessage(other: { name: string; startDate: string; endDate: string }): string {
  return `These dates overlap your plan "${other.name}" (${displayDay(other.startDate)} – ${displayDay(other.endDate)}). Only one plan can be active at a time, so change the dates or delete that plan.`;
}
