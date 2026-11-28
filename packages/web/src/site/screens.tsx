import { Check } from 'lucide-react';

/*
 * Small HTML illustrations still used by the Live Activity and Widgets sections. The app screens
 * elsewhere on the page are real captures (public/app/).
 */

export const WORKOUT = [
  { name: 'Barbell Bench Press', sets: 4, reps: 6, weight: 185 },
  { name: 'Incline Dumbbell Press', sets: 3, reps: 10, weight: 60 },
  { name: 'Weighted Pull-Up', sets: 4, reps: 6, weight: 25 },
  { name: 'Seated Cable Row', sets: 3, reps: 12, weight: 140 },
  { name: 'Lateral Raise', sets: 3, reps: 15, weight: 20 },
  { name: 'Triceps Pushdown', sets: 3, reps: 12, weight: 55 },
];

const WEEK = [
  { d: 'M', done: true },
  { d: 'T', done: false },
  { d: 'W', done: true },
  { d: 'T', done: true },
  { d: 'F', done: true },
  { d: 'S', done: false, today: true },
  { d: 'S', done: false },
];

export function WeekStrip({ fillToday = false, compact = false }: { fillToday?: boolean; compact?: boolean }) {
  return (
    <div className="flex justify-between">
      {WEEK.map((day, i) => {
        const done = day.done || (fillToday && day.today);
        return (
          <div key={i} className="flex flex-col items-center gap-1.5">
            <div
              className={`flex items-center justify-center rounded-full border transition-all duration-500 ${
                compact ? 'h-5 w-5 sm:h-7 sm:w-7' : 'h-7 w-7'
              } ${
                done
                  ? 'border-transparent bg-primary shadow-[0_0_14px_rgba(124,92,250,0.6)]'
                  : day.today
                    ? 'border-primary bg-primary/10'
                    : 'border-white/[0.07] bg-rook-elevated'
              }`}
            >
              {done && <Check className={compact ? 'h-3 w-3 sm:h-3.5 sm:w-3.5' : 'h-3.5 w-3.5'} strokeWidth={3} />}
            </div>
            <span className={`text-[9px] ${day.today ? 'font-bold text-primary-light' : 'text-rook-muted'}`}>{day.d}</span>
          </div>
        );
      })}
    </div>
  );
}
