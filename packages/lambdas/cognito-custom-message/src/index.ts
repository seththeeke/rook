import type { CustomMessageTriggerEvent, CustomMessageTriggerHandler } from 'aws-lambda';

/**
 * Cognito CustomMessage trigger: Rook-branded emails for sign-up codes, resent codes, password resets,
 * and admin-created accounts. Cognito sends them through SES as no-reply@rookjournal.com (see the user
 * pool's email settings in packages/cdk/lib/auth.ts).
 *
 * Each message must include `event.request.codeParameter` (Cognito swaps it for the real code), and for
 * admin-created users also `usernameParameter`. Cognito caps the message at 20,000 characters, so the
 * HTML is plain tables with inline styles, which is also what email clients render most reliably.
 * Subjects stay code-free: Cognito only substitutes the code placeholder in the message body.
 */

const SITE = 'https://rookjournal.com';
const PURPLE = '#7C5CFA';

type Email = {
  subject: string;
  preheader: string;
  heading: string;
  intro: string;
  codeLabel: string;
  expiry: string;
  footnote: string;
  /** Extra lines shown above the code (e.g. the username for admin-created accounts). */
  extra?: string;
};

function emailFor(event: CustomMessageTriggerEvent): Email | null {
  const { codeParameter, usernameParameter } = event.request;
  switch (event.triggerSource) {
    case 'CustomMessage_SignUp':
    case 'CustomMessage_ResendCode':
      return {
        subject: 'Your Rook verification code',
        preheader: 'Enter this code in the Rook app to finish creating your account.',
        heading: 'Confirm your email',
        intro: 'Welcome to Rook! Enter this code in the app to finish creating your account.',
        codeLabel: 'Your verification code',
        expiry: 'This code expires in 24 hours. If it does, tap “Send a new code” in the app.',
        footnote: 'Didn’t sign up for Rook? You can ignore this email; no account will be created.',
      };
    case 'CustomMessage_ForgotPassword':
      return {
        subject: 'Reset your Rook password',
        preheader: 'Use this code in the Rook app to choose a new password.',
        heading: 'Reset your password',
        intro: 'We got a request to reset the password for your Rook account. Enter this code in the app to choose a new one.',
        codeLabel: 'Your reset code',
        expiry: 'This code expires in 1 hour.',
        footnote: 'Didn’t ask to reset your password? You can ignore this email. Your password hasn’t changed.',
      };
    case 'CustomMessage_UpdateUserAttribute':
    case 'CustomMessage_VerifyUserAttribute':
      return {
        subject: 'Confirm your email for Rook',
        preheader: 'Enter this code in the Rook app to confirm your email address.',
        heading: 'Confirm your email',
        intro: 'Enter this code in the Rook app to confirm this email address for your account.',
        codeLabel: 'Your confirmation code',
        expiry: 'This code expires in 24 hours.',
        footnote: 'Didn’t make this change? Contact support so we can help secure your account.',
      };
    case 'CustomMessage_AdminCreateUser':
      return {
        subject: 'Your Rook account is ready',
        preheader: 'Sign in to Rook with this temporary password.',
        heading: 'Your account is ready',
        intro: 'An account has been created for you on Rook. Sign in with the details below; you’ll choose your own password after.',
        extra: `Username: <strong style="color:#111118">${usernameParameter ?? ''}</strong>`,
        codeLabel: 'Temporary password',
        expiry: 'This temporary password expires in 7 days.',
        footnote: 'Weren’t expecting this? You can ignore this email.',
      };
    default:
      // Anything else (e.g. MFA codes, which Rook doesn't use) keeps Cognito's default message.
      return null;
  }
}

export function renderHtml(email: Email, code: string): string {
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light only"><title>${email.subject}</title></head>
<body style="margin:0;padding:0;background:#f3f2f8;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif;color:#111118">
<span style="display:none;max-height:0;overflow:hidden;opacity:0">${email.preheader}</span>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f3f2f8;padding:32px 12px">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#ffffff;border-radius:16px;overflow:hidden">
<tr><td align="center" style="background:#0c0c12;padding:28px 24px"><img src="${SITE}/rook-wordmark.png" width="132" height="36" alt="ROOK" style="display:block;border:0;color:#ffffff;font-size:20px;letter-spacing:8px"></td></tr>
<tr><td style="padding:32px 32px 8px">
<h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;color:#111118">${email.heading}</h1>
<p style="margin:0 0 16px;font-size:15px;line-height:1.55;color:#4a4a57">${email.intro}</p>
${email.extra ? `<p style="margin:0 0 16px;font-size:15px;line-height:1.55;color:#4a4a57">${email.extra}</p>` : ''}
<p style="margin:8px 0 6px;font-size:12px;font-weight:600;letter-spacing:1px;text-transform:uppercase;color:#8a8a96">${email.codeLabel}</p>
<p style="margin:0 0 20px;padding:16px;border-radius:12px;background:#f3f0ff;text-align:center;font-family:'SF Mono',Menlo,Consolas,monospace;font-size:30px;font-weight:700;letter-spacing:6px;color:${PURPLE}">${code}</p>
<p style="margin:0 0 24px;font-size:13px;line-height:1.5;color:#6b6b78">${email.expiry}</p>
<p style="margin:0;padding-top:20px;border-top:1px solid #ececf2;font-size:13px;line-height:1.5;color:#6b6b78">${email.footnote}</p>
</td></tr>
<tr><td style="padding:20px 32px 28px;font-size:12px;line-height:1.6;color:#8a8a96">
Need help? Visit <a href="${SITE}/support" style="color:${PURPLE};text-decoration:none">rookjournal.com/support</a>.<br>
<a href="${SITE}/policy" style="color:#8a8a96">Privacy Policy</a> · <a href="${SITE}/terms" style="color:#8a8a96">Terms of Use</a><br>
This is an automated message from Rook. Replies to this address aren’t monitored.
</td></tr>
</table>
</td></tr>
</table>
</body></html>`;
}

export const handler: CustomMessageTriggerHandler = async (event) => {
  const email = emailFor(event);
  if (email) {
    event.response.emailSubject = email.subject;
    event.response.emailMessage = renderHtml(email, event.request.codeParameter);
  }
  console.log('[custom-message]', { trigger: event.triggerSource, branded: Boolean(email) });
  return event;
};
