import { CONTACT_EMAIL, TERMS_EFFECTIVE, TERMS_VERSION } from '../site/config';
import { Callout, DocSection, PageLayout } from './PageLayout';

const mail = `mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent('Rook terms question')}`;

/**
 * Terms of Use at /terms. Users accept these in the app (version TERMS_VERSION). Changing the text in a
 * meaningful way means bumping TERMS_VERSION here and LegalDocuments.termsVersion in the iOS app.
 */
export function TermsPage() {
  return (
    <PageLayout
      eyebrow="Legal"
      title="Terms of Use"
      subtitle={
        <p>
          Effective {TERMS_EFFECTIVE} · Version {TERMS_VERSION}
        </p>
      }
    >
      <Callout>
        <p className="mb-2 font-semibold text-white">Please read this first.</p>
        <p>
          Exercise involves a risk of injury. Rook is a workout journal and planning tool, not a coach, doctor or
          medical service. <strong>You are responsible for how you train.</strong> Rook is not responsible for any
          injury that happens in the gym or anywhere else. Any workout Rook generates, including with AI, must be
          reviewed by you and done only in a way that matches your own skill, fitness and health.
        </p>
      </Callout>

      <DocSection title="1. Agreeing to these terms">
        <p>
          These Terms of Use (“Terms”) are an agreement between you and Rook (“Rook”, “we”, “us”) for the Rook iPhone
          app and rookjournal.com (together, the “Service”). By creating an account, tapping “I agree” in the app, or
          using the Service, you agree to these Terms and to our <a href="/policy">Privacy Policy</a>. If you don't
          agree, don't use the Service.
        </p>
        <p>
          You must be at least 13 years old to use Rook. If you are under 18, a parent or legal guardian must review
          and agree to these Terms on your behalf.
        </p>
      </DocSection>

      <DocSection title="2. Not medical advice">
        <p>
          Everything in Rook, including workouts, exercise suggestions, weights, goals and statistics, is general
          information for tracking and planning only. It is not medical, health or professional fitness advice, and it
          is not a substitute for advice from a qualified professional.
        </p>
        <p>
          Talk to a doctor before starting any exercise program or changing your training, especially if you are
          pregnant, injured, recovering from illness or surgery, or have a heart condition, high blood pressure, or any
          other medical condition. Stop exercising immediately and get medical help if you feel pain, dizziness,
          shortness of breath, or any other warning sign.
        </p>
      </DocSection>

      <DocSection title="3. AI-generated workouts">
        <p>
          Rook can generate workouts with artificial intelligence. AI output can be wrong, incomplete, or unsuitable
          for you. For example, it may suggest an exercise you can't safely perform, too much weight, too many sets or
          reps, or a combination that doesn't fit your experience, injuries or equipment.
        </p>
        <ul>
          <li>Every generated workout is a suggestion, not an instruction.</li>
          <li>
            <strong>You must review each workout before doing it</strong> and change, skip or replace anything that
            doesn't match your skill level, fitness, health and equipment.
          </li>
          <li>Only perform exercises you know how to do with proper form, and use a spotter where appropriate.</li>
        </ul>
        <p>
          Using the AI builder sends some of your data to our AI provider, as described in the{' '}
          <a href="/policy#ai">Privacy Policy</a>. It needs your separate permission in the app, which you can withdraw
          at any time.
        </p>
      </DocSection>

      <DocSection title="4. Assumption of risk and release">
        <p>
          You understand that strength training, cardio, sauna use and other physical activity carry inherent risks,
          including muscle strains, sprains, broken bones, heat-related illness, heart attack, serious injury and death.
          You also understand that gyms involve risks from equipment, other people, and the environment.
        </p>
        <p>
          <strong>You voluntarily assume all of these risks.</strong> To the fullest extent permitted by law, you
          release Rook and its owners, operators and contributors from any claim, demand or liability for injury,
          illness, death, or damage to property arising from your exercise or gym activity, your use of any workout,
          weight or suggestion from the Service (including AI-generated workouts), or your reliance on information in
          the Service.
        </p>
        <p>
          You are responsible for checking that equipment is safe, following your gym's rules, warming up, using
          proper form, and training within your limits.
        </p>
      </DocSection>

      <DocSection title="5. Your account">
        <ul>
          <li>Give accurate information and keep your password secure. You're responsible for activity on your account.</li>
          <li>Tell us right away if you think someone else has accessed your account.</li>
          <li>You can delete your account at any time in the app under Settings → Delete account.</li>
        </ul>
      </DocSection>

      <DocSection title="6. Acceptable use">
        <p>Don't misuse the Service. For example, don't:</p>
        <ul>
          <li>break the law or violate anyone else's rights while using it;</li>
          <li>try to access other people's accounts or data, or our systems, without permission;</li>
          <li>interfere with, overload, scrape, reverse engineer or attack the Service;</li>
          <li>use a username, photo or bio that is offensive, misleading or infringes someone else's rights.</li>
        </ul>
        <p>We may suspend or close accounts that break these Terms.</p>
      </DocSection>

      <DocSection title="7. Your content">
        <p>
          You own the workouts, notes and other content you add to Rook. You give us permission to store, process and
          display that content only as needed to provide the Service to you, as described in the Privacy Policy.
        </p>
      </DocSection>

      <DocSection title="8. The Service">
        <p>
          Rook and its design, code and branding belong to us. We give you a personal, non-transferable licence to use
          the app for your own, non-commercial purposes under these Terms. We may change, add or remove features, and
          we may stop offering the Service. Rook is currently free.
        </p>
      </DocSection>

      <DocSection title="9. Disclaimer of warranties">
        <p>
          The Service is provided <strong>“as is” and “as available”</strong>, without warranties of any kind, whether
          express or implied, including warranties of fitness for a particular purpose, accuracy, and
          non-infringement. We don't promise that the Service will be uninterrupted or error-free, that any data,
          statistic or calculation (such as personal records or weights) is accurate, or that any workout is safe or
          right for you.
        </p>
      </DocSection>

      <DocSection title="10. Limitation of liability">
        <p>
          To the fullest extent permitted by law, Rook and its owners, operators and contributors will not be liable
          for any indirect, incidental, special, consequential or punitive damages, or for any personal injury,
          illness, death, or loss of data, arising out of or related to the Service or these Terms, even if we were
          told such damages were possible. Our total liability for any claim related to the Service is limited to the
          greater of the amount you paid us for the Service in the past 12 months or US $50.
        </p>
        <p>
          Some places don't allow certain warranties or liabilities to be excluded or limited, so some of the above
          may not apply to you. In that case our liability is limited to the smallest amount the law allows.
        </p>
      </DocSection>

      <DocSection title="11. Indemnity">
        <p>
          You agree to defend and indemnify Rook and its owners, operators and contributors against any claim, loss or
          expense (including reasonable legal fees) arising from your use of the Service, your exercise or gym
          activity, or your breach of these Terms.
        </p>
      </DocSection>

      <DocSection title="12. Apple">
        <p>
          These Terms are between you and Rook, not Apple. Apple isn't responsible for the app, its content,
          maintenance or support, or for any claims relating to it (including product liability, legal compliance or
          intellectual property claims). If the app fails to meet any applicable warranty, you may notify Apple, which
          may refund the purchase price (if any); Apple has no other warranty obligation. Apple and its subsidiaries
          are third-party beneficiaries of these Terms and may enforce them against you. You must also follow the
          App Store's terms of service, and you confirm you are not located in a country subject to a US government
          embargo or on a US government list of prohibited parties.
        </p>
      </DocSection>

      <DocSection title="13. Changes and ending">
        <p>
          We may update these Terms. If we make a meaningful change, we'll update the version and effective date above
          and ask you to accept the new Terms in the app before you continue. You can stop using Rook and delete your
          account at any time. Sections 4, 9, 10 and 11 continue to apply after you stop using the Service.
        </p>
        <p>
          If any part of these Terms can't be enforced, the rest still applies. These Terms, together with the Privacy
          Policy, are the whole agreement between you and us about the Service.
        </p>
      </DocSection>

      <DocSection title="14. Contact">
        <p>
          Questions about these Terms? Email <a href={mail}>{CONTACT_EMAIL}</a>.
        </p>
      </DocSection>
    </PageLayout>
  );
}
