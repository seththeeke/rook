import { Header } from './sections/Header';
import { Hero } from './sections/Hero';
import { HowItWorks } from './sections/HowItWorks';
import { Analytics } from './sections/Analytics';
import { LiveActivity } from './sections/LiveActivity';
import { Faq, FinalCta, Footer } from './sections/Closing';

/**
 * The Rook marketing site. Marketing only: there is no sign-in or app here. Rook itself is the
 * native iPhone app in ios-app/; every call to action points to its App Store listing.
 */
export default function App() {
  return (
    <div id="top">
      <div className="rk-page-bg" aria-hidden />
      <Header />
      <main>
        <Hero />
        <HowItWorks />
        <Analytics />
        <LiveActivity />
        <Faq />
        <FinalCta />
      </main>
      <Footer />
    </div>
  );
}
