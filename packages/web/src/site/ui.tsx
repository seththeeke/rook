import { useRef, type ReactNode } from 'react';
import { APP_STORE_URL } from './config';
import { useInView } from './hooks';

/** Fades, lifts and un-blurs its children the first time they scroll into view. */
export function Reveal({
  children,
  delayMs = 0,
  className = '',
}: {
  children: ReactNode;
  delayMs?: number;
  className?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const inView = useInView(ref, 0.15);
  return (
    <div
      ref={ref}
      style={{ transitionDelay: `${delayMs}ms` }}
      className={`transition-all duration-1000 ease-[cubic-bezier(0.2,0.8,0.2,1)] ${
        inView ? 'translate-y-0 opacity-100 blur-0' : 'translate-y-10 opacity-0 blur-sm'
      } ${className}`}
    >
      {children}
    </div>
  );
}

export function Eyebrow({ children, tone = 'text-primary-light' }: { children: ReactNode; tone?: string }) {
  return <p className={`mb-3 text-xs font-semibold uppercase tracking-[0.32em] ${tone}`}>{children}</p>;
}

export function SectionTitle({ children, className = '' }: { children: ReactNode; className?: string }) {
  return (
    <h2 className={`font-display text-4xl font-extrabold leading-[1.02] tracking-tight sm:text-5xl lg:text-6xl ${className}`}>
      {children}
    </h2>
  );
}

/**
 * The one call to action: download Rook from the App Store. A placeholder in the badge's style; before
 * launch, swap in Apple's official "Download on the App Store" badge artwork and the real link
 * (see specs/app-store-readiness.md).
 */
export function AppStoreButton({ size = 'lg' }: { size?: 'md' | 'lg' }) {
  const lg = size === 'lg';
  return (
    <a
      href={APP_STORE_URL}
      aria-label="Download Rook on the App Store"
      className={`inline-flex items-center gap-2.5 rounded-xl border border-white/25 bg-black text-white transition hover:border-white/50 hover:bg-[#111] ${
        lg ? 'px-5 py-2.5' : 'px-3.5 py-1.5'
      }`}
    >
      <svg aria-hidden viewBox="0 0 384 512" className={lg ? 'h-7 w-7' : 'h-5 w-5'} fill="currentColor">
        <path d="M318.7 268.7c-.2-36.7 16.4-64.4 50-84.8-18.8-26.9-47.2-41.7-84.7-44.6-35.5-2.8-74.3 20.7-88.5 20.7-15 0-49.4-19.7-76.4-19.7C63.3 141.2 4 184.8 4 273.5q0 39.3 14.4 81.2c12.8 36.7 59 126.7 107.2 125.2 25.2-.6 43-17.9 75.8-17.9 31.8 0 48.3 17.9 76.4 17.9 48.6-.7 90.4-82.5 102.6-119.3-65.2-30.7-61.7-90-61.7-91.9zm-56.6-164.2c27.3-32.4 24.8-61.9 24-72.5-24.1 1.4-52 16.4-67.9 34.9-17.5 19.8-27.8 44.3-25.6 71.9 26.1 2 49.9-11.4 69.5-34.3z" />
      </svg>
      <span className="flex flex-col text-left leading-none">
        <span className={lg ? 'text-[11px]' : 'text-[9px]'}>Download on the</span>
        <span className={`font-semibold tracking-tight ${lg ? 'mt-0.5 text-xl' : 'mt-px text-base'}`}>App Store</span>
      </span>
    </a>
  );
}

/** An iPhone-shaped frame for the static screen illustrations. */
export function Phone({ children, className = '' }: { children: ReactNode; className?: string }) {
  return (
    <div
      className={`relative mx-auto w-[300px] rounded-[3rem] border border-white/15 bg-gradient-to-b from-[#2a2a33] to-[#121218] p-[9px] shadow-[0_40px_120px_-20px_rgba(124,92,250,0.45)] ${className}`}
    >
      <div className="relative h-[610px] overflow-hidden rounded-[2.5rem] bg-rook-canvas">
        <div className="absolute left-1/2 top-3 z-20 h-[26px] w-[92px] -translate-x-1/2 rounded-full bg-black" />
        <div className="absolute inset-x-0 top-0 z-10 flex justify-between px-7 pt-3.5 text-[11px] font-semibold">
          <span>9:41</span>
          <span className="flex items-center gap-1">
            <span className="h-2 w-3 rounded-[2px] bg-white/90" />
          </span>
        </div>
        <div className="h-full px-4 pb-6 pt-14">{children}</div>
      </div>
    </div>
  );
}

export function Card({ children, className = '' }: { children: ReactNode; className?: string }) {
  return <div className={`rounded-2xl border border-white/[0.07] bg-rook-surface p-4 ${className}`}>{children}</div>;
}

/** Where a tap lands on a screenshot, as fractions of its width and height. */
export type TapPoint = { x: number; y: number };

/**
 * An iPhone frame around a real app screenshot (captured from the iOS app in demo mode; see
 * packages/web/scripts/import-app-screens.py). Simulator captures have no camera cutout, so the frame
 * draws the Dynamic Island. `tap` shows a pulsing touch where the next tap lands.
 */
export function ScreenPhone({
  src,
  alt,
  tap,
  className = '',
  eager = false,
}: {
  src: string;
  alt: string;
  tap?: TapPoint;
  className?: string;
  eager?: boolean;
}) {
  return (
    <div
      className={`relative mx-auto w-[300px] rounded-[3rem] border border-white/15 bg-gradient-to-b from-[#2a2a33] to-[#121218] p-[9px] shadow-[0_40px_120px_-20px_rgba(124,92,250,0.45)] ${className}`}
    >
      <div className="relative aspect-[1320/2868] overflow-hidden rounded-[2.5rem] bg-black">
        <img
          src={src}
          alt={alt}
          loading={eager ? 'eager' : 'lazy'}
          decoding="async"
          className="absolute inset-0 h-full w-full object-cover"
        />
        <div aria-hidden className="absolute left-1/2 top-[1.15%] h-[4%] w-[29%] -translate-x-1/2 rounded-full bg-black" />
        {tap && (
          <span
            aria-hidden
            className="pointer-events-none absolute h-12 w-12 -translate-x-1/2 -translate-y-1/2"
            style={{ left: `${tap.x * 100}%`, top: `${tap.y * 100}%` }}
          >
            <span className="absolute inset-0 animate-[rk-ping_1.4s_ease-out_infinite] rounded-full bg-white/40" />
            <span className="absolute inset-3 rounded-full border-2 border-white/90 bg-white/30 shadow-[0_0_20px_rgba(255,255,255,0.6)]" />
          </span>
        )}
      </div>
    </div>
  );
}
