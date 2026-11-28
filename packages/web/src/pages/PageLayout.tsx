import { useEffect, type ReactNode } from 'react';
import { Header } from '../sections/Header';
import { Footer } from '../sections/Closing';

/** Shell for the standalone pages (/policy, /terms, /support): site header and footer, readable column. */
export function PageLayout({
  title,
  eyebrow,
  subtitle,
  children,
}: {
  title: string;
  eyebrow: string;
  subtitle?: ReactNode;
  children: ReactNode;
}) {
  useEffect(() => {
    document.title = `${title} · Rook`;
    // Deep links like /policy#ai land on their section; the content renders after the browser's own
    // anchor lookup, so scroll to it here.
    const target = window.location.hash ? document.getElementById(window.location.hash.slice(1)) : null;
    if (target) target.scrollIntoView();
    else window.scrollTo(0, 0);
  }, [title]);

  return (
    <div id="top">
      <div className="rk-page-bg" aria-hidden />
      <Header />
      <main className="mx-auto max-w-3xl px-4 pb-24 pt-32 sm:px-8">
        <p className="mb-3 text-xs font-semibold uppercase tracking-[0.32em] text-primary-light">{eyebrow}</p>
        <h1 className="font-display text-4xl font-extrabold leading-[1.05] tracking-tight sm:text-5xl">{title}</h1>
        {subtitle && <div className="mt-4 text-rook-muted">{subtitle}</div>}
        <div className="mt-12">{children}</div>
      </main>
      <Footer />
    </div>
  );
}

/** A numbered or titled section of a legal document. */
export function DocSection({ id, title, children }: { id?: string; title: string; children: ReactNode }) {
  return (
    <section id={id} className="mb-10 scroll-mt-24">
      <h2 className="mb-3 font-display text-xl font-bold text-white">{title}</h2>
      <div className="space-y-3 leading-relaxed text-rook-muted [&_a]:text-primary-light [&_a:hover]:underline [&_li]:ml-5 [&_li]:list-disc [&_strong]:text-white [&_ul]:space-y-1.5">
        {children}
      </div>
    </section>
  );
}

/** Highlighted box for the points that matter most (e.g. the injury disclaimer). */
export function Callout({ children }: { children: ReactNode }) {
  return (
    <div className="mb-10 rounded-2xl border border-heat/30 bg-heat/[0.06] p-5 leading-relaxed text-white/90">
      {children}
    </div>
  );
}
