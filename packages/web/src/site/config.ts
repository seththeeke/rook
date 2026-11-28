/** Where every "get early access" call to action sends people (opens their mail app). */
export const CONTACT_EMAIL = 'seththeeke@gmail.com';
export const CONTACT_HREF = `mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent('Rook early access')}`;

/** "Request Support" on /support. */
export const SUPPORT_HREF = `mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent('Rook support request')}&body=${encodeURIComponent(
  'What happened:\n\n\nWhat you expected:\n\n\niPhone model and iOS version:\nRook version (Settings → About):\n'
)}`;

/**
 * Legal document versions. TERMS_VERSION must match `LegalDocuments.termsVersion` in the iOS app:
 * changing it makes every user accept the Terms again on their next launch.
 */
export const TERMS_VERSION = '2026-11-28';
export const TERMS_EFFECTIVE = 'November 28, 2026';
export const PRIVACY_EFFECTIVE = 'November 28, 2026';
