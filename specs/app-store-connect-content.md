# App Store Connect content (Rook: Fitness Journal)

Drafted 2026-11-29 for app record `6840678923`. Copy these into App Store Connect, and edit anything that's wrong; you're the one attesting to these answers. The checklist is [app-store-readiness.md](app-store-readiness.md). `<…>` marks something only you can fill in.

---

## 1. App Privacy (App Store Connect → App Privacy)

**Do you or your third-party partners collect data from this app?** Yes.

Every type below is **linked to the user's identity**, **not used for tracking**, and its only purpose is **App Functionality**. They match `ios-app/Rook/Resources/PrivacyInfo.xcprivacy`.

| Category → data type | What it is in Rook |
|---|---|
| Contact Info → **Email Address** | The sign-in email (account creation, verification and password-reset codes). |
| Identifiers → **User ID** | The account ID that every record is keyed by. |
| Health & Fitness → **Fitness** | Workouts: exercises, sets, reps, weights, durations, sauna sessions, and the PRs, streaks and goals derived from them. |
| User Content → **Other User Content** | What users type into the AI builder (saved with the workout) and the names of their gyms. |
| Diagnostics → **Other Diagnostic Data** | Server logs with the user ID, request and error details, kept to run and debug the service. The AWS SDK's own manifest also declares this type. |

**Not collected** (answer "no" or leave unchecked):
- **Name:** display names default to the email prefix, and the app never asks for a real name.
- **Health:** Rook isn't a medical app and doesn't use HealthKit.
- **Location, Contacts, Photos or Videos:** profile photos are descoped.
- **Audio, Browsing History, Search History, Purchases, Financial Info, Sensitive Info.**
- **Usage Data / Product Interaction and Advertising Data:** there's no analytics SDK and no ads.
- **Crash Data and Performance Data:** Apple's own TestFlight and opt-in crash reports don't count as your collection.
- **Device ID:** none, and no IDFA.

**Not "collected" because the data stays on the device:**
- **Step count:** read from Core Motion and only displayed; never sent to the server.
- **Face ID:** handled entirely by iOS.

**Tracking:** No. No App Tracking Transparency prompt is needed.

**Privacy Policy URL:** `https://rookjournal.com/policy`

---

## 2. Age rating (App Information → Age Rating)

Answer **None / No** to every content question: violence, sexual content or nudity, profanity, horror or fear, alcohol/tobacco/drugs, gambling and simulated gambling, contests, mature themes. Answer **No** to these too:
- **Unrestricted web access:** the legal and support links open in Safari.
- **User-generated content shared with other users, messaging or chat, advertising, in-app purchases, loot boxes.**
- **Location sharing and dating:** these are the newer questions from the App Store Connect banner.

**Medical / treatment information:** No. Rook gives general workout tracking and suggestions, with "not medical advice" in the Terms and on the AI screens. If the questionnaire has a separate **health or wellness topics** question, answer **Yes (infrequent/mild)**, since that's an honest description of a fitness app.

**Expected result: 4+ (or 9+ if the wellness answer raises it).** Rook's Terms set a 13+ minimum for accounts, so you can choose a higher rating manually (13+) to match. That's recommended, because the Terms and the rating then agree.

---

## 3. Export compliance

`ITSAppUsesNonExemptEncryption = NO` is already in Info.plist, so builds shouldn't ask. If App Store Connect asks anyway: the app **uses encryption only through Apple's operating system** (HTTPS / TLS), which is **exempt**. No documentation is needed.

---

## 4. App Review Information (version 1.0 → App Review Information)

**Sign-in required:** Yes.
- **User name:** `<reviewer demo account email>`
- **Password:** `<password>`

Before submitting, sign in to that account once on a device and accept the Terms, so the reviewer lands on a populated dashboard. Give it a few weeks of realistic workouts, at least one gym, and AI consent left *off*, so the reviewer sees the consent screen.

**Contact information:** `<first name>`, `<last name>`, `<phone>`, `seththeeke@gmail.com`

**Notes** (paste into the Notes field; it fits within the 4,000-character limit):

```
Rook is a strength-training journal: build a workout (manually or with AI), run it with a Live Activity on the Lock Screen, and track progress (personal records, per-exercise trends, streaks).

SIGN-IN
Use the demo account above. It already has several weeks of workout history so the dashboard, Personal Records and exercise trends are populated. On first sign-in of a new Terms version the app shows a Terms of Use screen; tick the box and tap "Agree and Continue".

KEY FLOWS
1. Dashboard: streak, 30-day stats, steps, Personal Records (30 Days / 90 Days / All Time filter), This Week, Recent Exercises. Tap any exercise for its trend chart.
2. Start a workout: tap the + button, then "Generate with AI", "Build it yourself", "Repeat a past workout" or "Sauna".
3. Workout screen: log weight per exercise (quick +5/+10/+25 buttons), Next/Previous, Complete.
4. Live Activity: after starting a workout, lock the device. The current exercise, timer, and Pause / Next buttons appear on the Lock Screen (and in the Dynamic Island on supported iPhones). Live Activities must be allowed for Rook in Settings.
5. Home-screen widgets: Overview, Steps and This Week widgets are available in the widget gallery.
6. Profile (avatar, top right of the dashboard): Gyms — add, edit, delete gyms and pick the default; the equipment selected shapes exercise suggestions.

AI WORKOUT BUILDER (Guideline 5.1.2(i))
The first time the AI builder is opened, Rook asks for permission to share data with its AI provider (Amazon Bedrock, accessed through Rook's own servers). The consent screen lists exactly what is sent: the typed request, the selected gym's equipment, the user's goals and a summary of recent workouts — never name, email or password. Choosing "Build it yourself instead" keeps everything working without AI. Permission can be withdrawn any time in Settings > AI Workout Builder; when off, nothing is sent and the AI builder shows as unavailable. Generated workouts carry a reminder to review them before training.

HEALTH
Rook is not a medical app and gives no medical advice; the Terms of Use (shown in-app before first use) include an assumption-of-risk notice and a "consult a professional" statement. Step count is read on-device via Motion & Fitness and is never uploaded. No HealthKit.

ACCOUNT DELETION (5.1.1(v))
Profile > gear icon > Settings > Delete Account. Confirming deletes the account and all associated data from our servers.

OTHER
No in-app purchases, subscriptions, ads, or tracking. Privacy Policy: https://rookjournal.com/policy  Terms: https://rookjournal.com/terms  Support: https://rookjournal.com/support
```

---

## 5. TestFlight → Test Information (needed for external testers)

**Beta App Description:**

```
Rook is the simplest way to build and track your daily lifts. Build a workout yourself or with AI, run it from your Lock Screen with a Live Activity, and watch every lift progress with personal records and per-exercise trend charts.
```

**What to Test** (per build):

```
Sign up, accept the Terms, and set up your gym. Build a workout with AI and by hand, start it, lock your phone and use Pause / Next from the Lock Screen, then complete it. Check the dashboard: Personal Records filters, Recent Exercises and an exercise's trend chart. Try the home-screen widgets. Please report anything confusing, slow or broken.
```

- **Feedback email:** `seththeeke@gmail.com`
- **Marketing URL:** `https://rookjournal.com`
- **Privacy Policy URL:** `https://rookjournal.com/policy`
- **Beta App Review sign-in:** the same demo account and notes as section 4.

---

## 6. Version 1.0 product page (needed for App Store submission)

| Field | Draft |
|---|---|
| **Subtitle** (≤30) | `Build, run & track your lifts` |
| **Promotional text** (≤170) | `Build a workout in seconds with AI, run it from your Lock Screen, and see every lift trend up. Rook keeps score so you can just lift.` |
| **Keywords** (≤100, comma-separated, no spaces) | `workout,gym,lifting,strength,weightlifting,tracker,log,journal,PR,progressive overload,AI,planner` |
| **Support URL** | `https://rookjournal.com/support` |
| **Marketing URL** | `https://rookjournal.com` |
| **Copyright** | `2026 <your name>` |
| **Category** | Health & Fitness (primary) |

**Description** (≤4,000):

```
Rook is the simplest way to build and track your daily lifts.

BUILD IT IN SECONDS
Tell Rook what you want — "push day, 45 minutes, focus on chest" — and it builds a balanced workout from the equipment at your gym, your goals and your recent training, with the weights you used last time already filled in. Prefer to plan it yourself? Pick exercises from the catalog or repeat a past workout in one tap.

RUN IT FROM YOUR LOCK SCREEN
Start your workout and lock your phone. Your current exercise, timer and weight stay on the Lock Screen with a Live Activity, so you can pause or move to the next lift without unlocking.

LOG IN A TAP
Last session's weight is ready to go. Nudge it with −5, +5, +10, +25 or +50 and hit Next. Rook saves as you go, even if you lose signal at the gym.

WATCH YOURSELF GET STRONGER
• Personal Records for the last 30 days, 90 days or all time, with sparklines
• Trend charts for every exercise: your best, where you started, and every session
• Recent Exercises with your latest weight for each lift
• Streaks and a This Week view to keep you consistent
• Home-screen widgets for your week, workouts and steps

MADE FOR YOUR GYM
Set up your gyms and their equipment, and Rook only suggests exercises you can actually do.

PRIVATE BY DESIGN
No ads, no tracking, and your data is never sold. AI features only run with your permission, and you can delete your account any time.

Rook is for general fitness tracking and isn't medical advice. Talk to a doctor before starting a new program.

Terms: https://rookjournal.com/terms
Privacy: https://rookjournal.com/policy
```

**Screenshots:** App Store Connect requires the **iPhone with Dynamic Island (medium display)** set (1206 × 2622): `SIMULATOR="iPhone 16 Pro" ios-app/scripts/capture-screenshots.sh <dir>`. The default (iPhone 16 Pro Max) gives the optional 6.9" set at 1320 × 2868. Suggested order: dashboard, AI builder (prompt or review), workout screen, Lock Screen Live Activity, exercise trend, home-screen widget.

**Territories:** all except **China mainland** (see the AIGC note in the readiness doc), plus the EU depending on your trader-status decision.
