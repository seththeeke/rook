import { useState } from 'react';
import { Mail, Plus } from 'lucide-react';
import { CONTACT_EMAIL, SUPPORT_HREF } from '../site/config';
import { PageLayout } from './PageLayout';

const FAQS: { q: string; a: React.ReactNode }[] = [
  {
    q: 'I didn’t get my verification code.',
    a: 'Check your spam or junk folder for an email from Rook (no-reply@rookjournal.com). On the code screen, tap “Send a new code” to get another one. Codes expire after a while, so use the newest one.',
  },
  {
    q: 'How do I reset my password?',
    a: 'On the sign-in screen, tap “Forgot password?”, enter your email, and follow the code we send you to choose a new password.',
  },
  {
    q: 'How do I turn the AI workout builder on or off?',
    a: (
      <>
        Open Settings in the app and use the AI Workout Builder switch. While it’s off, nothing is sent to our AI
        provider and the AI builder is unavailable, but you can still build workouts yourself or repeat a past one.
        See the <a href="/policy#ai">Privacy Policy</a> for what the AI builder uses.
      </>
    ),
  },
  {
    q: 'Can I trust the workouts the AI creates?',
    a: (
      <>
        Treat them as a starting point. AI can suggest exercises, weights or volume that aren’t right for you, so review
        every workout and adjust it to your experience and health before you start. See our{' '}
        <a href="/terms">Terms of Use</a>.
      </>
    ),
  },
  {
    q: 'My workout isn’t showing on the Lock Screen or Dynamic Island.',
    a: 'Make sure Live Activities are on in your iPhone’s Settings → Rook. The Dynamic Island needs an iPhone 14 Pro or newer; other iPhones show the workout on the Lock Screen.',
  },
  {
    q: 'My step count is missing.',
    a: 'Rook needs Motion & Fitness access to read your steps. Turn it on in your iPhone’s Settings → Rook → Motion & Fitness.',
  },
  {
    q: 'How do I switch between pounds and kilograms?',
    a: 'Open Settings in the app and choose your weight unit. New workouts use the unit you pick.',
  },
  {
    q: 'How do I delete my account?',
    a: 'In the app, go to Settings → Delete account. This permanently deletes your account, workouts and progress, and can’t be undone.',
  },
  {
    q: 'Do you sell my data?',
    a: (
      <>
        No. We don’t sell your data, show ads, or track you. Read the full <a href="/policy">Privacy Policy</a>.
      </>
    ),
  },
  {
    q: 'Is Rook on Android, iPad or the web?',
    a: 'Rook is built for iPhone. It isn’t available on Android or the web, and it isn’t designed for iPad yet.',
  },
];

/** Support page at /support: one "Request Support" email button plus common questions. */
export function SupportPage() {
  const [open, setOpen] = useState<number | null>(null);
  return (
    <PageLayout
      eyebrow="Support"
      title="How can we help?"
      subtitle={<p>Check the common questions below, or send us a note and we’ll get back to you.</p>}
    >
      <div className="mb-14 rounded-3xl border border-white/[0.08] bg-rook-surface/70 p-6 sm:p-8">
        <h2 className="font-display text-2xl font-bold">Request support</h2>
        <p className="mt-2 text-rook-muted">
          Tell us what happened and which iPhone and iOS version you’re on. We usually reply within a couple of days.
        </p>
        <a
          href={SUPPORT_HREF}
          className="mt-6 inline-flex items-center gap-2 rounded-full bg-primary px-6 py-3 font-semibold text-white transition hover:bg-primary-dark"
        >
          <Mail className="h-4 w-4" aria-hidden />
          Request Support
        </a>
        <p className="mt-3 text-sm text-rook-faint">
          Or email us at <a className="text-primary-light hover:underline" href={SUPPORT_HREF}>{CONTACT_EMAIL}</a>.
        </p>
      </div>

      <h2 className="mb-4 font-display text-2xl font-bold">Frequently asked questions</h2>
      <ul className="divide-y divide-white/[0.08] border-y border-white/[0.08]">
        {FAQS.map((item, i) => {
          const isOpen = open === i;
          return (
            <li key={item.q}>
              <button
                type="button"
                className="flex w-full items-center justify-between gap-4 py-5 text-left font-semibold text-white"
                aria-expanded={isOpen}
                aria-controls={`support-faq-${i}`}
                onClick={() => setOpen(isOpen ? null : i)}
              >
                {item.q}
                <Plus
                  className={`h-5 w-5 shrink-0 text-primary-light transition-transform ${isOpen ? 'rotate-45' : ''}`}
                  aria-hidden
                />
              </button>
              <div
                id={`support-faq-${i}`}
                hidden={!isOpen}
                className="pb-5 leading-relaxed text-rook-muted [&_a]:text-primary-light [&_a:hover]:underline"
              >
                {item.a}
              </div>
            </li>
          );
        })}
      </ul>
    </PageLayout>
  );
}
