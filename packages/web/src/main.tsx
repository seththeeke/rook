import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { MotionConfig } from 'framer-motion';
import App from './App';
import { PrivacyPage } from './pages/PrivacyPage';
import { SupportPage } from './pages/SupportPage';
import { TermsPage } from './pages/TermsPage';
import './index.css';

/**
 * Path-based pages. CloudFront serves index.html for unknown paths (see packages/cdk/lib/website.ts), so
 * /policy, /terms and /support load this bundle and render their page; anything else is the home page.
 */
function pageFor(pathname: string) {
  switch (pathname.replace(/\/+$/, '').toLowerCase()) {
    case '/policy':
    case '/privacy':
      return <PrivacyPage />;
    case '/terms':
      return <TermsPage />;
    case '/support':
      return <SupportPage />;
    default:
      return <App />;
  }
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    {/* Framer animations follow the visitor's reduced-motion setting. */}
    <MotionConfig reducedMotion="user">
      {pageFor(window.location.pathname)}
    </MotionConfig>
  </StrictMode>
);
