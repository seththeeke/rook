import { motion } from 'framer-motion';
import { PulseCanvas } from './PulseCanvas';
import { AppStoreButton, ScreenPhone } from '../site/ui';

const HEADLINE = [['Build', 'it.'], ['Start', 'it.'], ['Log', 'every', 'rep.']];
const WORD_DELAY_MS = 90;
const LINE_PAUSE_MS = 220;

/** The headline, word by word: each word rises out of a blur, and the last line shimmers. */
function KineticHeadline() {
  let index = 0;
  return (
    <h1
      aria-label={HEADLINE.map((l) => l.join(' ')).join(' ')}
      className="font-display text-[3.4rem] font-black leading-[0.92] tracking-[-0.03em] sm:text-7xl lg:text-[5.75rem]"
    >
      {HEADLINE.map((line, li) => (
        <span key={li} aria-hidden className="block">
          {line.map((word) => {
            const delay = index * WORD_DELAY_MS + li * LINE_PAUSE_MS;
            index += 1;
            return (
              <span
                key={word}
                className="mr-[0.22em] inline-block animate-[rk-rise_0.9s_cubic-bezier(0.2,0.8,0.2,1)_both]"
                style={{ animationDelay: `${delay}ms` }}
              >
                <span className={li === HEADLINE.length - 1 ? 'rk-gradient-text' : undefined}>{word}</span>
              </span>
            );
          })}
        </span>
      ))}
    </h1>
  );
}

export function Hero() {
  return (
    <section className="relative flex min-h-[100svh] items-center overflow-hidden pt-16">
      <PulseCanvas />
      <div aria-hidden className="rk-vignette pointer-events-none absolute inset-0" />

      <div className="relative mx-auto grid w-full max-w-6xl items-center gap-14 px-4 py-16 sm:px-8 lg:grid-cols-[1.15fr_0.85fr]">
        <div>
          <KineticHeadline />
          <p
            className="mt-8 max-w-xl animate-[rk-rise_0.9s_ease-out_both] text-lg leading-relaxed text-rook-muted sm:text-xl"
            style={{ animationDelay: '900ms' }}
          >
            Rook is the simplest way to build and track your daily lifts.
          </p>
          <div
            className="mt-10 flex animate-[rk-rise_0.9s_ease-out_both] flex-wrap items-center gap-x-8 gap-y-5"
            style={{ animationDelay: '1100ms' }}
          >
            <AppStoreButton />
            <a
              href="#how-it-works"
              className="text-base font-medium text-rook-muted underline-offset-8 transition hover:text-white hover:underline"
            >
              See how it works
            </a>
          </div>
        </div>

        <motion.div
          className="relative mx-auto"
          initial={{ opacity: 0, y: 40, rotate: -4 }}
          animate={{ opacity: 1, y: 0, rotate: 0 }}
          transition={{ duration: 1.1, delay: 0.5, ease: [0.22, 1, 0.36, 1] }}
        >
          <div aria-hidden className="absolute -inset-10 rounded-full bg-primary/25 blur-[90px]" />
          <div className="animate-[rk-float_7s_ease-in-out_infinite]">
            <ScreenPhone src="/app/dashboard.jpg" alt="The Rook dashboard: 6-day streak, 20 workouts this month, steps and personal records" eager />
          </div>
        </motion.div>
      </div>

    </section>
  );
}
