# Along — playbook progress

Updated 21 December 2026. Working name: Along. Along is a peptide protocol tracker (supporting tool, not medical advice). The GLP-1 journal and Pip companion are retired. **Market Gate A is not passed.**

## Positioning (Dec 2026)

**Along: your first peptide protocol, without the spreadsheet.** For people running 1–3 peptides who aren't biohackers.

**Why.** A new-user test and an App Store comparison found that Along's features match 20+ existing trackers, and the top-rated one is free with no paywall. A $29.99 hard paywall with no trial for the same features is unlikely to convert. Most competitors target biohackers with lab imports, PK curves and AI. Nobody owns the first-timer, who is already Along's main user. Onboarding asked about attribution first, reached the peptide question at screen 10 of 18, applied one frequency answer to every peptide (Tirzepatide ended up on Mon/Wed/Fri), collected motivation, focus, horizon and obstacle answers it never used, implied a weight-loss outcome, and thanked people for their trust before they'd done anything. The app called itself Along, Daybook and "your journal". The paywall ("Unlock your protocol") came before any value, and the app carried a full Vault, five Progress tabs and a 3D body map.

**What changes** (branch `reposition-beginner`, one commit per phase):

- One name, Along, in every user-visible string, enforced by a copy check.
- One onboarding route built around the first week, with a schedule per peptide and a first logged dose (or the scheduled week) before any price. The account step stays, at the owner's request.
- Weekly check-ins mapped from goals, an optional baseline and a 4-week card that describes the person's own ratings with a permanent caveat.
- Freemium: one free peptide; Along Plus adds unlimited peptides, the 4-week summary, backup, CSV export and vials. There's a 7-day yearly trial when the App Store offers one. No PDF export.
- Three tabs: Today, Protocol and Progress. Vials move into Protocol, and Progress gets simpler.

Old screenshot galleries in `docs/screenshots` were removed to save space; they remain in git history.

### Phase 2: onboarding rebuilt around the first week, 21 December 2026

The route is now welcome → age → experience → peptides → a schedule per peptide → what you hope to notice → optional baseline → reminders (only when something is scheduled) → log the first dose or see the first week → account → paywall. That's up to 11 screens, down from 22. Each peptide gets its own schedule card (every day, specific days, once a week, or set later); nothing is copied between peptides and Continue stays disabled until each card is answered. The welcome phone now shows an example Today with two peptides at their own times. Setup ends on Today, without the old Vault tour on top.

Deviations: the goal → measure mapping and the Skin and Pain measures landed here rather than in Phase 3, because the baseline screen needs them. The account step stays at the owner's request. Twenty-one old steps are retired in `SetupDraft.retiredSteps`, and saved drafts on any of them resume at a current screen (tested for each).

Verified: `scripts/check.sh` passed (443 domain checks, 196 vault, 273 protocol, 31 transfer, 54 billing, 73 reminder, backups, day identity). Debug simulator build passed. 16 onboarding UI tests passed on iPhone 18 Pro: the full route to the paywall and preview, per-peptide schedules, goals choosing baseline questions, deferring a peptide, resume, retired steps, age check, search, large text and dark mode, the screen-by-screen screenshots, sign-in, restore, and purchase/restore never unlocking the app. Two needed fixes on the way: the Vault tour covered Today after setup (fixed in the app), and one test expected the first week to skip the account step (fixed in the test). The rest of the UI suite was not run for this phase.

### Phase 3: weekly check-ins and the 4-week card, 21 December 2026

Today shows a quick check-in card once a week (Monday to Sunday) until it's answered or dismissed with "Not this week"; each tap saves immediately, so three measures take three taps. If setup's baseline was skipped, the first check-in becomes the baseline and is labelled "Your first check-in". Skipping goals still asks about energy and mood. An optional "Weekly check-in" reminder sits under Reminders: one repeating notification that always fits within the 64-notification budget and goes away with the master switch.

The 4-week summary (`FourWeekSummary`, pure and deterministic) unlocks with a baseline, at least two later check-ins, and one of them at least 21 days after the baseline. Until then Progress → check-ins shows a countdown. It reports the baseline rating and the average over the last 4 weeks per measure, with counts, a per-week chart where missed weeks are gaps (never zeros), doses logged and scheduled per real peptide, a note when peptides overlap, and the caveat "Based on N of your check-ins. Many things affect how you feel, so this isn’t a measure of whether a peptide works." Pain's sentence explains that lower means less pain. No sentence says better, worse or improved. It can be shared as an image that carries the same caveat. Dev Lab has a "4-week summary" sandbox of fictional check-ins, labelled "Example data".

Not yet: the summary isn't gated to Along Plus (Phase 4). "Not this week" is remembered per device, not per account.

Verified: `scripts/check.sh` passed (473 domain checks including 30 for check-ins and the summary: averages, pain direction, missing weeks, unlock rule, overlap, caveat, record order; 80 reminder checks). Debug simulator build passed. UI test `testWeeklyCheckInSavesEachTapAndFourWeekCardKeepsItsCaveat` passed on iPhone 18 Pro, along with a rerun of the full-setup test; the share sheet itself was not opened.

### Phase 4: free plan and Along Plus, 21 December 2026

Along is free with one active peptide, one-tap logging, dose details, reminders, history and weekly check-ins. Along Plus adds more peptides, the 4-week summary, saving backups, CSV export, vials and site history. Plus comes only from the verified StoreKit entitlement (`BillingStore.isEntitled`); the root view mirrors it into `JournalStore.hasPlus`, never saved. Until billing has checked, nothing is paused.

Without Plus, the first active peptide (in the order added) stays scheduled and the others show as "Paused, Plus needed" (`AlongPlus`, worked out when read). They are paused from today on: past days keep their real schedule and logged doses, nothing in the saved file changes, and Plus resumes them. They drop out of due doses, reminders, adherence, the widget and the calendar. Adding or resuming a second active peptide opens Along Plus. Locked features show a card that opens the paywall. Clearly labelled sample journals see Plus features, since there's nothing to sell there.

The setup paywall reads "Keep everything in one place", shows the person's setup ("Your first week: 2 peptides, reminders at 8:00 and 9:00."), lists the Plus features, and offers "Continue free" with a note naming the peptides that will be paused, not deleted. Trial wording ("Start 7-day free trial", "7 days free, then $29.99/year") appears only when StoreKit reports an intro offer the person can use. The app accepts only a 7-day free trial on the yearly plan; `Along.storekit` now has one. The old "membership required" gate after setup is gone. Superwall's `onboarding_end` placement and the SwiftUI fallback are unchanged.

Deviations: restoring a backup stays free, so nobody is locked out of their own data; only saving new backups needs Plus. The existing PDF report stays in Export, behind Plus with CSV; no new PDF work. The web terms and landing copy now describe the free plan and the trial; the owner should review that legal wording.

Verified: `scripts/check.sh` passed (490 domain checks including plan gating, expiry pausing without deleting, restore resuming, reminders dropping extras, and the paywall summary; 63 billing checks including the trial rules; 42 web/API tests). Debug simulator build passed. UI tests passed on iPhone 18 Pro: Continue free keeps one peptide and pauses Tirzepatide on Today and in Protocol (still there after relaunch), adding a second peptide opens Along Plus, full setup and preview, purchase and restore never unlocking without a product, dark mode and largest text, data controls, the Dev Lab catalogue, every setup screen, the weekly check-in, and a local StoreKit purchase that shows "Start 7-day free trial" and unlocks. Not verified: a real App Store trial or purchase, Superwall's dashboard paywall, and expiry of a real subscription.

## Returning accounts, 13 December 2026

People can sign in from Welcome, the account step, Profile and the membership screen in a configured build. Returning email sign-in keeps its inputs separate from account creation at checkout. In builds without account configuration, Sign in is a disabled placeholder. Welcome and the account step offer Restore backup separately. Profile keeps Backup & restore in Your data.

The repository checks and Debug simulator build passed. Two iPhone 17 Pro UI tests confirmed that Sign in stays disabled and backup restore opens separately on Welcome, the account step and Profile. A third UI test verified preview reminders and backup controls. The Welcome screenshot was also checked. An earlier test with a disposable Auth emulator account verified password recovery and email sign-in without unlocking paid access. Live accounts still need the private GoogleService-Info.plist and a regenerated Xcode project. Apple and Google sign-in and live sync were not exercised.

## Guided onboarding review, 13 December 2026

Guided setup now has up to 22 screens. Quick setup has up to nine. The welcome screen explains the membership requirement. The larger animated phone sits above the new welcome headline. A replayable example week leaves the journal unchanged. The calendar and privacy shield use the original ring artwork. An everyday goal can become a weekly question in Progress. People with a weight target can opt in on the plan preview. People who skip the target can opt in on the reflection screen. The person can choose a first entry for Notes and keep a separate letter to open later. The letter stays out of shared reports and notifications. Full backups include it. A link from earned medals is opt-in. The old survey and attribution screens are retired, and saved drafts can still be opened.

The repository checks and Debug simulator build passed, including AlongWidgetExtension. Walked through Guided and Quick on iPhone 17 Pro with isolated sample data and inspected the plan previews, membership screen and handoff to Progress. Nine targeted Xcode UI tests passed across the walkthroughs and reruns. These tests covered the full walkthrough and relaunch, draft resume, skipping weight or its target, skipping the question and letter, plan previews, Quick setup with and without a schedule, and dark mode at the largest text size.

The final layout pass aligned onboarding headings, margins, answer spacing and primary controls. Weight goal, privacy and local storage confirmations use one illustrated template. Inspected all 22 guided screens with sample answers on iPhone 17 Pro. The repository checks and Debug simulator build passed. Five UI tests passed on the final build. They covered heading and button alignment, goal selection and reflection preferences, skipping both optional writing steps, the full paywall walkthrough including relaunch, and dark mode at the largest accessibility text size.

This was a local design preview. Live sign-in, account backup, StoreKit purchases and restoration still need a configured build and test accounts. No purchase or deployment was made.

## Peptide search requests and syringe prototype, 30 November 2026

Dev Lab → Syringe prototype opens a fictional U-100 vial for typing, unit changes and dragging. Leaving it discards the inputs. Both peptide searches can save a missing catalogue name on this device. Adding a custom peptide stays a separate action.

## Native design polish and component guide, 28 November 2026

The [native component guide](native-components.html) documents 23 components across the three-tab app. The guide includes dated iPhone captures, full-screen context, before-and-after control examples and a shortlist of interactions to test. The updated examples are HTML illustrations of the SwiftUI values.

- **Today.** The scheduled check uses the enabled secondary ink for its symbol and ring. The floating action reads “Extra dose.” Future days still open as plans.
- **Setup and membership.** Setup respects the full Dynamic Type range. At accessibility sizes, welcome content scrolls, the source grid uses one column and the plan price moves below the description. Buttons, chips and the subscription disclosure can wrap. A regression test compares the same heading at the first and last accessibility sizes.
- **Touch targets.** The previous month, Today, next month and both body-side selectors have at least 44 × 44 pt of tappable area. At accessibility sizes the month controls move below the title.

The repository checks passed, including 30 API and web tests, both project configurations, the account, domain, protocol, billing, reminder, backup and civil-date checks, and the Vite production build. The host Swift compiler required an explicit path to its bundled Observation macro to run the checks. Swift sources compiled and linked for arm64 iOS Simulator in Debug and Release using the optional-service fallback paths. The XCTest source type-checked against the simulator SDK. The component guide's status filter, before/after control and full-screen capture viewer were exercised in the browser.

A new native UI test run could not start on this host. CoreSimulator was unavailable and Xcode could not write SwiftPM’s manifest cache. Check first-dose logging, the smallest supported iPhone at maximum text size, the hit targets and VoiceOver focus order on a running build. Production account and billing setup still have the requirements documented in the walkthrough below.

## iPhone walkthrough verification, 28 November 2026

Along keeps Today, Progress and Settings. A scheduled entry can be recorded from Today, edited from its calendar day and reopened after relaunch. A schedule change has an effective date. Taking or skipping an entry early removes its pending occurrence, and undo restores it. One peptide can be muted independently of its schedule and batch-expiry reminders.

The local build explains on-device storage and continues without collecting account credentials. In a configured build, users can request a password reset and sign back in. A subscriber can retry a failed account confirmation after checkout. Account deletion requires fresh verification, drains pending writes, removes the account backup and local account files, and deletes the identity. An interrupted deletion resumes for the same account. A second device with a previously synced backup checks the server before uploading again. The native account walkthrough confirmed that a dose reached the account backup and that deletion removed both the login and the backup.

All 11 native journeys passed on an iPhone 17 Pro simulator running iOS 26.2, with zero skipped tests. [See the walkthrough and screenshots](iphone-walkthrough.md) or [open the verification run](https://github.com/IbraaheemRashid/along/actions/runs/46153005387). The repository passed 707 API, web and Swift checks, plus project generation with and without Google sign-in settings. The 40 account checks exercise isolated files, failed and interrupted operations, and two-device backup removal. The web production bundle and the iPhone Simulator Release app both built successfully. The Release app linked Firebase, Google Sign-In, Superwall and StoreKit. The iPhone walkthrough uses a disposable simulator, local StoreKit transactions and isolated Firebase services. Production setup still requires App Store Connect products, approved legal URLs and signed-device validation of provider sign-in and notification delivery.

## Tracker walkthrough and competitive research, 28 November 2026

The [six-app comparison](tracking-ux-research.md) explains the changes to setup, Today and Progress. Weekly schedules now require the person’s own weekday. Setup can carry a previous injection into the journal once, including entries without notes. Today shows the saved time and Progress opens individual calendar days. A skipped day, an unscheduled peptide and an extra dose remain distinguishable.

The reminder planner respects future start dates and keeps long-running intervals anchored to the original date. The checked-in Xcode project opens without a private Firebase plist, and auth startup checks for configuration before accessing Firebase Auth. A configured build uses the existing project generator after adding its own plist so the resource and Google URL scheme match that build.

**Verification**

- The repository check script passed 30 API and web tests, 218 domain checks, 101 protocol checks, 49 billing checks, 51 reminder checks, 60 Debug backup checks, 61 Release backup checks and 66 civil-date checks. The reminder and billing checks use test clients. The optional Vite build was skipped because the web dependencies were absent in this checkout.
- The Swift sources compiled and linked directly for the arm64 iOS Simulator in Debug and Release, using the optional-service fallback paths. The XCTest source type-checked against the simulator SDK. The project file passed `plutil -lint`.
- Xcode UI tests were attempted twice. The host denied the SwiftPM manifest-cache write, and the CoreSimulator service was unavailable. The new end-to-end case records a dose from Today, checks its time, and opens that note-free entry from the calendar. Its runtime result is pending.

**Account switching fixed, 28 November.** Each authenticated UID opens a separate local journal. The previous shared file stays available through the on-device journal choice. A new checkout may transfer the setup the person just submitted. Returning accounts open their own saved records. Firestore writes compare the server revision inside a transaction. A failed read leaves uploads paused, and competing changes prompt a choice before either copy is replaced.

The account suite uses real journal files and a controlled in-memory cloud client. It exercises two existing accounts, a new buyer, sign-out and cold launch, interrupted reads and writes, offline edits, retries, and choosing either side of a conflict. A reminder regression also covers signing out during a pending schedule update. The full suite now passes 669 checks, including 32 account checks and 52 reminder checks. Debug and Release sources compile and link for arm64 iOS Simulator with optional services disabled. A separate compiler check enabled the real Firebase Auth and Firestore 11.15.0 interfaces and Google Sign-In for the iOS app sources. The host could not connect to CoreSimulator or write SwiftPM’s manifest cache for the dependency-linked build.

**Before paid release**, run the same two-account walkthrough against a test Firebase project on an iPhone, then verify sandbox purchase and restore and real notification delivery.

## Peptide colours, 25 November 2026

Branch `feature/peptide-colours`: people pick a colour for each peptide from 10 swatches (`PeptideColor`) in the add/edit screen, and it shows on the badge in Today and the peptide list, the Next dose card, the dose-sheet chips, and as up to three dots per day (then "+") with a legend on the Progress calendar. `TrackedPeptide.color` is optional; nil follows `PeptideColor.default(for:)`, which reproduces the old category tints exactly, so existing peptides look the same. Backups accept `color` and reject unknown values. Colour is for recognition only, and the monogram stays so colour is never the only cue. The 3D site picker is unchanged.

**Verified 25 November 2026** (Xcode 27.2, iPhone 18 Pro Simulator, iOS 27.2):

- Protocol checks went from 81 to 101, covering legacy decoding, the round trip, the old tints and backup accept/reject. Billing (49), reminder (45), backup (60 + 61) and day-identity (66) checks pass.
- `bash scripts/check.sh` **fails before reaching these, on `main` as well**: CoreTests' "Going back never replays the loader" is stale since `5dd619e` added the `account` step before the paywall. With only that line removed, 193 domain checks pass.
- New UI tests `testPeptideColourPersistsAfterEditing` and `testPeptideColoursReview` pass. `openPeptideList` matches the Settings row by label prefix, because the row label now includes its detail. The legend has a "Colour key: …" VoiceOver label, and the test finds it by that label because the calendar's `progress.calendar` identifier can mask identifiers inside it.
- Full `AlongUITests`: 32 tests, 13 skipped (retired Pip), 8 failed. The 8 were:
  - `testPeptideColoursReview`: flaky legend lookup, fixed as above. It now passes.
  - `testUnpaidDataControlsRemainAvailable`: the Simulator failed to launch the app. It passes on rerun.
  - Six that come from earlier work on `main`, not this branch:
    - Health chart, Protocol tab and Dev Lab scenarios: known since 23 November. Protocol still taps the old "Your peptides" label.
    - `testWeightAndDataReset`: taps the retired Journey tab.
    - `testFullSetupStopsAtPaywallAndCanOpenExplicitDesignPreview` and `testUnconnectedPurchaseAndRestoreNeverUnlockApp`: setup changed with the account step.
- An untouched peptide's badge is pixel-identical between `main` and this branch: 0 of 79,488 pixels differ. Screenshots are in the branch (since removed).
- Building and running needed two local-only patches, which are not committed. The project lists `GoogleService-Info.plist` as a build input, and `AuthStore.start()` calls `Auth.auth()` unguarded, which crashes at launch without that plist. Both affect `main`.
- Already wrong on `main`: the Progress calendar's weekday headings start on Sunday while the grid starts on Monday.

## 3D injection-site picker, 23 November 2026

Branch `feature/3d-injection-site-picker`: choosing a peptide in the dose sheet opens a full-screen SceneKit body (gender-neutral mannequin). Drag spins it 360°; tapping an area (abdomen quadrants, delts, triceps, love handles, ventroglute, dorsoglute, outer thigh) zooms the camera in and shows that area's exact spots with recent-use heat. Logs store the exact spot in the new optional `DoseLog.spot` (e.g. `abdomen.left.lower.3`) and the nearest legacy `site`, so Progress, exports and old logs keep working; backups accept and validate `spot`. The body and spots come from `tools/body-model` and ship as two data assets. The picker records history only and never ranks or suggests a spot.

**Verified 23 November 2026** (Xcode 27.2, iOS 27.2 Simulator; iPhone 18 Pro, iPhone SE 3rd gen, iPad Pro 11-inch):

- The patch compiled without changes: no errors and no warnings from the new files. `bash scripts/check.sh` passes: 30/30 Node tests, 194 domain, 81 protocol (including the new spot tests), 49 billing, 45 reminder, 60 + 61 backup and 66 day-identity checks. The web build was skipped because `apps/web` dependencies aren't installed.
- `testTodayLogsDosesAndDoseSheetSavesDetails` passes, picking `abdomen.left.lower.1` through the picker. Full `AlongUITests`: 13 passed, 13 skipped (retired Pip tests), 4 failed. The same 4 fail identically on `main` (Health chart, Protocol tab, Journey and Dev Lab scenarios), so none comes from this branch.
- Checked in the Simulator, using temporary UI-test drivers and screenshots (since removed):
  - The body renders light grey with smooth lighting, no inverted faces and no z-fighting.
  - Drag spins it through Right side → Back → Left side.
  - Tapping a zone zooms in and fades the other zones. The spot counts are 16 abdomen, 3 ventroglute, 4 dorsoglute, 3 love handles, 2 delts, 2 triceps and 4 outer thigh.
  - Tapping the hip on the screen's right opens Ventroglute · Left. The Left/Right toggle and every area chip work.
  - Choosing a spot fills the card ("Abdomen · Lower left", "Spot 3 · Not in your recent logs") and the dose row ("Abdomen · Lower left · Spot 3"). Today shows "L abdomen, lower #3".
  - Heat counts and the last-used clock icon show. Editing a log zooms straight to its saved spot. Skip clears the site and Back changes nothing.
  - With Reduce Motion on, spots appear about 0.7 s sooner because the camera move is skipped. VoiceOver reads each spot's title and history.
- Two fixes were made after running it:
  - **Rotation and resize:** spots were re-projected before SceneKit had its new viewport, so they drifted off the zone after an iPad rotation. They are now re-projected from the `SCNView`'s own layout.
  - **Dark mode:** quadrant labels, spot badges and the selected spot used the adaptive ink, which turned white over the always-light body. They now use a fixed dark ink, so light mode is unchanged.
- Known issues, left for a re-export of `tools/body-model`:
  - zone edges are stair-stepped, because decals are whole mesh triangles;
  - love-handle spots 2 and 3 overlap, because the `flank` focus yaw is too side-on;
  - abdomen spots crowd and overlap, worst on iPhone SE and iPad landscape, because the abdomen `halfHeight` is fixed in `export_asset.py`.
- Release momentum still adds about 15° even after a pause before lifting the finger. This was seen with synthesized touches and hasn't been checked on a device.

## Latest — peptide tracker core, 20 November 2026

Local commits (not pushed) deliver the build plan in `docs/peptide-tracker-plan.md`: protocol model, setup handover, Today / Protocol / Progress / Settings in the white onboarding design language, dose sheet, dose reminders, Settings rebuild, Pip UI removal, local StoreKit + Superwall `onboarding_end` placement, attribution no-op, peptide Tinybird event allowlist, and optional Crashlytics gated on `GoogleService-Info.plist`.

Still needs accounts or approval: real App Store Connect products and Superwall key (Debug uses `Along.storekit` + `pk_local_storekit`), published legal URLs, Tinybird workspace + Worker deploy, Crashlytics plist, AppsFlyer, Sign in with Apple/Google/email, TestFlight and market validation. No push, purchase or production deploy from this work.

Older sections below remain historical.

## Historical — Pip retained, 1 November 2026

Pip remains the original 2D companion. The app keeps plum, cream and apricot, all 26 onboarding screens and a hard membership gate with **no trial**. New work includes cumulative earned keepsakes and room decorations, one-tap routines, searchable/editable history, historical weekly reflections, editable personal preferences, local backup/restore, optional local reminders and the native Superwall/StoreKit purchase foundation.

Journal writes are transactional. Restores cannot grant membership or revive stale setup ownership. Date-only records retain their civil dates after travel; untouched weight edits retain the exact stored measurement. Debug fixtures and reminder/purchase services remain isolated from real journal data.

Current validation and exact result bundles are recorded in [release implementation](release-implementation.md). The final local check script passes **30 Node tests; 140 core Swift, 49 billing, 36 mocked-reminder, 56 Debug backup, 57 Release backup and 66 date checks; plus the Vite build**. The unsigned Release app compiles for iPhone hardware. Simulator integration and focused corrections provide passing evidence for all 24 UI cases across the recorded runs. The compact iPhone SE checks cover full onboarding, the largest-text dark paywall, earned rewards, preferences Save/Cancel/relaunch and historical reflections. The iPad mini whole-app/navigation and largest-text dark checks also pass after moving its Debug toolbar below content. Full physical-device/VoiceOver review remains open.

Review the app and 26-screen gallery · Pip comparison.

This is a working local implementation, **not a public paid release**. Real App Store products/Superwall settings, signing, published legal/support information, sandbox subscriptions, physical-device accessibility/notification review and market validation remain open. No deployment, purchase, external message or submission occurred. Older sections below are historical and describe earlier prototype states.

## Phase 0: Find and validate the niche — ⚠️ partially done

- [x] Ask about audience access, repeated prompts, complaints and paid apps. User response: investigate; no existing audience confirmed.
- [x] Compare three directions with the seven exact criteria, references and watch-outs.
- [ ] Verify a 1–3★ review cohort and current category/grossing context. Access limitations are documented.
- [x] Draft ten video hooks and one-week test plan.
- [x] Draft waitlist copy; Worker + D1 implementation/verification is owned by the API/web contributor.
- [ ] Human publishes videos and waitlist and runs the one-week test.
- [x] Calculate first-year economics at the $29.99/year hypothesis, including store-fee and full annual AI sensitivities.
- [ ] Gate A: ≥25/35, no 1s, demand signals and sufficient acquisition economics. Along is 23/35 with AI-engine 1; no observed Along commercial funnel exists.

Done: [assessment](phase0-assessment.md), [validation kit](validation-kit.md), [references](references.md).

Verified: primary competitor pages and the mixed Shotsy payment discussion were read; score totals and scenario economics were recomputed in Python. No revenue, review-star, retention or acquisition result was fabricated.

Your turn: no permission is needed to continue the already-authorised local prototype. Public validation remains a later human-led activity.

Money: no paid services or spending initiated by research; all funnel values are assumptions.

## Phase 1: Brief — ⚠️ partially done

- [x] Record one-liner, core action, first win, onboarding, pricing preview, boundaries, references, distribution and economics.
- [x] User approved the progress-companion direction.
- [x] Map one reference pattern to each main screen.
- [ ] Complete reference screenshots, full onboarding/paywall teardowns and visual comparison.
- [x] Review the built experience against the brief in iPhone Simulator. Real-device review remains pending.

Done: [brief](brief.md), [parked ideas](later.md). The brief specifies intended behaviour; implementation status is below.

## Phase 2: Accounts and repo — ⚠️ partially done

- [x] Playbook cloned and read; separate contributor worktrees established.
- [x] Verify repository scaffolding, generated Xcode project, commands and ignores.
- [x] Run native build, domain and simulator checks; assemble local commits.
- [ ] Push to an authorised remote repository; no remote application release has occurred.
- [ ] Configure only needed live accounts: Cloudflare/GitHub initially; Apple Developer and Superwall when preparing a real beta/payment test. Other services only when used.

Account availability and login are not assumed. No production infrastructure is required for a local demo.

## Phase 3: Backend and database — local preview verified

- [x] Verify Worker fetch handlers and actual SQL migrations/queries using Node SQLite. Local HTTP smoke passed. Cloudflare/Wrangler runtime and a live D1 binding remain unverified.
- [ ] Create staging bindings and deploy only after the appropriate account is available.
- [ ] Verify staging health, parameterised SQL, error handling and restricted origins.
- [ ] Production resources/migrations remain out of scope for this prototype.

## Phase 4: Auth — deferred for local prototype

- [ ] Better Auth anonymous/session/linking flows and Apple credentials.
- [ ] Rate limits and Turnstile where needed; native bearer and web cookie verification.
- [ ] Verify account deletion once accounts exist. Local-data deletion is a separate day-one requirement.

## Phase 5: AI — deliberately absent from the core

- [x] Decide that day-one check-ins and recaps are deterministic.
- [ ] If later justified: AI Gateway/OpenRouter configuration, model selection, ≥20 grounded-summary eval inputs, quotas, timeouts and cost events.

No mock AI result is claimed as a model-backed feature. This is an explicit product decision, not a completed playbook AI phase.

## Phase 6: Web — local validation preview verified

- [x] Build React/Vite and verify an honest interactive preview at desktop and 390px mobile widths. The visible waitlist remains disabled; no email collection or consent claim is simulated.
- [x] Verify signup adapter gates and API consent/challenge/duplicate/retention logic in local tests with SQLite and mocked Turnstile. Staging D1 and the real Turnstile service remain unverified.
- [ ] Live signup, authentication and Stripe test checkout remain unverified; no real payment is intended now.

## Phase 7: iOS — working local prototype

- [x] All 26 SwiftUI onboarding screens, resumable choices, an actual first entry, a direct paid offer with no trial, and a separate confirmed Debug preview route.
- [x] Check-in, journey, optional weight, milestones, recap and Pip customisation. Five new transparent character renders are used throughout the native app.
- [x] Local persistence, export and deletion; explicit fictional 14-day sample mode. Persistence and deletion are UI-tested; the export share-sheet destination has not been round-trip tested.
- [x] Run domain checks, build the simulator target and inspect the running app. Latest onboarding verification is recorded below.
- [ ] Staging API/auth connection, App Store Connect setup, Superwall and sandbox entitlements.
- [ ] Android remains parked until the first platform is validated.

## Phase 8: Payments and entitlements — deferred

- [x] User chose a hard paywall with no trial. Direct paid pricing hypothesis: US$29.99/year or US$5.99/month; no free introductory period.
- [ ] Configure localised App Store products and verified entitlements.
- [ ] Superwall/Stripe sandbox setup; signed, idempotent webhooks and server-side entitlements.
- [x] Show immediate-charge/renewal disclosures, Terms and Privacy in the native offer.
- [ ] Connect and verify real purchases and Restore Purchases. The local alerts do not unlock access or claim success.
- [ ] Verify cross-platform sandbox entitlement behaviour.

The $29.99/year display is a proposal only. No charge, trial or renewal occurs in the prototype.

## Phase 9: Analytics and errors — pending

- [x] Verify a minimal non-sensitive API event schema; exclude record contents and health values. No native events are emitted and no live pipeline is connected.
- [ ] Configure Tinybird pipeline and funnel/retention/error dashboards if moving to a live beta.
- [ ] Test a complete staging event path and intentional error; distinguish sample/test sessions.

## Phase 10: Polish — pending device review

- [x] Verify first-run, empty/sample/populated states and restart persistence in Simulator. Save/read failures have explicit UI handling; filesystem fault injection remains pending.
- [x] Inspect Today in dark mode and accessibility-extra-large text; fix title scaling and verify the result. Native controls and accessibility labels are present.
- [ ] Complete all-screen VoiceOver, reduced-motion and real-device accessibility review.
- [ ] Human reviews a real-device build and signs off on the experience.

## Phase 11: Retention — prototype loop specified, outcomes unknown

- [x] Verify factual weekly recaps, personal milestone inclusion and cumulative accessory retention without streak penalties.
- [ ] Optional reminders/widget only after user value and permission; timezone/quiet-hour controls.
- [ ] Optional welcome messages only if those services are later introduced; no trial or trial reminder is planned.
- [ ] Measure return behaviour; no retention claim until a cohort matures.

## Phase 12: Launch — not started

- [ ] Privacy/security review, store listing, labels, terms, screenshots and name clearance.
- [ ] TestFlight signing and real-device beta; account configuration may be needed.
- [ ] Human-controlled submission and production deployment with rollback plan.
- [ ] Store approval and production health check. No production release is currently authorised.

## Phase 13: First 1,000 downloads — not started

- [ ] Human-run content and creator test, attributed links and transparent spend accounting.
- [ ] Sharing/referrals only if requested by users and with explicit privacy controls.
- [ ] Measure downloads, activation, paywall reach, direct purchase and acquisition cost separately.

## Phase 14: Grow to profit — not started

- [ ] Weekly measured revenue, costs, errors and D7/D30 retention report.
- [ ] Improve one demonstrated user problem and test one commercial change at a time.
- [ ] Scale only when net economics and retention support it; no infrastructure expansion for hypothetical AI volume.

## Onboarding, Pip and Dev Lab — 1 November 2026

The 26-screen setup now persists answers and the first entry before a direct paid offer. There is no trial. The intended prices are US$29.99/year and US$5.99/month. Checkout and restore show honest unavailable-service alerts; the confirmed Debug preview does not create an entitlement. Five original transparent Pip renders replace the earlier drawn character throughout the app.

Debug builds include **Dev Lab** from both onboarding and the main app. It provides the 26-screen catalogue; fresh/halfway/paywall setups; empty, 14-day, sparse and 30-day journals; direct feature shortcuts; appearance, text-size and reduced-motion controls; JSON inspection; a save-error alert preview; reset/reload controls; and a saved sandbox that can be resumed after restart. Each new scenario has its own protected storage, separate from the normal journal and credentials. Automated UI tests have a separate Dev Lab storage scope. Release builds exclude the tools.

[Screen review and captures](onboarding-review.md) · [Pip art and provenance](pip-art-direction.md).

Completed onboarding UI evidence:

- `.build/onboarding-final-ui.xcresult`: all 26 screen captures, full setup-to-gate flow, interrupted-setup resume, unconnected purchase/restore, sample check-in/edit/relaunch, weekly reflection, weight entry and local deletion passed. The initial run also contained two failing scrolling checks.
- `.build/onboarding-accessibility-final.xcresult`: the two follow-up cases passed after correcting gesture bounds, adding milestone keyboard dismissal, applying an explicit dark-review appearance and compacting the paywall footer at accessibility text sizes. These cover milestone creation and screens 21/26 with the largest Dynamic Type setting.
- Native light/dark captures were inspected. Pip's ambient animation now transforms one render instead of crossfading two character poses.

Final Dev Lab verification:

- `.build/dev-lab-verified.xcresult`: three UI cases passed, covering empty/sample/sparse/month scenarios, the 26-screen catalogue, feature shortcuts, save/reload/restart/resume and preservation of the original onboarding.
- `.build/dev-lab-setup.xcresult`: the fourth case passed for fresh, halfway and paywall shortcuts. [Dev Lab captures](onboarding-review.md#dev-lab) were exported unchanged and visually inspected.
- Debug and Release native builds passed. The Release binary excludes the Dev Lab strings and controls. The initial sandbox reinitialization loop was fixed by creating its store once in the launch action; disposable directories from the failed test were removed.
- All **83 domain checks passed directly in iOS Simulator**, using the existing `CoreTests.swift` compiled for `arm64-apple-ios17.0-simulator` and run with `simctl spawn`. The final macOS-host rerun encountered Cocoa 513/EPERM on protected writes while the Mac was locked; an ordinary temporary-file write succeeded. Production file protection and test assertions were retained.
- All **30 Node checks** and the Vite production build passed. No live service, payment or deployment occurred.

The existing four app tabs are Today, Journey, Pip and You. Live billing, cloud accounts, reminder delivery, analytics, real-device checks and market validation remain pending.

## Finch reference pass — 1 November 2026

Mobbin MCP became available on the latest retry. Inspected Finch home, wardrobe and onboarding images directly, plus broader self-care search results. Applied two Finch patterns to **Today and Pip** in native SwiftUI, using the user's confirmed plum, cream and apricot direction and the existing original Pip renders.

- [Finch home](https://mobbin.com/screens/e7f40efd-01a8-4f03-828e-31db0c35dbc2): a character room above compact daily actions. Along now uses an original reading nook, a direct check-in button and individual routine rows. Tapping the room opens Pip. No energy, currency or health-task reward system was added.
- [Finch wardrobe](https://mobbin.com/screens/fd25240a-f998-4164-bbcf-abbe3fff15d4): character preview above visual choices, with a selected state. Along's three existing keepsakes now appear directly below Pip with a “Wearing” label. Their existing availability and persistence rules are retained.
- The room is drawn locally with SwiftUI. It adds no image service, package or animation. At accessibility text sizes, the speech moves above the room and keepsake choices become vertical rows.
- The 26-screen onboarding, no-trial offer, journey records, weekly reflection and Dev Lab remain available. This pass changes Today and Pip; it does not redesign all 26 onboarding screens.

Comparison files contain the actual simulator captures, embedded so the HTML opens independently: Today light, Pip light, Today dark, Pip dark.

Evidence limitation: the applied reference patterns come from one product, Finch. They are visual design references, not proof of retention, conversion or demand.

Verification for this pass:

- `bash scripts/check.sh`: **30 Node tests, 83 Swift domain checks and the Vite production build passed** on the host. Log: `.build/finch-checks.log`.
- `.build/finch-redesign.xcresult`: review captures, keepsake persistence and the existing check-in/edit/relaunch flow passed (3 tests).
- `.build/finch-final.xcresult`: light/dark/largest-text actions, keepsake persistence and Dev Lab setup shortcuts passed (3 tests).
- `.build/finch-delivery.xcresult`: final layout and keepsake persistence passed (2 tests), including check-in and selection at the largest accessibility text size. Verified the running simulator through the native UI as well.
- `.build/finch-screen-captures.xcresult`: the design review case passed again with full-screen capture. The runner intermittently omitted native bars in Today captures; its light/dark comparison panes use the earlier `.build/finch-final.xcresult` captures, whose layout was checked against the final running app. Pip panes use the final screen-capture run. This is a capture limitation, not a claim of completed real-device review.
- Release simulator build passed; log `.build/finch-release-delivery.log`. No payment, deployment or external service was activated.

## Full app styling and 2D Pip — 1 November 2026

This pass extends the confirmed plum, cream and apricot direction to all 26 onboarding screens, Journey, check-ins, milestones, optional weight entry, weekly reflections, You, Privacy and membership views. Shared components provide rounded choice cards, coloured icon tiles, consistent fields and companion headings. Existing records and the hard paywall remain intact: **no trial**. Checkout and restore are still disconnected and cannot grant access. Debug preview remains an explicitly labelled development route.

Pip now uses five original transparent 2D illustrations and a matching opaque app icon. The reading nook remains native SwiftUI. The new interactions are:

- Tap or hold Pip for a friendly reaction and haptic feedback. Reduced Motion suppresses movement. Petting has no effect on records or rewards.
- Choose a reply in one of three original, scripted stories. A discovery is saved locally and can be revisited; it survives restarting, appears in export as fictional companion content and clears with local data. There is no live AI chat.
- Preview locked keepsakes without equipping or unlocking them. Available keepsakes retain the existing recorded-day rules and persistence.

References inspected through Mobbin: Finch’s [petting](https://mobbin.com/flows/3644cfb2-cfe3-42d4-b910-02eb4f8ce3b5), [chatting with a pet](https://mobbin.com/flows/6af44145-2846-4ab8-857a-3225dc3f8760), [outfit preview](https://mobbin.com/flows/8d11ddab-533c-4a91-aa43-1c5541c6fd33) and [onboarding](https://mobbin.com/flows/80ef83ef-f872-4825-b18d-6b193d60a9aa). Applied patterns are a visible companion, short story exchanges, saved discoveries and a character preview above visual choices. Artwork, writing, palette and room are Along’s. No Finch currency, energy or penalties were introduced. These are references from one product, not conversion or retention evidence.

Review: all 26 screens and app gallery, [onboarding review](onboarding-review.md), [2D artwork provenance and prompts](pip-art-direction.md).

Verification for this pass:

- `bash scripts/check.sh`: **30 Node tests, 91 Swift domain checks and the Vite production build passed**. The added domain checks cover discovery validation, persistence, replacement, export, reset and separation from health records and entitlement state. Log: `.build/whole-style-checks.log`.
- `.build/whole-style-ui.xcresult`: 17 UI cases ran. Fourteen passed, including all 26 onboarding captures, petting/story/discovery persistence, keepsake persistence, journal editing, interrupted setup, weekly reflection, Dev Lab isolation and the disconnected purchase/restore gate. Three failures exposed two layout issues: the Journey add button was obscured by the Debug strip, and the companion name field sat too low above the fixed footer.
- Moved the Journey menu into its page header and the companion name field above Pip’s room. `.build/whole-style-fixed.xcresult`: **all four focused cases passed**, covering milestone creation, complete onboarding to the hard gate, weight entry/deletion and refreshed app screenshots. Across the initial and focused runs, all 17 UI cases have passing results.
- `.build/whole-style-accessibility.xcresult`: the dark-mode/largest-text case passed again with stronger assertions that both annual and monthly plans can actually be selected. The test scrolls their centres into the usable content area before tapping; the selected price also appears in the fixed footer.
- Debug and final Release simulator builds passed. Release log: `.build/whole-style-release-final.log`. Inspected all 26 opening screens, app screens, story states and dark/large-text captures. Also inspected Today, Journey’s corrected add button and Pip directly in the running Simulator. Native bars are intermittently absent from XCTest screenshots; the captures are preserved unchanged, and the running app was checked separately.
- Pip comparison and welcome comparison embed their before/after screenshots and open independently. The complete gallery keeps the original screenshot files alongside its HTML. Screen 20 and Journey captures were refreshed after their fixes.

Pip remains Along’s original companion. Live billing, cloud accounts, reminder delivery, analytics, full VoiceOver and real-device review remain pending. No payment, deployment or external service was activated.

## Implementation verification log

Native: Xcode 26.3, iPhone 17 Pro simulator, iOS 26.3. Project: `apps/ios/Along.xcodeproj`, scheme Along. No signing or Apple Developer account needed for the simulator build.

- `xcodebuild ... test` completed the three main UI flows with **0 failures**: blank onboarding/milestone, sample onboarding/check-in/edit/relaunch, optional weight/local-data deletion/relaunch. Result: `.build/AlongVerified2.xcresult`.
- A focused fourth UI test of the completed weekly reflection and two sample milestones passed: `.build/AlongReflection.xcresult`.
- `swiftc apps/ios/Along/Models.swift tests/ios/CoreTests.swift ...` and the resulting binary passed **21 checks**: same-day replacement and identity, date boundaries, routine removal, note/title limits, kg/lb conversion, persistent cosmetic unlocks, sample provenance and Codable round-trip.
- The weight UI test initially scrolled past the chart. Smaller bidirectional scrolling corrected the test. The chart was also updated to separate fictional sample records from personal records, with a dashed sample series and legend.
- Today was visually inspected in light/dark appearance and accessibility-extra-large text. Serif titles now use SwiftUI `ScaledMetric`; original simulator settings were restored. Full VoiceOver and device testing is still pending.
- Screenshots: Today, Journey, Pip, Welcome, dark, large text.

API: 25 Node tests pass, including actual SQL migrations executed against in-memory SQLite. A parent-run localhost HTTP smoke test also passed: health 200 with `liveReady:false`, check-in response `stored:false`, disabled waitlist 503. No provider calls occurred. `apps/api/README.md` documents all activation boundaries.

The app uses protected local JSON excluded from device backups. Failed reads do not silently overwrite the journal. Per-entry sample labels survive editing and export. Keychain/URLSession utilities exist as dormant seams; there is no account or cloud connection. Pricing is a non-purchasable preview. Live services, TestFlight and real market results remain unverified.

Web: 5 Node checks pass; Vite 8.3.5 production bundle builds with pinned React/ReactDOM 19.3.1. Headless Chrome/Playwright verified desktop and 390px mobile layout, explicit mood/appetite choice, 500-character note cap, save/journey, same-day edit, milestone accuracy, reset cancellation/confirmation, disabled waitlist, no browser storage and no external requests. Screenshots were visually inspected. Browser-only state deliberately clears on refresh; native local persistence is separate. A test assertion was made case-insensitive to account for CSS text capitalisation.

Run commands from `plateful`: `bash scripts/check.sh`, `bash scripts/dev-api.sh`, `bash scripts/dev-web.sh`. The web preview is localhost-only. All source is assembled on `codex/glp1-nutrition`; no remote push or publication occurred.

## Ask Along · 2 December 2026

Home opens a question sheet for the current journal. Follow-ups can refer to the previous topic and a named peptide. Answers about timing, sites, daily records and inventory come from the same local models as the tracker. A model can select a supported topic, while the app controls every displayed answer. A local guide is available when the system model is unavailable. Online classification requires a configured Worker, sign-in and consent for the current conversation. Its configuration is documented in the API README.

The main-based build passed 907 Swift checks and 34 API and web tests. The Debug and Release sources linked for the iOS Simulator, the UI test source type-checked, and the web build passed. Tests exercised local responses, ambiguous and clinical questions, sparse records, follow-ups, user identity, rate limiting, rejected provider output and the request sent to a test provider. The local simulator service refused connections. No live Apple model response or hosted-provider call was observed in this environment.

## Daybook journal integration, 5 December 2026

Home, Progress, Vault and Settings now share the Daybook palette, stationery artwork and serif headings. Progress includes a weight trend on its landing screen when weight tracking is enabled. The integrated iOS sources passed Swift type checking against the iPhone Simulator SDK. Repository checks and the web production build passed. The local CoreSimulator service was unavailable, so the integrated UI still needs a simulator or device walkthrough.

## Vault traceability and appointment summaries · 12 December 2026

[Research and prioritisation](vault-value-research.md) covers the ten requested apps, store reviews and community discussions. Inventory and searchable history are the strongest reasons to test a paid bundle. The research does not establish a price or renewal rate.

- Vials and BAC water can carry a lot, source, location and plain-text certificate reference. Sealed stock groups can be corrected together. Search includes used items. Active cards sort by the discard date the person chose. Protocol-wide batch expiry stays in Protocol so one date cannot appear to apply to every lot.
- Dose details optionally link an entry to a vial by ID. History can find a lot. Mixed vial editors list linked records. Removing a vial clears links and preserves dose history. Recording or editing a dose leaves stock unchanged. Ask Along distinguishes active stock from used-up records.
- Reminders has a separate, default-off Vault switch under the master control. It schedules one generic local alert at 9 AM for each distinct upcoming discard date, subject to the existing notification cap. Dates whose alert time has passed do not fire retroactively. No new account credentials or remote services are needed.
- Progress can record a missing scheduled slot. Summaries cover 7, 30 or 90 days, optionally for one peptide. Detailed history and personal notes start off. Summaries exclude structured Vault details and never fill a missing historical amount from today's protocol. Recent weigh-ins remain accessible outside the chart window.
- Optional fields live inside existing schema 3 records. Older archives import without them. Earlier builds with strict key validation cannot import archives containing the new fields. Keep a current build for restore. Private metadata is part of journal backup data. The readable export does not add those fields.

Verification on the iPhone 17 Pro simulator running iOS 26.3

- The full check script passed with 42 API and web tests, the iOS configuration and compliance checks, Swift checks including 143 Vault, 241 protocol and 67 reminder checks, and the Vite production build. Debug builds of Along and AlongWidgetExtension succeeded.
- Six targeted Xcode UI tests passed. They covered scheduled calendar backfill, one-tap logging with unchanged stock, BAC water, the vial lifecycle including relaunch and restore, lot search and sharing defaults, and finding a linked dose by lot. The entire historical UI suite was not run.
- Live inspection used a separate sample journal. Checked Today, the dose editor, Progress, 7- and 30-day summaries, both Vault segments, the stock editor and the dated archive. The last archive and label layout refinements were rebuilt and inspected separately from the UI test run. Checked the active Vault layout at standard and accessibility-large text sizes. Full VoiceOver testing and physical-device notification delivery remain unverified. Reminder tests use a fake notification client. No live purchases, account changes, provider setup or deployment occurred.

## Journal medals, 12 December 2026

Progress offers 15 journal medals for days, weeks, notes and record details. Guided setup with an explicit weight goal opens Weight first and brings the start and target onto the trend chart. A directional goal adds three personal milestones at 25%, 50% and 100%. Maintenance has no directional score. Quick setup and people without a weight goal still open on History. A successful entry can earn multiple medals in a single brief announcement. Today shows a permanent medal only when the person pins one. The [reward design rationale](ux-knowledge-base.md#how-visible-should-rewards-be) covers competitor patterns and the open question of whether this helps retention.

- Notes and dose records, including skips, count once per day. Weeks run Monday to Sunday. Breaks never reset progress. Historical entries count, corrections and undo adjust the collection, and sample journals show a separate preview.
- Awards derive from dated records. Only the optional pin ID is saved. Schema 3 archives without it remain supported. Earlier builds with strict key validation cannot import an archive that includes a pin.
- No new analytics, account configuration, purchases, notifications or medication guidance.

Verification on iPhone 17 Pro, iOS 26.3

- The full check script passed, including 42 API and web tests, configuration and compliance checks, 285 core checks, 165 Vault checks, 260 protocol checks, account isolation, reminders, billing, backup versions, date identity and the Vite build.
- Xcode built the Debug simulator app, widget extension and UI tests. Four targeted Xcode UI tests passed across the iterations, covering medal unlock, pinning and unpinning, personal goal entry, calendar backfill, dose details and all four Progress sections. The entire Xcode UI suite was not run.
- Visually checked the collection, corrected centred medal artwork, first-day weight layout, halfway and goal-reached announcements and detail sheet with isolated simulator records. No production accounts or purchases were involved. The goal thresholds and personalised ordering are design decisions pending usability feedback.

## Personal progress, protocol planning and records, 12 December 2026

- Today and Progress share an optional check-in. People can rate mood, sleep, energy, recovery and appetite, record symptoms and severity, explicitly record a symptom-free day, and add a note. Missing ratings stay empty. Progress opens on Recap and links to the detailed seven, thirty and ninety day charts. Check-in medals count three, ten and thirty distinct days.
- The setup preview shows the person's upcoming week, personal progress and Vault. A goal crossing offers a review. The person can set a maintenance range, start a new weight goal or continue tracking. Plan history retains earlier dates and milestones. This leaves the medication schedule alone.
- The protocol calendar supports dated breaks per peptide. Both boundary dates count. Breaks suppress scheduled slots and dose reminders while preserving recorded doses and the original cadence. As with interval scheduling, dated reminders have a rolling horizon of up to 14 occurrences and need an app refresh to replenish.
- Vault activity lists lifecycle events and up to 40 manual changes per saved item. Spending totals group saved containers by currency, including used-up items and excluding deleted and sample records. In-app alerts count mixed and unmixed vials by peptide name, including when stock reaches zero. The app makes no deductions or estimates.
- Profile imports compatible UTF-8 CSV files up to 4 MB. Review the proposed records, skipped rows and ignored columns before adding them. New peptides start paused and unscheduled. A matching column layout is required, and the tests use synthetic fixtures. Progress and Profile can prepare a PDF or CSV with a date and field selection. Notes, sites, weight and check-ins require explicit selection. A JSON backup remains the full restore format. Older builds with strict schema 3 validation can reject backups containing the new optional fields.
- Apple Health access is a requested read of weight for 30, 90 or 365 days. The latest reading per local day is offered for review and existing days win. Saved entries can be part of a signed-in account backup. Account, billing, cloud and production settings were left untouched. Before release, enable HealthKit on the app ID, refresh signing profiles, verify permissions and revocation with physical hardware, review privacy disclosures and confirm a signed backup and restore with test accounts.

Verification on iPhone 17 Pro simulator, iOS 26.3

- The full check script passed with 42 API and web tests, project and privacy configuration checks, analytics, 40 account checks, 336 core checks, 190 Vault checks, 273 protocol checks, 30 transfer checks, 54 billing checks, 73 mocked reminder checks, 61 debug and 62 release backup checks, 75 day identity checks and the web build.
- Debug simulator builds succeeded for Along, the widget and the UI test bundle. Fifteen unique targeted UI tests passed across two runs. Two tests initially missed a switch and an expanding note field. Both passed after the tests targeted the actual controls. Additional tests covered a break, check-in history, goal maintenance, an empty-shelf alert, the setup preview and preparing a readable PDF before sharing.
- Inspected Today, check-in, Recap, Protocol and its calendar and break editor, Vault and activity, all three onboarding previews and the sample journal’s Apple Health restriction. Testing used isolated journals. No personal Health data, external file recipient, live purchase, real notification delivery, signed device or deployment was involved.

## Discoverable weight tracking and Vault history, 13 December 2026

- New journals show Weight by default. Empty older setup journals that skipped the weight question can see the prompt. Previously hidden records stay hidden. A person can dismiss the prompt or hide the feature from Profile. Confirmed Health imports respect the visibility preference. Recap shows change from the first saved weigh-in once there are two entries.
- Vault activity groups events by month, uses illustrated containers and shows the purchase cost on the addition row. Search still finds an item by its ID. Tap through to the specific container. Monthly totals use the date added and separate currencies. The bell opens threshold settings and a low-stock section appears only when needed.
- The interactive review and [research notes](onboarding-and-sites-review.md) cover setup, motion and Sites. These proposals do not change the live onboarding or 3D review. Captures use isolated local fixtures and development pricing.
- The full check script passed, including 342 core, 194 Vault, 273 protocol and 30 transfer checks. Debug builds for Along and its widget and seven targeted iOS 26.3 simulator tests passed. Inspected weight and Vault, opened an item and captured the 18 main setup steps and nine quick steps plus variants. No live account, Health permission, purchase or deployment was involved. Existing physical device and signing checks remain open.

## Birthday and age confirmation, 13 December 2026

- Quick and guided setup now use the same birthday wheel and age confirmation sheet. The earlier screen gallery records the previous design. Both captures here use a fictional birthday.
- The date stays in the current view. After confirmation, the draft stores only adult eligibility. Cancelling the sheet returns to the selected date. Leaving the step clears the selection. Older drafts with a saved birthday can still be opened and the date is removed on confirmation.
- The full check script passed, including 350 core checks. Debug builds for Along and the widget passed. On the iPhone 17 Pro simulator with iOS 26.3, verified underage blocking, correcting a date and continuing after confirmation. No changes to account configuration, billing or production services.
- Four targeted Xcode UI tests passed across both routes, including date correction, relaunch without confirmation, weekly scheduling, and dark mode at the largest accessibility text size.

## GLP-1 context in setup, 13 December 2026

- Quick and guided setup show one survey result between choosing a recognised GLP-1 and entering its schedule. Removing the last GLP-1 removes the step. The 100-dot graphic respects Reduce Motion, and the percentage and explanation form one VoiceOver element.
- The [November 2025 KFF Health Tracking Poll](https://www.kff.org/public-opinion/kff-health-tracking-poll-prescription-drug-costs-views-on-trump-administration-actions-and-glp-1-use/) found that 12% of U.S. adults reported current use. In guided setup with a confirmed lower weight goal, the screen instead describes the reasons for use among U.S. adults who had ever used a GLP-1. The displayed 62% combines 30% primarily for weight loss and 32% for both weight loss and a chronic condition. These are self-reported survey responses. The app makes no treatment prediction.
- [PeptidePal’s public gallery](https://screensdesign.com/apps/peptidepal-peptide-tracker/) describes its statistic sequence in frames 14–16. The previews are blurred, so its precise wording and journal attribution could not be checked.
- Debug builds of Along, the widget and UI test bundle succeeded. Both iPhone simulators were in use by other sessions. Live visual verification and execution of the new UI tests remain open. No changes to account configuration or deployment.
- The full check script passed, including 359 domain checks and the project compliance checks.

### Phase 5: three tabs, 21 December 2026

Along has three tabs: Today, Protocol and Progress. The selected tab is clamped to 0–2, so a saved fourth tab opens Today. The old first-run vial tour is removed; `hasCompletedAppTutorial` stays in saved data unchanged.

- Today shows what's due, the weekly check-in card when one is due, the next dose, the 4-week card when it's ready, and any "Paused, Plus needed" peptides. The daily feeling button and the pinned medal are gone; medals stay under Progress.
- Vials (formerly the Vault tab) open from a row in Protocol and need Along Plus; saved records are kept without it. Lot, source, storage, COA and price sit behind "More details", which opens by itself when a lot is saved. User-visible "Vault" copy now says Vials.
- Progress has History and Check-ins. History holds the calendar, recent doses, a "Last 5 sites" list (Plus) and a Notes link; the 3D body now appears only in the dose sheet. Check-ins holds the 4-week card or countdown, the chart and the list. Recap is removed. Older segment requests (recap, sites, notes) map to the new segments.
- Weight appears only after the person turns it on, from Check-ins or the Profile switch. New setups save the choice as off; existing journals keep theirs.
- App Store screenshot 2 now features check-ins and the 4-week card with its caveat; reviewer notes describe the free plan and three tabs. The Dev Lab wrench is DEBUG-only (inside `#if DEBUG`).

Verified: `scripts/check.sh` passed (496 domain checks, including the tab clamp, Weight staying off after setup and through backup and reopen, and Check-ins as the preferred segment; 80 reminder, 63 billing, backup and copy checks). The app typechecks and the UI test target builds. Not verified: the Phase 5 UI tests were rewritten (Progress segments, Vials in Protocol, Weight opt-in, check-ins, medals, vial review screens; Plus-dependent tests buy Plus in Xcode's local StoreKit test session) but their run was stopped before any finished, so they have no results yet.

