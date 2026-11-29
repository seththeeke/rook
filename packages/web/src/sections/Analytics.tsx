import type { ReactNode } from 'react';
import { CalendarRange, LineChart, TrendingUp } from 'lucide-react';
import { Eyebrow, Reveal, SectionTitle } from '../site/ui';

/** A card cropped from a real app screenshot (see packages/web/scripts/import-app-screens.py). */
function AppCard({ src, alt }: { src: string; alt: string }) {
  return (
    <div className="overflow-hidden rounded-[1.75rem] border border-white/10 bg-rook-canvas shadow-[0_30px_80px_-30px_rgba(124,92,250,0.55)]">
      <img src={src} alt={alt} loading="lazy" decoding="async" className="block w-full" />
    </div>
  );
}

function Caption({ icon, title }: { icon: ReactNode; title: string }) {
  return (
    <h3 className="mt-5 flex items-center gap-2 font-display text-xl font-bold">
      {icon}
      {title}
    </h3>
  );
}

/** The exercise trend chart, Personal Records filter and Recent Exercises, straight from the app. */
export function Analytics() {
  return (
    <section id="analytics" className="relative scroll-mt-16 py-28">
      <div aria-hidden className="absolute left-1/2 top-40 h-72 w-[38rem] -translate-x-1/2 rounded-full bg-primary/15 blur-[120px]" />
      <div className="relative mx-auto max-w-6xl px-4 sm:px-8">
        <Reveal>
          <Eyebrow tone="text-mint">Analytics</Eyebrow>
          <SectionTitle className="mb-6">
            Watch yourself
            <br />
            <span className="text-rook-muted">get stronger.</span>
          </SectionTitle>
          <p className="max-w-2xl text-lg leading-relaxed text-rook-muted">
            Visualize your progressive overload per exercise for every lift.
          </p>
        </Reveal>

        <div className="mt-16 grid gap-10 lg:grid-cols-[1.15fr_0.85fr] lg:gap-12">
          <Reveal>
            <AppCard
              src="/app/card-trend.jpg"
              alt="Barbell Bench Press trend: 200 lbs latest, up 40 lbs (25%), charted over all time, with best, sessions and starting weight"
            />
            <Caption icon={<LineChart className="h-5 w-5 text-primary-light" />} title="Every lift, charted" />
          </Reveal>

          <div className="space-y-12">
            <Reveal delayMs={120}>
              <AppCard
                src="/app/card-records.jpg"
                alt="Personal Records for the last 30 days: Leg Press 390 lbs, Deadlift 310 lbs, Back Squat 270 lbs, with sparklines"
              />
              <Caption icon={<CalendarRange className="h-5 w-5 text-gold" />} title="PRs for any window" />
            </Reveal>
            <Reveal delayMs={200}>
              <AppCard
                src="/app/card-recent.jpg"
                alt="Recent Exercises: Barbell Bench Press 200 lbs, Incline Dumbbell Press 62.5 lbs, Lateral Raise 22.5 lbs, all yesterday"
              />
              <Caption icon={<TrendingUp className="h-5 w-5 text-mint" />} title="Your latest lifts at a glance" />
            </Reveal>
          </div>
        </div>
      </div>
    </section>
  );
}
