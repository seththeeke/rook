import { CONTACT_EMAIL, PRIVACY_EFFECTIVE } from '../site/config';
import { DocSection, PageLayout } from './PageLayout';

const mail = `mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent('Rook privacy request')}`;

/**
 * Privacy policy at /policy. Keep it in step with what the app and backend actually do:
 * ios-app/Rook/Resources/PrivacyInfo.xcprivacy, the App Store privacy labels, and the AI prompt inputs
 * in packages/lambdas/ai/src/flows.ts.
 */
export function PrivacyPage() {
  return (
    <PageLayout
      eyebrow="Legal"
      title="Privacy Policy"
      subtitle={<p>Effective {PRIVACY_EFFECTIVE}</p>}
    >
      <DocSection title="The short version">
        <ul>
          <li>We collect what Rook needs to run: your account, your profile and the workouts you log.</li>
          <li>We don't sell your data, show ads, or track you across other apps and websites.</li>
          <li>
            The AI workout builder sends some of your workout data to our AI provider, Amazon Bedrock, but only after
            you agree. You can turn it off at any time.
          </li>
          <li>You can delete your account and all of its data from inside the app.</li>
        </ul>
      </DocSection>

      <DocSection title="Who we are">
        <p>
          Rook (“Rook”, “we”, “us”) is an iPhone app for building, running and tracking workouts, and this website,
          rookjournal.com. This policy explains what information we collect when you use Rook, how we use it, and the
          choices you have. Questions? Email <a href={mail}>{CONTACT_EMAIL}</a>.
        </p>
      </DocSection>

      <DocSection title="Information we collect">
        <p>
          <strong>Account information.</strong> Your email address, username, display name and password. Sign-in is
          handled by Amazon Cognito: your password is never stored by us in readable form.
        </p>
        <p>
          <strong>Profile and preferences.</strong> Your weight unit (lbs or kg), the gyms you set up and the equipment
          they have, and, if you add them, a bio and profile photo.
        </p>
        <p>
          <strong>Workout and fitness data.</strong> The workouts you build and log: exercises, sets, reps, weights,
          durations, sauna sessions, notes, gym, and start and finish times. If you use the AI workout builder, the
          request you type is saved with the workout it created. From this we calculate your personal records, streaks,
          totals, exercise trends and goal progress.
        </p>
        <p>
          <strong>Steps.</strong> With your permission, Rook reads today's step count from your iPhone's motion sensors
          and shows it on your dashboard and widgets. Step data stays on your iPhone; it is not sent to our servers.
        </p>
        <p>
          <strong>Face ID / Touch ID.</strong> If you turn on biometric unlock, iOS checks your face or fingerprint. We
          never receive or store biometric data; iOS only tells Rook whether the check passed.
        </p>
        <p>
          <strong>Technical information.</strong> When the app talks to our servers, we keep standard logs (for example
          your user ID, the request made, timestamps and error details) to keep the service running, fix bugs and
          prevent abuse. If you choose to share diagnostics with app developers in your iPhone's settings, Apple may
          send us crash reports. We don't use third-party analytics or advertising SDKs.
        </p>
        <p>
          <strong>Support emails.</strong> If you email us, we keep the conversation so we can help you.
        </p>
      </DocSection>

      <DocSection title="How we use your information">
        <ul>
          <li>To create and secure your account and sign you in.</li>
          <li>To save, show and sync your workouts, records, streaks, goals and trends.</li>
          <li>To generate workouts with AI when you ask for one and have allowed it (see below).</li>
          <li>To provide support, keep Rook working, fix problems and protect against misuse.</li>
          <li>To tell you about important changes, such as updates to these terms.</li>
        </ul>
        <p>
          Fitness data is used only to provide Rook to you. It is never used for advertising or marketing, never sold,
          and never shared with data brokers.
        </p>
      </DocSection>

      <DocSection id="ai" title="The AI workout builder">
        <p>
          Rook can build a workout for you with AI. The AI runs on <strong>Amazon Bedrock</strong>, a service from
          Amazon Web Services, using Amazon's foundation models. Before you use it for the first time, the app asks
          for your permission.
        </p>
        <p>When you ask for a workout or ask the AI to replace exercises, our servers send Amazon Bedrock:</p>
        <ul>
          <li>the request you typed (for example “45 minute push day”),</li>
          <li>the equipment available at the gym you picked,</li>
          <li>your active goals, and</li>
          <li>a summary of your recent workouts (exercises, sets, reps and weights), so the plan can vary your training.</li>
        </ul>
        <p>
          We don't send your email address, name or password. According to AWS, Amazon Bedrock doesn't store your
          prompts or the responses, and doesn't use them to train its models. Our own record of a generation in
          progress is deleted automatically within minutes. The request you typed is kept with the workout you save.
        </p>
        <p>
          You can withdraw permission at any time in the app under <strong>Settings → AI Workout Builder</strong>.
          When it's off, nothing is sent to Amazon Bedrock and the AI builder is unavailable; you can still build
          workouts yourself.
        </p>
      </DocSection>

      <DocSection title="Who we share information with">
        <p>We share information only with the service providers that run Rook for us, under their data protection terms:</p>
        <ul>
          <li>
            <strong>Amazon Web Services</strong>: hosting, database, sign-in (Amazon Cognito) and account emails, in
            the United States (us-east-1).
          </li>
          <li>
            <strong>Amazon Bedrock</strong>: AI workout generation, only with your permission (see above).
          </li>
          <li>
            <strong>Apple</strong>: app distribution through the App Store and TestFlight, and crash reports if you
            choose to share them.
          </li>
        </ul>
        <p>
          We may also disclose information if the law requires it, to protect the safety of our users or others, or as
          part of a merger or sale of Rook (in which case this policy would continue to apply to your information).
        </p>
        <p>
          <strong>Public profile.</strong> Your username, display name, profile photo, bio, workout streak and
          follower counts make up your Rook profile and can be seen by other Rook users. Your workouts, weights and
          other fitness data are not part of it.
        </p>
      </DocSection>

      <DocSection title="How long we keep it">
        <p>
          We keep your information for as long as your account is open. When you delete your account, we delete your
          profile, workouts, metrics, goals and gyms, and your sign-in account. Copies in server logs and support email
          may remain for a limited time before they are deleted in the normal course.
        </p>
      </DocSection>

      <DocSection title="Your choices and rights">
        <ul>
          <li>
            <strong>Delete your account</strong> in the app: Settings → Delete account. This can't be undone.
          </li>
          <li>
            <strong>Turn off the AI builder</strong> in Settings at any time.
          </li>
          <li>
            <strong>Turn off steps or Face ID</strong> in Settings or in your iPhone's Settings → Rook.
          </li>
          <li>
            <strong>Access, correct or export your data</strong>, or ask any other privacy question, by emailing{' '}
            <a href={mail}>{CONTACT_EMAIL}</a>. We'll respond within 30 days.
          </li>
        </ul>
        <p>
          Depending on where you live (for example in the EU, the UK or California), you may have additional rights,
          such as to object to or restrict certain processing, or to complain to your local data protection authority.
          We'll honor those rights; email us to use them. We rely on our agreement with you (to provide the app) and
          your consent (for the AI builder and steps) as the legal bases for processing.
        </p>
      </DocSection>

      <DocSection title="Security">
        <p>
          Data is encrypted in transit (HTTPS) and stored with Amazon Web Services, which encrypts it at rest. Access
          is limited to what's needed to run Rook. No system is perfectly secure, so please use a strong, unique
          password.
        </p>
      </DocSection>

      <DocSection title="Children">
        <p>
          Rook isn't directed to children under 13, and we don't knowingly collect information from them. If you
          believe a child has given us information, email us and we'll delete it.
        </p>
      </DocSection>

      <DocSection title="International users">
        <p>
          Rook is operated from the United States, and your information is stored and processed there. By using Rook
          you understand that your information will be transferred to the United States.
        </p>
      </DocSection>

      <DocSection title="Changes to this policy">
        <p>
          We'll post any changes on this page and update the effective date. If a change is significant, we'll tell
          you in the app before it applies.
        </p>
      </DocSection>

      <DocSection title="Contact">
        <p>
          Email <a href={mail}>{CONTACT_EMAIL}</a> with any privacy question or request.
        </p>
      </DocSection>
    </PageLayout>
  );
}
