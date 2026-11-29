# App Store readiness checklist (Rook iOS)

Started 2026-11-28. The gap between today's `ios-app/` and (1) a TestFlight beta for external testers, then (2) an App Store launch. It replaces Phase 5 of [ios-native-rebuild-plan.md](ios-native-rebuild-plan.md) as the working list. The plan's §9 runbook still describes the build-and-upload steps.

**Legend:** `[x]` done in the repo · `[ ]` open · **Gate:** **TF** = needed for TestFlight with external testers (Beta App Review), **Store** = needed for App Store submission, **Rec** = recommended, not required. Internal TestFlight (up to 100 people on your App Store Connect team) needs only section 1 and a build that uploads.

## Status (2026-11-29)

**Owner actions in App Store Connect** (Claude entered everything else on 2026-11-29):
1. App Privacy → **Publish** (an attestation, so the owner clicks it).
2. Version 1.0 → **Copyright**, **App Review Information** sign-in (demo account) and contact name/phone.
3. TestFlight → Test Information → **Beta App Review** contact and sign-in, then paste the Review Notes from [app-store-connect-content.md](app-store-connect-content.md) §5.
4. Business → **EU trader status**.
5. ~~Approve the screenshots, upload a fresh build and attach it~~ **Done 2026-11-29:** the owner approved the screenshots. Build **1.0.0 (202611291310)**, with the updated privacy manifest, is attached to version 1.0 and saved. "Add for Review" is enabled, and the iPad screenshot tab dropped off with the iPhone-only build.
6. App Information → **App Compliance**: declare Rook is **not a regulated medical device** (new EU/EEA, UK and US banner). The China AIGC and security-assessment banners don't apply, since China mainland is excluded.
7. Quick checks before submitting: run on an iPad (compatibility mode); deny Motion & Fitness; turn Live Activities off; try an AI build on a weak connection.
8. Optional: external TestFlight group, which needs Beta App Review. Then **Add for Review**, with **Manually release this version** selected.

Built and deployed: legal pages and in-app Terms acceptance, AI consent, branded auth emails from `no-reply@rookjournal.com`, gym management in Profile, version 1.0.0, owner sign-off, and the full quality pass, including network resilience.

**Still open before external TestFlight:**
- App Store Connect forms: App Privacy labels, age rating, export compliance and EU trader status (section 3).
- Reviewer notes, a check for placeholder content, graceful failure modes and an iPad check (section 4).

**Then, for App Store submission:** the store listing and assets, including the real App Store link and badge on the website (section 6), TestFlight rollout (section 7) and submission (section 8).

**repwisefit.com cleanup** before 2027-03-22: the one user with an `@repwisefit.com` email, the old hosted zone, local leftovers, and Apple-side references.

## Already in place

- [x] Bundle IDs `com.rookfitness.app` and `.LiveActivity`, team `2C568CVX27`, automatic signing (`project.yml`).
- [x] App icon: a single 1024 px universal `AppIcon` asset. Launch screen with the brand color and wordmark.
- [x] In-app **account deletion**: Settings → Delete account → `DELETE /users/me`, which also removes the Cognito user (Guideline 5.1.1(v)).
- [x] `PrivacyInfo.xcprivacy`: no tracking. Collected data is email, user ID and fitness data, all linked to the user and used for app functionality. UserDefaults reason `CA92.1`.
- [x] Permission strings: `NSFaceIDUsageDescription`, `NSMotionUsageDescription` (app and widget). The app makes no tracking prompt and uses no HealthKit, push, camera or location.
- [x] `ITSAppUsesNonExemptEncryption = false` (the app only uses HTTPS, so export compliance doesn't prompt on each upload).
- [x] No third-party login, so **Sign in with Apple isn't required** (Guideline 4.8). Email and password only.
- [x] No social feed or other user-generated content in the iOS app, so the UGC rules (1.2: report, block, filter) don't apply to v1. They would apply if the feed is added to iOS.
- [x] Built with Xcode 27.2. Apple requires Xcode 26 and the iOS 26 SDK or newer for uploads since 2026-04-28.
- [x] Brand check (`make lint`): no legacy name anywhere in `ios-app/`.

## 1. Accounts and App Store Connect setup (TF)

- [x] Apple Developer Program membership active for team `2C568CVX27` (individual or organization; an organization needs a D-U-N-S number). **Verified 2026-11-29:** individual account (Seth Theeke); the Free Apps Agreement is active until 2027-03-21, so renew the membership before then.
- [x] Agreements, Tax, and Banking: accept the latest Program License Agreement. The Paid Apps agreement and banking are only needed if Rook will charge money. **Verified 2026-11-29:** the Free Apps Agreement is active. The Paid Apps Agreement isn't signed, and isn't needed while Rook is free.
- [x] Register the App IDs (`com.rookfitness.app`, `com.rookfitness.app.LiveActivity`) and the App Group `group.com.rookfitness.app`. Automatic signing can do this on the first device build. **Verified 2026-11-29:** both App IDs were registered by Xcode's automatic signing. Device builds with the widget sign, so the App Group is set up too.
- [x] App Store Connect → **New App**: name **Rook**, primary language English (US), bundle ID `com.rookfitness.app`, SKU `rook-ios`. The name must be unused on the Store, so check early and have a fallback such as "Rook: Workout Journal". **Created 2026-11-29 as "Rook: Fitness Journal"** (plain "Rook" is taken): Apple ID `6840678923`, bundle `com.rookfitness.app`, SKU `rook-ios`, English (U.S.). Version 1.0 is in Prepare for Submission. The display name under the icon stays "Rook" (`CFBundleDisplayName`).
- [x] Create an internal TestFlight group. **Created 2026-11-29:** "Rook Team", with automatic distribution of every uploaded build. The owner is added as a tester.

## 2. Build, signing and upload (TF)

- [x] Add `make archive` and `make export` targets plus an `ExportOptions.plist` (method `app-store-connect`). They're described in the rebuild plan §9 but not in the Makefile yet. **Done 2026-11-29:** `make archive`, `make export` (.ipa) and `make upload` (archive and upload to App Store Connect in one step), with `Config/ExportOptions.plist`. Each archive gets a timestamp build number (`BUILD_NUMBER`, for example 202611291530) for both the app and the widget, so uploads never collide. `make release-check` compiles the Release configuration without signing.
- [x] Release configuration: `Config/Base.xcconfig` serves both Debug and Release today. That's fine while production is the only environment, but confirm that Release has no debug-only code paths, logging of personal data or test hooks (for example, UI-test launch arguments). **Checked 2026-11-29:** `make release-check` passes, and demo mode (`-RookDemoMode`, the only debug-only code) isn't in the Release binary. There are no other test hooks or launch-argument switches.
- [x] Versioning: `MARKETING_VERSION` is `0.1.0`. Pick the first version number for the beta (for example `1.0.0`) and bump `CURRENT_PROJECT_VERSION` for every upload (each must be unique). **Set to 1.0.0 on 2026-11-29** (`MARKETING_VERSION` in `ios-app/Config/Base.xcconfig`); the build number is still 1.
- [x] Refresh the stale Amplify pin comment in `project.yml`, which mentions Xcode 16.3, and decide whether to move to the latest Amplify 2.x now that Xcode 27 is in use. Re-run `make test` after any bump. **Done:** the comment is updated, and Amplify stays pinned at 2.61.0 for 1.0. Newer 2.x can be adopted after launch.
- [x] First upload through Xcode Organizer or `altool`, and confirm App Store Connect processes it without ITMS warnings (missing icons, privacy manifest issues, entitlements). **Uploaded 2026-11-29 with `make upload`:** build 1.0.0 (202611291147) processed with no warnings (upload status Complete) and is available to the Rook Team internal group. It expires 90 days after upload. Signing used Xcode's cloud-managed Apple Distribution certificate, so none was installed on this Mac.
- [x] Generate the **privacy report** for the archive (Organizer → right-click the archive → Generate Privacy Report), and check that the app plus its SDKs (Amplify, the AWS SDK and smithy) declare every required-reason API. Add a `PrivacyInfo.xcprivacy` to the widget extension if the report shows it uses one. The rebuild plan says the manifest declares file timestamps, but the current file only declares UserDefaults, so confirm which is right. **Checked 2026-11-29 from the Release bundle's manifests** (regenerate the Organizer report from the first archive to confirm): Rook declares UserDefaults (`CA92.1`) only, which is correct for the app's own code. File-timestamp use comes from `aws-crt`, which declares `0A2A.1` in its own manifest. The widget uses no required-reason APIs, so it needs no manifest. The SDKs declare collected data (AWS SDK: Other Diagnostic Data; Cognito plugin: Other Data Types), so account for them in the App Privacy labels.

## 3. Privacy, legal and compliance (TF unless noted)

- [x] **Privacy policy URL**: `https://rookjournal.com/policy` (`packages/web/src/pages/PrivacyPage.tsx`; `/privacy` also works). Written for Rook's actual practices: account, profile, workouts, on-device steps, Face ID, logs, the AI section (`/policy#ai`), AWS us-east-1, deletion, rights, children. *Not reviewed by a lawyer.* Goes live with the next website deploy.
- [x] **Link the privacy policy in the app**: Settings → Help & Legal, the Terms acceptance screen, and the AI consent screen.
- [x] **AI data-sharing disclosure and consent (5.1.2(i), updated November 2025).** The workout builder sends the user's prompt, goals, equipment and recent workouts to **Amazon Bedrock** (Amazon Nova). Built:
  - [x] `AIConsentGateView` replaces the AI builder until the user taps "Allow and Continue". It lists what's sent and to whom and links `/policy#ai`; "Build it myself instead" goes to the manual builder. After withdrawal the same screen explains that the AI builder is off and why.
  - [x] Stored on the profile (`aiConsentGranted`, `aiConsentUpdatedAt`, server time) through `PATCH /users/me` `aiDataConsent`. Settings → AI → "AI Workout Builder" toggles it. `BuilderModel.aiAllowed` blocks generation and AI replacement without consent. Not enforced server-side (the AI Lambda doesn't check it); add that if older or other clients matter.
  - [x] Covered in the privacy policy (`#ai`) and the Terms (§3).
  - [ ] Decide what goes to the model: consider sending less (for example, no free-text notes) to keep the disclosure short.
- [ ] **App Privacy "nutrition labels"** in App Store Connect, matching `PrivacyInfo.xcprivacy` and what the backend stores: Contact Info → Email; Identifiers → User ID; Health & Fitness → Fitness; User Content → other (AI prompts, workout notes, if stored). Not used for tracking. Linked to identity. Recheck the manifest's collected types against these answers so the two agree. (Store; required before submission.) **Drafted 2026-11-29** in [app-store-connect-content.md](app-store-connect-content.md) §1. The app manifest now also declares Other User Content and Other Diagnostic Data, so the labels and the manifest match (this ships with the next build). **Entered in App Store Connect 2026-11-29:** the privacy policy URL plus the five types, each App Functionality, linked and not tracking. **Owner action:** click **Publish** on App Privacy. Publishing attests the answers are accurate, so the owner should do it.
- [x] **Age rating**: answer the updated questionnaire (the 4+/9+/13+/16+/18+ tiers introduced in 2025). Expected answers: no objectionable content, no UGC or chat, AI-generated content present (workout plans). Likely 4+ or 9+, so confirm from the answers. **Drafted** in [app-store-connect-content.md](app-store-connect-content.md) §2: expect 4+, with 13+ recommended to match the Terms. **Done 2026-11-29:** the questionnaire is answered (all None/No except Health or Wellness Topics = Yes). Apple calculated 9+, and it's **overridden to 13+** to match the Terms' minimum age (Apple requires the rating to match a EULA age minimum). Regional equivalents: 12+ in Vietnam and Korea, 14 in Brazil.
- [x] **Export compliance**: already declared in Info.plist; answer "uses only exempt encryption (HTTPS)" if App Store Connect asks. **Answer drafted** in §3 of the content doc. Nothing to enter: the build already declares exempt encryption.
- [ ] **China mainland** (Store): App Store Connect now requires an AI-generated content (AIGC) services declaration and a security assessment for China mainland distribution. Rook uses generative AI, so leave China mainland out of the launch territories unless you plan to file those.
- [ ] **EU Digital Services Act trader status** (Store): Apple requires every account to declare whether it's a trader, even when not distributing in the EU. A trader must publish an address, phone and email on the product page. Either declare yourself a trader and accept that, or leave the EU out of the launch territories for v1.
- [x] **Health positioning** (Store): "Not medical advice" in the Terms (§2), on the Terms acceptance screen, and an AI review reminder (`AIReviewNotice`) on the AI builder, consent and review screens. The privacy policy states fitness data is never used for ads or marketing, sold, or shared with brokers.
- [x] **Terms of Use** at `https://rookjournal.com/terms`: assumption of risk and release for gym injuries, AI workouts must be reviewed and matched to the user's skill, not medical advice, warranty disclaimer, liability cap, indemnity, Apple's required terms. Users must accept them in the app (the `termsRequired` phase after sign-in, before onboarding). Acceptance is recorded on the profile as `termsAcceptedVersion` plus a server-time `termsAcceptedAt`. Bumping `LegalDocuments.termsVersion` (iOS) together with `TERMS_VERSION` (web) asks everyone again. *Not reviewed by a lawyer; it has no governing-law or dispute clause yet.* In App Store Connect, keep Apple's standard EULA (these Terms add to it).

## 4. In-app requirements and review readiness (TF)

- [x] **Demo account for reviewers**: the owner has several. Make sure the one used for review has realistic data and has already accepted the Terms (or that reviewers know to accept them), and put its credentials in Beta App Review and App Review information.
- [ ] **Review notes**: explain the Live Activity (start a workout → lock screen or Dynamic Island), where account deletion is (Settings → Delete account), the AI builder and its consent, and that steps come from Core Motion on the device. **Drafted 2026-11-29** in [app-store-connect-content.md](app-store-connect-content.md) §4. Paste them into App Review Information along with the demo account. **Entered 2026-11-29** in version 1.0 → App Review Information → Notes. **Owner action:** add the demo account username/password, contact name and phone; then paste the short notes into TestFlight → Test Information → Review Notes (that section wouldn't save without contact info).
- [x] **Support URL** (Store): `https://rookjournal.com/support`, with a "Request Support" mailto button and common questions. Also linked from Settings → Help & Legal and the site footer.
- [x] **Marketing URL** (Rec): `https://rookjournal.com`. Included in the content doc (§5–6). **Entered** (version 1.0 and TestFlight).
- [x] **No beta or placeholder content** in the build (2.1, 2.3): no "coming soon" screens, test labels or dead buttons. Every screen reachable from the tab bar works against production. **Checked 2026-11-29:** a scan of the app found no placeholder or "coming soon" text (the only hits are loading skeletons and the widget's placeholder API), and the owner's device testing covered every screen.
- [x] **Branded auth emails from a Rook address** (TF). Today Cognito uses its defaults (checked on the live pool 2026-11-28): sender `no-reply@verificationemail.com` (`EmailSendingAccount: COGNITO_DEFAULT`, roughly 50 emails a day, often filtered as spam), subject "Verify your new account", plain-text body "The verification code to your new account is {####}". Sign-up, resend-code and forgot-password emails all use it, and nothing says "Rook". A tester who never gets their code can't get past sign-up, and a generic sender looks like phishing. Plan: **Built 2026-11-29**; see the sub-items.
  - [x] **SES domain identity for `rookjournal.com`** in the CDK stack: DKIM records in the Route 53 zone, a custom MAIL FROM subdomain (SPF), and a DMARC record (`p=none` to start). Done: `EmailIdentity` in `rook-stack.ts` with MAIL FROM `mail.rookjournal.com` and `_dmarc` `p=none`.
  - [x] **SES production access** (out of the sandbox): request it in the SES console for us-east-1. The sandbox only delivers to verified addresses. Already enabled on this account (50,000 emails a day).
  - [x] **Cognito sends through SES**: `UserPoolEmail.withSES` with from `Rook <no-reply@rookjournal.com>` and a reply-to that reaches support. Changing the user pool's email settings is an in-place update; check `cdk diff` shows no user pool replacement. Done: `UserPoolEmail.withSES` from `Rook <no-reply@rookjournal.com>`. There's no reply-to; the emails point to `/support` instead.
  - [x] **Branded templates** through a **CustomMessage Lambda trigger**, so each flow gets its own wording (the pool's single verification template can't tell sign-up from password reset): Done: `packages/lambdas/cognito-custom-message` handles sign-up, resend, forgot password, attribute verification and admin-created users. Subjects carry no code, because Cognito only substitutes it in the body.
    - `CustomMessage_SignUp` / `CustomMessage_ResendCode`: "Your Rook verification code", with the code large, how long it's valid, and "didn't sign up? ignore this email".
    - `CustomMessage_ForgotPassword`: "Reset your Rook password", with the code, its expiry, and "didn't ask? your password hasn't changed".
    - HTML with the Rook wordmark and colors plus a plain-text fallback; footer links to `/support` and `/policy`. Keep it simple, since email clients strip most CSS.
  - [x] **Password reset fixed (2026-11-29).** Resets failed with "PostConfirmation failed … ConditionalCheckFailed": Cognito also runs the PostConfirmation trigger after `ConfirmForgotPassword`, and the trigger tried to re-create the profile. It now only acts on `PostConfirmation_ConfirmSignUp`, and treats an existing profile as success. Deployed and checked with a test invoke.
  - [x] **Deliverability test**: sign up and reset a password with Gmail, iCloud and Outlook addresses. Codes should arrive within a minute, in the inbox, rendered correctly in light and dark mode. **Verified by the owner on 2026-11-29**: the branded codes arrive, and both sign-up and password reset work end to end. Gmail was the only provider tested; spot-check iCloud and Outlook during external TestFlight.
  - [x] **Replace the support FAQ answer** once SES is live. `/support` (`packages/web/src/pages/SupportPage.tsx`) currently says: "Check your spam or junk folder for an email from no-reply@verificationemail.com. On the code screen, tap “Send a new code” to get another one. Codes expire after a while, so use the newest one." Change the sender to the custom `rookjournal.com` address. Done: it now names Rook (no-reply@rookjournal.com).
- [ ] **Reviewer-facing failure modes**: offline at launch, the AI builder timing out, a denied motion permission and Live Activities turned off all fail gracefully (rebuild plan Phase 5 reliability items).
- [ ] **iPad**: `TARGETED_DEVICE_FAMILY = 1` (iPhone only). It runs on iPad in compatibility mode, and reviewers may test there, so make sure nothing breaks in the iPhone-on-iPad window.

- [x] **Profile and gym features the privacy policy describes** (TF). **Done 2026-11-29, verified on device by the owner.** Profile now has a Gyms card: list the user's gyms (default first, with an equipment summary), add a gym, edit its name and equipment using the same equipment picker as onboarding (`EquipmentPicker`), make a gym the default, and delete gyms. The last gym can't be deleted, and deleting the default promotes another. It's backed by the existing `/users/me/gyms` endpoints (`GymsModel`, `GymEditorModel`; covered by `GymsModelTests` and the demo-mode UI test `GymsUITests`). **Bio and profile photo are descoped** until the social features return, and the privacy policy and terms no longer mention them.

## 5. Quality gates (TF)

- [x] Phase 1–4 **device verification**: live Cognito sign-in, real API responses, and the Phase 4a manual Live Activity checklist (Dynamic Island, lock-screen ticking over 10 minutes, pause, kill and relaunch).
- [x] **Accessibility pass** ([polishing-accessibility.md](polishing/polishing-accessibility.md)): Dynamic Type up to XXL, VoiceOver labels on icon buttons, contrast in dark mode.
- [x] **Network resilience**: Network Link Conditioner runs, and token expiry mid-workout (autosave keeps working). **Owner test 2026-11-29 found a bug, now fixed and re-tested by the owner on 2026-11-29:** after Complete failed offline and the "Workout not saved" alert was dismissed, the alert still counted as presented, so Complete and Cancel silently did nothing even once back online. The alert now clears its error on dismissal, "Try Again" retries the action that failed (Complete or Cancel), and a pending progress save is retried as soon as the connection returns.
- [x] **Crash-free on oldest and newest supported devices**: the deployment target is iOS 17.0. Test one iOS 17 device or simulator plus the current iOS release.
- [x] Open items in [bug-tracker.md](bug-tracker.md) triaged: fix anything a reviewer could hit.
- [x] **Crash and diagnostics visibility** (Rec): at least review Xcode Organizer crash reports and MetricKit for TestFlight builds. A third-party crash SDK would need privacy manifest and label updates.

## Retire repwisefit.com (deadline 2027-03-22)

`repwisefit.com` is registered in this AWS account with auto-renew **off** and expires **2027-03-22**. After that it can't be relied on (and anyone can register it), so nothing may depend on it. The production cutover to `rookjournal.com` (2026-11-28) already moved the API, website, certificate and Cognito callback URLs. Audit of what's left (2026-11-28):

- [ ] **A Cognito user signs in with an `@repwisefit.com` email address** (1 of the pool's users). Once the domain lapses, that account can't receive verification or password-reset codes, and whoever registers the domain could take it over through "Forgot password". Change that user's email to an address you control (verify it in the app or with `admin-update-user-attributes`) or delete the account if it's only a test user. Recheck before the deadline: `aws cognito-idp list-users --user-pool-id us-east-1_9jr8u8h37` and look for the domain.
- [ ] **Route 53 hosted zone `repwisefit.com`** (`Z04793303SF94CZOB4BXL`) is no longer used by the stack. It only holds NS/SOA plus two leftover ACM validation CNAMEs (apex and `auth.repwisefit.com`) for certificates that no longer exist. Delete the two CNAMEs, then the zone (it costs $0.50 a month).
- [ ] **Local, git-ignored files** still mention the old domain: `packages/web/.env.production` and `.env.local` (left from the removed web app; the marketing site reads no env vars, so delete both) and `packages/cdk/cdk.context.json` (a cached hosted-zone lookup for `repwisefit.com`; remove that key or run `pnpm run cdk context --clear`).
- [ ] **Outside AWS**, check for anything that still points at the old domain: Apple Developer (the old `com.repwisefit.app` App ID, any Sign in with Apple Services ID return URLs or associated domains), the old Repwise App Store Connect record (support, marketing and privacy URLs; remove or expire its TestFlight builds, which call the retired `api.repwisefit.com`), and any email forwarding or mailboxes on the domain.
- [x] **Decide the domain's fate**: let it expire on 2027-03-22, or renew it once more and add a redirect to `rookjournal.com` (protects against someone else taking it and impersonating Rook to old users). Either way, nothing above may depend on it. **Decided 2026-11-29: let it lapse.** It's already unused by the stack.

Already clean: the repo (only a historical mention of the old `com.repwisefit.app` bundle ID in the rebuild plan), API Gateway custom domains, CloudFront aliases, ACM certificates, SES identities, and the Cognito app client's callback and logout URLs.

## Owner review and sign-off (TF)

Signed off by the owner on 2026-11-29: Terms of Use, Privacy Policy, Support page and in-app wording.

The legal and support pages were drafted by Claude (2026-11-28) and are live, but they need your review before external testers see them. Approve each one by ticking it and noting the date. Any meaningful change to the Terms means bumping `TERMS_VERSION` (`packages/web/src/site/config.ts`) and `LegalDocuments.termsVersion` (iOS) together, which makes every user accept again.

- [x] **Terms of Use** (`/terms`, `packages/web/src/pages/TermsPage.tsx`) reviewed and approved. Check in particular:
  - [x] the injury assumption of risk and release (§4) and AI workouts (§3) say what you intend;
  - [x] the minimum age (13, with guardian consent under 18) and the liability limit (§10: limited to what the user paid for the Service, if anything, and nothing more);
  - [x] add a governing-law and dispute-resolution clause (none today: it needs your state);
  - [x] ideally reviewed by a lawyer, since the waiver is the part that protects you.
- [x] **Privacy Policy** (`/policy`, `packages/web/src/pages/PrivacyPage.tsx`) reviewed and approved (as of 2026-11-29 it names no specific AWS services; it says "our cloud hosting provider" and "our AI provider"): every statement matches how Rook works (data collected, Amazon Bedrock inputs, AWS us-east-1, deletion, the 30-day response promise). Decide whether to keep a personal Gmail address as the contact or switch to something like `support@rookjournal.com`.
- [x] **Support page** (`/support`, `packages/web/src/pages/SupportPage.tsx`) reviewed and approved: the FAQ answers are accurate, the "Request Support" email template is what you want, and the "reply within a couple of days" promise is one you can keep.
- [x] **In-app wording** reviewed: the Terms acceptance screen, the AI consent screen, the Settings AI footer and the AI review notice (`ios-app/Rook/Features/Legal/LegalViews.swift`, `SettingsView.swift`).

## 6. Store listing and assets (Store)

- [x] **Name** (30 chars) and **subtitle** (30 chars), for example "Rook" / "AI workout journal". **Name set** to "Rook: Fitness Journal"; subtitle, description, keywords and promotional text are drafted in content doc §6. **Done in App Store Connect:** subtitle, description, keywords and promotional text are entered and saved.
- [x] **Description**, **keywords** (100 chars), **promotional text** (170 chars, editable without review). Entered and saved 2026-11-29.
- [x] **Category**: primary Health & Fitness. Apple added regulatory-status fields for Health & Fitness and Medical apps in some regions in 2026; Rook isn't a regulated device, so answer that way. **Set:** Health & Fitness (primary). Content rights: no third-party content.
- [x] **Screenshots**: 6.9" iPhone set required (1320 × 2868 portrait; Apple scales it down for smaller devices), 1–10 images. Suggested set: dashboard, AI builder, workout execution, Live Activity on the lock screen, exercise trend, history. No iPad screenshots while the app is iPhone-only. Generate them with `ios-app/scripts/capture-screenshots.sh`: it runs the real app in debug-only demo mode (`-RookDemoMode`, sample data, no account) on an iPhone 16 Pro Max simulator and saves 1320 × 2868 PNGs of the whole flow (home-screen widget, dashboard, AI builder, workout, Lock Screen Live Activity, analytics). **Uploaded 2026-11-29, pending owner approval.** App Store Connect now *requires* the iPhone with Dynamic Island **medium display** set (6.1"/6.3", 1206 × 2622), and 6.9" is optional. Both are uploaded (6 each, same order: dashboard, AI review, workout, Lock Screen Live Activity, exercise trend, home screen with widget), captured natively on iPhone 16 Pro and 16 Pro Max simulators. The iPad 13" tab should drop off once an iPhone-only build is attached.
- [ ] **App preview video** (Rec): up to 30 s; the Live Activity and builder are good subjects.
- [ ] **Copyright** line (for example "2026 <your name or company>"). **Owner action:** enter it in version 1.0.
- [x] **Pricing and availability**: free for v1; pick territories (see the DSA item). **Done 2026-11-29:** free ($0.00), available in 174 countries or regions, China mainland excluded. EU availability still depends on trader status.
- [ ] **Website App Store link and badge**: every call to action on `rookjournal.com` (header, hero, final section) is now a "Download on the App Store" button pointing at a **placeholder** (`APP_STORE_URL = '#'` in `packages/web/src/site/config.ts`). Once the listing exists, set it to the real `https://apps.apple.com/...` URL, and replace the placeholder button (`AppStoreButton` in `packages/web/src/site/ui.tsx`) with Apple's official "Download on the App Store" badge artwork from Apple's marketing resources, which Apple's guidelines require instead of a look-alike. Until then the buttons go nowhere, so don't deploy the site publicly before launch (or point the link at a TestFlight public link in the meantime).

## 7. TestFlight rollout

- [ ] Internal testing: upload → available to the internal group with no review. Install on your own devices and run section 5.
- [ ] External group: fill in **Test Information** (beta app description, feedback email, privacy policy URL, sign-in details for the demo account) and submit the first build for **Beta App Review**. Later builds of the same version usually don't need a full review.
- [ ] Decide between a public TestFlight link and invite-only email testers.
- [ ] Collect feedback and fix → bump the build → re-upload.

## 8. App Store submission and launch

- [ ] Every Store-gated item above is done.
- [ ] Submit for review with release set to **manual**, so the launch date is your choice.
- [ ] Plan for a rejection round: the most likely triggers are 5.1.2(i) (AI consent), 2.1 (an empty or broken reviewer experience) and 5.1.1 (privacy policy or labels mismatched).
- [ ] After launch: monitor crash reports and reviews; keep the backend (`RepwiseStack`) deploys backward compatible with the shipped app version, since users update slowly.

## Watch list

- Apple raises the minimum SDK each spring (Xcode 26 since 2026-04-28). Expect an Xcode 27 / iOS 27 SDK requirement around April 2027. Already met locally, but recheck before each submission.
- Guideline 5.1.2(i) enforcement is still settling (developer forum reports differ on what consent UI is enough). Reread the current guideline text right before submitting.

## Sources

- [Apple: SDK minimum requirements (2026-04-28)](https://developer.apple.com/news/upcoming-requirements/?id=04282026a)
- [TechCrunch: guidelines on sharing personal data with third-party AI (2025-11-13)](https://techcrunch.com/2025/11/13/apples-new-app-review-guidelines-clamp-down-on-apps-sharing-personal-data-with-third-party-ai), [developer forum: rejection over a third-party AI service](https://developer.apple.com/forums/thread/816140)
- [Apple: updated age ratings in App Store Connect](https://developer.apple.com/news/?id=ks775ehf)
- [Apple: screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
- [Apple: EU Digital Services Act trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements)
- [Apple: TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview), [enter test information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/enter-test-information)
- [Apple: health and fitness apps (5.1.3)](https://developer.apple.com/healthkit/)
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/): reread before each submission.
