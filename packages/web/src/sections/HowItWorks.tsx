import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Eyebrow, Reveal, ScreenPhone, SectionTitle, type TapPoint } from '../site/ui';
import { useInView, useReducedMotion, useStickyProgress } from '../site/hooks';

/** One screen in a step: a real capture from the app, and where the next tap lands. */
type Frame = { src: string; alt: string; tap?: TapPoint };

type Step = {
  id: string;
  label: string;
  title: string;
  body: string;
  frames: Frame[];
};

// Screens are real captures of the iOS app in demo mode (ios-app/scripts/capture-screenshots.sh, then
// packages/web/scripts/import-app-screens.py). Tap points come from the capture's taps.json.
const STEPS: Step[] = [
  {
    id: 'unlock',
    label: 'Unlock',
    title: 'Your week is waiting on your home screen.',
    body: 'Unlock your phone and Rook’s widget is already there: workouts and sauna sessions this month, today’s steps, and the days you’ve trained this week.',
    frames: [{ src: '/app/home.jpg', alt: 'iPhone home screen with the Rook widget showing 20 workouts, 4 saunas and 8,432 steps' }],
  },
  {
    id: 'open',
    label: 'Open',
    title: 'Tap Rook.',
    body: 'One tap opens your dashboard: your streak, the last 30 days, personal records and this week, ready before your first warm-up set.',
    frames: [{ src: '/app/home.jpg', alt: 'Tapping the Rook app icon on the home screen', tap: { x: 0.389, y: 0.466 } }],
  },
  {
    id: 'add',
    label: 'Add',
    title: 'Hit + to start a workout.',
    body: 'The + button is always in reach. Build with AI, pick exercises yourself, repeat a past workout, or log a sauna session.',
    frames: [
      { src: '/app/dashboard.jpg', alt: 'Rook dashboard with streak, stats and personal records', tap: { x: 0.873, y: 0.906 } },
      { src: '/app/new-workout.jpg', alt: 'New workout options: Generate with AI, build it yourself, repeat a past workout, sauna', tap: { x: 0.5, y: 0.256 } },
    ],
  },
  {
    id: 'ai',
    label: 'Build with AI',
    title: 'Describe it. Rook builds it.',
    body: 'Type “push day, 45 minutes, focus on chest”. Rook checks your goals, your recent workouts and your gym’s equipment, then lays out exercises, sets, reps and the weights you used last time. Review it, tweak anything, go.',
    frames: [
      { src: '/app/ai-prompt.jpg', alt: 'Describing a workout to the AI builder', tap: { x: 0.5, y: 0.593 } },
      { src: '/app/ai-progress.jpg', alt: 'The AI builder reviewing goals, recent workouts and gym equipment' },
      { src: '/app/ai-review.jpg', alt: 'The generated push-day workout ready to review', tap: { x: 0.5, y: 0.919 } },
    ],
  },
  {
    id: 'start',
    label: 'Start',
    title: 'Start, and log as you go.',
    body: 'Last time’s weight is already filled in. Nudge it with −5, +5, +10, +25 or +50, tap Next, and Rook saves every set as you go.',
    frames: [{ src: '/app/execution.jpg', alt: 'Workout in progress: Barbell Bench Press, 4 sets of 6 at 200 lbs' }],
  },
  {
    id: 'lock',
    label: 'Lock',
    title: 'Lock your phone. Your workout keeps going.',
    body: 'Your timer, current exercise and weight stay on the Lock Screen and in the Dynamic Island. Pause or skip to the next lift without unlocking.',
    frames: [{ src: '/app/lock-screen.jpg', alt: 'iPhone Lock Screen showing the Rook workout Live Activity with pause and next buttons' }],
  },
];

const SCROLL_PER_STEP_VH = 60;
const FRAME_MS = 2200;

/** Cycles through a step's screens while it's showing (holds the last one when motion is reduced). */
function useFrameIndex(count: number, playing: boolean): number {
  const reduced = useReducedMotion();
  const [index, setIndex] = useState(0);
  useEffect(() => {
    setIndex(reduced ? count - 1 : 0);
    if (!playing || reduced || count < 2) return;
    const timer = window.setInterval(() => setIndex((i) => (i + 1) % count), FRAME_MS);
    return () => window.clearInterval(timer);
  }, [count, playing, reduced]);
  return index;
}

function StepScreen({ step, playing, eager = false }: { step: Step; playing: boolean; eager?: boolean }) {
  const index = useFrameIndex(step.frames.length, playing);
  const frame = step.frames[Math.min(index, step.frames.length - 1)];
  return (
    <AnimatePresence mode="wait">
      <motion.div
        key={frame.src + index}
        initial={{ opacity: 0, scale: 0.97 }}
        animate={{ opacity: 1, scale: 1 }}
        exit={{ opacity: 0, scale: 1.02 }}
        transition={{ duration: 0.35 }}
      >
        <ScreenPhone src={frame.src} alt={frame.alt} tap={frame.tap} eager={eager} />
      </motion.div>
    </AnimatePresence>
  );
}

function StepCopy({ step, index }: { step: Step; index: number }) {
  return (
    <div>
      <p className="mb-2 font-mono text-xs font-medium uppercase tracking-[0.25em] text-primary-light">
        {String(index + 1).padStart(2, '0')} · {step.label}
      </p>
      <h3 className="mb-3 font-display text-2xl font-bold leading-tight sm:text-3xl">{step.title}</h3>
      <p className="max-w-md leading-relaxed text-rook-muted">{step.body}</p>
    </div>
  );
}

/** Desktop: the section pins a phone while scrolling walks through the six steps. */
function PinnedStory() {
  const ref = useRef<HTMLDivElement>(null);
  const progress = useStickyProgress(ref);
  const count = STEPS.length;
  const active = Math.min(count - 1, Math.floor(progress * count));

  return (
    <div ref={ref} className="relative hidden lg:block" style={{ height: `calc(${count * SCROLL_PER_STEP_VH}vh + 100vh)` }}>
      <div className="sticky top-0 flex h-screen items-center">
        <div className="mx-auto grid w-full max-w-6xl grid-cols-[1fr_auto] items-center gap-16 px-8">
          <div>
            <ol aria-label="Steps" className="mb-10 grid grid-cols-6 gap-2">
              {STEPS.map((s, i) => {
                const fill = Math.min(1, Math.max(0, progress * count - i));
                return (
                  <li key={s.id} aria-current={i === active ? 'step' : undefined} className="flex flex-col gap-2">
                    <span className="h-1 overflow-hidden rounded-full bg-white/10">
                      <span
                        className="block h-full origin-left rounded-full bg-gradient-to-r from-primary to-[#ff9a6b]"
                        style={{ transform: `scaleX(${fill})` }}
                      />
                    </span>
                    <span className={`text-xs font-semibold transition-colors ${i === active ? 'text-white' : 'text-rook-faint'}`}>
                      {s.label}
                    </span>
                  </li>
                );
              })}
            </ol>
            <div className="relative min-h-[240px]">
              <AnimatePresence mode="wait">
                <motion.div
                  key={STEPS[active].id}
                  initial={{ opacity: 0, y: 24, filter: 'blur(8px)' }}
                  animate={{ opacity: 1, y: 0, filter: 'blur(0px)' }}
                  exit={{ opacity: 0, y: -24, filter: 'blur(8px)' }}
                  transition={{ duration: 0.45, ease: [0.22, 1, 0.36, 1] }}
                >
                  <p aria-hidden className="pointer-events-none absolute -right-2 -top-16 select-none font-display text-[11rem] font-black leading-none text-white/[0.03]">
                    {String(active + 1).padStart(2, '0')}
                  </p>
                  <StepCopy step={STEPS[active]} index={active} />
                </motion.div>
              </AnimatePresence>
            </div>
          </div>
          <div className="relative origin-center [@media(max-height:900px)]:scale-[0.85] [@media(max-height:780px)]:scale-75">
            <div aria-hidden className="absolute -inset-12 rounded-full bg-primary/20 blur-[90px]" />
            <StepScreen key={STEPS[active].id} step={STEPS[active]} playing />
          </div>
        </div>
      </div>
    </div>
  );
}

function StackedStep({ step, index }: { step: Step; index: number }) {
  const ref = useRef<HTMLDivElement>(null);
  const inView = useInView(ref, 0.35);
  return (
    <div ref={ref}>
      <Reveal className="grid items-center gap-10 md:grid-cols-2">
        <StepCopy step={step} index={index} />
        <StepScreen step={step} playing={inView} />
      </Reveal>
    </div>
  );
}

/** Phones and tablets: the same story, stacked. */
function StackedStory() {
  return (
    <div className="mx-auto max-w-6xl space-y-24 px-4 pb-8 sm:px-8 lg:hidden">
      {STEPS.map((s, i) => (
        <StackedStep key={s.id} step={s} index={i} />
      ))}
    </div>
  );
}

export function HowItWorks() {
  return (
    <section id="how-it-works" className="relative scroll-mt-16 pt-24">
      <div className="mx-auto mb-16 max-w-6xl px-4 sm:px-8 lg:mb-0">
        <Reveal>
          <Eyebrow>How it works</Eyebrow>
          <SectionTitle>
            From unlock to last rep,
            <br />
            <span className="text-rook-muted">in six taps.</span>
          </SectionTitle>
        </Reveal>
      </div>
      <PinnedStory />
      <StackedStory />
    </section>
  );
}
