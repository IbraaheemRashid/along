# Along — App Store Connect Submission Package (v1.0.0)

> Draft App Store Connect metadata, Privacy Nutrition Labels mapped to actual Swift/Worker code, Age Rating answers, App Store Review Guideline checklist, Reviewer Notes, Screenshot Storyboard, and Release/Rollback Plan.
>
> **Pre-submission gate:** Resolve all 5 **Blocker** items in [compliance-audit-findings.md](compliance-audit-findings.md) before uploading the Release archive to App Store Connect.

---

The app now offers optional read-only body weight import under Profile → Apple Health. A person reviews new measurements before importing. Signed-in journal backups can include these entries and personal symptom notes. Before submission, review disclosures for health records and user-entered purchase costs, and test import on a physical iPhone.

## 1. Ready-to-Paste App Store Connect Listing

### Core Metadata (Character-Verified)

| Field | Exact Value | Length / Limit | Notes |
| --- | --- | --- | --- |
| **App Name** | `Along: Peptide & GLP-1 Tracker` | 30 / 30 | Hits top 3 search intents (`Peptide`, `GLP-1`, `Tracker`) + brand (`Along`). |
| **Subtitle** | `Protocol Schedule & Dose Log` | 28 / 30 | Zero repeated words from App Name. Pure organizational framing. |
| **Promotional Text** | `One calm Daybook for your peptide protocol. Log doses in one tap, track 3D injection sites, keep a manual vial Vault, and stay on schedule — private on your iPhone.` | 164 / 170 | Editable anytime without an app update. |
| **Keywords** | `injection,shot,site,rotation,vial,vault,reminder,journal,calendar,weight,semaglutide,tirzepatide,pin` | 100 / 100 | No spaces after commas, no repeats of Name/Subtitle words, no trademarked brand names (`Ozempic`, `Mounjaro`, etc. excluded per Guideline 4.1 / 5.2.1). |
| **Primary Category** | `Health & Fitness` | — | **Never** select `Medical` — Along is a personal tracking journal, not a medical device or clinical tool. |
| **Secondary Category** | `Productivity` | — | Reinforces schedule/organization positioning. |
| **Support URL** | `https://propernoun.studio/support` | — | Must return HTTP 200 with a working support email (`support@propernoun.studio`). |
| **Marketing URL** | `https://propernoun.studio/along` | — | Optional; keep aligned with zero-medical-claim copy. |
| **Privacy Policy URL** | `https://propernoun.studio/legal/privacy` | — | Must match `ALONG_PRIVACY_URL` in Release build settings and in-app `PrivacyView`. |
| **Terms of Use (EULA) URL** | `https://propernoun.studio/legal/terms` (and `https://propernoun.studio/legal/eula` or Apple Standard EULA) | — | Link both Privacy Policy and Terms/EULA inside the Full Description AND inside the app paywall (Guideline 3.1.2(c)). |
| **Copyright** | `© 2026 Proper Noun Studio` | — | Update to exact legal entity name registered on the Apple Developer account. |

### Full Description (Copy-Paste Ready)

```text
Keep your peptide and GLP-1 protocol organised in one calm, private Daybook.

Whether you are starting your first protocol or managing a multi-compound routine, Along keeps every scheduled dose, recorded injection site, vial inventory note, and optional weight entry in one clear place — without spreadsheets, noisy charts, or guesswork.

BUILT FOR CALM, CONSISTENT TRACKING
• One-Tap Dose Logging: See what is scheduled today and mark doses taken or skipped in a single tap. Add the exact time, amount, injection site, or a personal note whenever you want — or leave optional details blank.
• Flexible Schedules You Control: Track weekly, multi-day, daily, interval, or unscheduled protocols across popular GLP-1 and peptide names or any custom compound you enter.
• 3D Injection-Site History: Tap your recorded spot on an interactive 3D body map when logging a dose, and review your past site history anytime in Progress → Sites.
• Manual Supply Vault: Keep a personal inventory of your unmixed, mixed, and finished vials alongside bacteriostatic water bottles — recorded strictly as you enter them.
• Quiet Per-Peptide Reminders: Set optional local notifications for your scheduled doses and batch expiry dates. Notifications show only the name and amount — never notes or sites.
• Home Screen & Lock Screen Widgets with Privacy Mode: Check today’s progress ring and next scheduled time at a glance, or switch on Privacy Mode to hide compound names on your Home Screen and Lock Screen.
• Progress Without Shaming: Review your monthly calendar, dose history, notes, and optional weight log in kg or lb. Unlogged days stay neutral — never streak penalties or red failure marks.
• Built-In Ask Along Guide: Quickly look up your own saved schedule, last logged dose, last recorded site, or how to use Along — processed on-device by default.

PRIVATE BY DESIGN
• Your protocol, dose logs, notes, and Vault stay on your iPhone in private app storage.
• Optional cloud backup and cross-device sync when you choose to sign in with Apple, Google, or email.
• Export a readable copy or full JSON backup anytime, or delete your local data or entire account directly in Settings — even without an active membership.

MEMBERSHIP & PRICING
Along requires an active auto-renewable Along Membership to access the tracker:
• Along Yearly: $29.99 / year
• Along Monthly: $5.99 / month

There is no free trial. Payment is charged to your Apple Account at confirmation of purchase. Your membership renews automatically at the selected price unless cancelled at least 24 hours before the end of the current billing period. You can manage or cancel your subscription anytime in your Apple Account Settings.

IMPORTANT NOTICE
Along is a personal protocol tracking tool for adults aged 18 and older. Along does not sell, supply, prescribe, or recommend peptides, medications, dosages, schedules, mixing volumes, or injection sites, and it does not calculate concentrations or doses remaining. Nothing in Along is medical advice, diagnosis, or treatment. Always follow guidance from a qualified healthcare professional or prescriber.

Terms of Service: https://propernoun.studio/legal/terms
Privacy Policy: https://propernoun.studio/legal/privacy
EULA: https://propernoun.studio/legal/eula
```

### What’s New in Version 1.0.0

```text
Welcome to Along 1.0 — a calm Daybook for tracking your peptide and GLP-1 protocol.

• One-tap dose logging with flexible per-peptide schedules
• Interactive 3D body map for recording and reviewing injection-site history
• Manual Vault for tracking vials and bacteriostatic water bottles
• Home Screen and Lock Screen widgets with optional Privacy Mode
• Private on-device storage with optional Apple, Google, or email cloud backup and full export/deletion controls
```

---

## 2. Exact App Store Privacy Nutrition Labels (Mapped to Actual Code)

In App Store Connect → **App Privacy**, answer **"Yes, we collect data from this app"** (because Firebase Auth/Firestore, Crashlytics, Superwall, optional Tinybird `/events`, and optional Ask Along online mode transmit data off-device when active) and declare the exact matrix below.

> **Important:** `PrivacyInfo.xcprivacy` must mirror these exact collected data types (see Finding #6 in [compliance-audit-findings.md](compliance-audit-findings.md)).

### Data Collection Matrix

| App Store Privacy Category | Specific Data Type | Collected? | Linked to User? | Used for Tracking (IDFA/ATT)? | Purpose(s) | Exact Code Source |
| --- | --- | --- | --- | --- | --- | --- |
| **Contact Info** | Email Address | **Yes** (optional — only if user creates/signs into an account) | **Yes** | **No** | App Functionality (account authentication & password reset) | `AuthStore.swift:101,147,236,249` (Firebase Auth: Apple, Google, Email) |
| **Contact Info** | Name | **Yes** (optional — returned by Apple/Google OAuth if user shares it) | **Yes** | **No** | App Functionality (account display name in Settings) | `AuthStore.swift:101,115,360` (`SettingsView.swift:68`) |
| **Identifiers** | User ID | **Yes** (optional — Firebase Auth UID; Superwall anonymous app user ID) | **Yes** (Firebase UID) | **No** | App Functionality (cloud sync scoping at `users/{uid}/app/state`, subscription sync) | `AuthStore.swift:360`, `CloudSync.swift:190`, `SuperwallBillingBridge.swift:26` |
| **Health & Fitness** | Health | **Yes** (optional — only when signed in for Firestore cloud backup; stays strictly on-device when signed out) | **Yes** | **No** | App Functionality (encrypted-in-transit cross-device protocol backup of peptide schedules, dose logs, injection sites, symptoms, check-ins, Vault records and weight records including confirmed Apple Health imports) | `CloudSync.swift:246-254` (`journalBase64`, `setupBase64` → Firestore `users/{uid}/app/state`) |
| **User Content** | Other User Content | **Yes** (optional — personal dose/journal notes in cloud backup; typed question text if user explicitly opts into Ask Along Online AI for a chat session) | **Yes** (cloud backup) / Authenticated transient request (Ask Along; zero-data-retention `zdr: true`, not stored) | **No** | App Functionality (cloud backup; classifying an Ask Along help question into a static topic ID) | `CloudSync.swift:246-254`, `AskService.swift:83-94`, `apps/api/src/ask.mjs:80-86` |
| **Purchases** | Purchase History | **Yes** | **No** (anonymous StoreKit/Superwall entitlement sync unless identified) — *mark **Yes** if you ever call `Superwall.shared.identify(userId:)`* | **No** | App Functionality, Analytics (subscription status verification & paywall conversion reporting) | `BillingStore.swift:83,170`, `SuperwallBillingBridge.swift:24-26,64` |
| **Usage Data** | Product Interaction | **Yes** (Superwall paywall events `.superwallOnly`; optional opt-in Tinybird milestones `app_opened`, `setup_completed`, `first_log`, `week_two_return`, `paywall_viewed`, `purchase_completed` with `platform: "ios"` only — zero health or account fields) | **No** | **No** | Analytics (aggregate funnel & paywall performance) | `AnalyticsClient.swift:3-14,80`, `apps/api/src/events.mjs:5-45`, `SuperwallBillingBridge.swift:24` |
| **Diagnostics** | Crash Data | **Yes** (when `GoogleService-Info.plist` is bundled — Firebase Crashlytics) | **No** | **No** | App Functionality (crash stability diagnostics) | `CrashReporting.swift:16-26` |
| **All Other Categories** | Location, Financial Info, Sensitive Info, Browsing/Search History, Advertising Data, Contacts, Photos/Audio | **No** | — | — | Not collected anywhere in the app (`FirebaseAnalytics` disabled via `INFOPLIST_KEY_FIREBASE_ANALYTICS_COLLECTION_ENABLED = NO`; `NoOpAttributionProvider` keeps `heardFrom`/`referralCode` local only). | `generate_project.py:137`, `Attribution.swift:21-35` |

### Tracking Declaration
- **"Do you or your third-party partners use data for tracking purposes?"** → **No**.
  - Along does NOT link `AdSupport`, `AppTrackingTransparency`, or any MMP (`AppsFlyer` is not linked; `Attribution.swift` is a local `NoOpAttributionProvider`).
  - `SuperwallOptions.eventTrackingBehavior = .superwallOnly` (`SuperwallBillingBridge.swift:24`).
  - `NSPrivacyTracking` is `<false/>` in `PrivacyInfo.xcprivacy`.

---

## 3. Age Rating Questionnaire & App Store Review Guideline Checklist

### Age Rating Questionnaire (App Store Connect → App Information → Age Rating)

| Apple Questionnaire Item | Answer | Rationale |
| --- | --- | --- |
| Cartoon or Fantasy Violence | None | — |
| Realistic Violence | None | — |
| Prolonged Graphic or Sadistic Realistic Violence | None | — |
| Profanity or Crude Humor | None | — |
| Mature/Suggestive Themes | None | — |
| Horror/Fear Themes | None | — |
| **Medical/Treatment Information** | **Infrequent/Mild** (or **Frequent/Intense** if you want Apple's automatic 17+ gate aligned with Along's 18+ adult-only stance) | Along lets adults log self-tracked peptide/GLP-1 schedules and injection sites without giving medical advice. Selecting **Infrequent/Mild** yields **12+**, whereas **Frequent/Intense** yields **17+**. **Recommendation:** Select **Frequent/Intense** for Medical/Treatment Information so the App Store rating is **17+** (matching the in-app `"Are you 18 or older?"` gate in `SetupFlowView.swift:468` and reducing COPPA / minor-use scrutiny). |
| Alcohol, Tobacco, or Drug Use or References | None (or Infrequent/Mild if a reviewer considers prescription GLP-1/peptides drug references; start with **None** since Along is a personal wellness/protocol log, not recreational drug use) | — |
| Simulated Gambling | None | — |
| Sexual Content and Nudity / Graphic Sexual Content | None | Note: The 3D SceneKit body map (`BodyScene.swift`) is a featureless, anatomical mannequin strictly for injection-site logging (no nudity/sexual content). |
| Unrestricted Web Access | No | Only opens explicit legal/reference links in Safari. |
| Gambling and Contests | No | — |
| Made for Kids | **No** | Explicitly adults 18+ (`SetupFlowView.swift:468`). |

### App Store Review Guideline Compliance Checklist

| Guideline | Requirement | Current Status in Code | Action Required Before Submit |
| --- | --- | --- | --- |
| **5.1.1(v) Account Deletion** | In-app account deletion that deletes both local & server data and revokes Sign in with Apple tokens. | Implemented in `SettingsView.swift:78,422-466`, `LocalDataView.swift:25`, `AuthStore.swift:270-336`, `AccountJournals.swift:41-63`. Calls `Auth.auth().revokeToken(withAuthorizationCode:)` + Firestore transactional delete + `current.delete()`. | **Verify** Apple `.p8` key + Key ID + Team ID + Services ID are configured in Firebase Console so `revokeToken` succeeds on a physical iPhone (Finding #10). |
| **4.8 Sign in with Apple** | Required wherever Google Sign-In is offered; must follow Apple HIG button styling (Black, White, or White w/ Outline). | Offered on both `SetupFlowView.swift:356` and `SetupDesign.swift:486`. **HOWEVER**, `SetupFlowView.swift:391` colors the button **Daybook Cobalt blue** (`Daybook.cobalt`), violating Apple HIG! | **BLOCKER (#5):** Switch to native `SignInWithAppleButton` or strict `#000000`/`#FFFFFF` styling. |
| **3.1.2(c) Auto-Renewable Subscriptions** | Clear price, duration, no-trial notice, auto-renew 24-hour cancellation clause, Restore Purchases, and working HTTPS Terms/Privacy/EULA links on paywall & description. | `MembershipView.swift` & `SetupFlowView.swift` show StoreKit localized prices, no-trial text, Restore button, and legal links. **GAPS:** (1) `Release` config lacks `ALONG_*` build settings so purchases fail; (2) `SetupFlowView.swift:978` omits 24-hour renewal window & "App Store settings"; (3) `SettingsView.swift:216` fallback routes Terms to PrivacyView; (4) `propernoun.studio/legal/*` must be live HTTPS 200. | **BLOCKER (#4)** + **HIGH (#7)** + **MEDIUM (#13)**. |
| **1.4.1 / 1.4.2 Medical & Health Non-Advice** | No dosing recommendations, no diagnosis/treatment/efficacy claims, no reconstitution calculators, prominent disclaimers. | Strong guardrails across `VaultModel.swift` (manual only, never deducts/calculates), `AskTopic.swift:51-52,117-118` (hardcoded static medical/urgent refusal + emergency directive), `SettingsView.swift:224`, `SetupFlowView.swift:724`. | **MEDIUM (#14, #15):** Remove dead `PeptideReference` score table (`SetupModel.swift:256-294`) and add `"Example protocol"` caption to `SetupPhoneDemo` / `SetupWeekCard` so sample `250 mcg` / `2.5 mg` labels cannot be misread as dosing advice. |
| **2.1 App Completeness & Reviewer Access** | App must work end-to-end with no broken widgets, no dead capabilities, and clear reviewer testing path through the hard paywall. | **GAPS:** Verify requested weight import on a signed iPhone and confirm the body weight read purpose string in the archive. Historical audit items include missing App Group entitlement (`group.dev.along.prototype`) breaking the widget; missing `NSPrivacyAccessedAPICategorySystemBootTime` (`BodyScene.swift:442`); missing Release billing config. | **BLOCKERS (#1, #2, #3, #4)** + supply Sandbox/Demo account in App Review Notes below. |
| **5.1.1 / Privacy Manifest** | Accurate `PrivacyInfo.xcprivacy` for host app and extensions; accurate Privacy Nutrition Labels; no silent data leaks. | **GAPS:** `PrivacyInfo.xcprivacy` missing `SystemBootTime` (`35F9.1`), missing `1C8F.1` App Group reason, missing `AlongWidgetExtension` privacy manifest, missing Auth/Firestore/Superwall/Analytics data types; widget snapshot not cleared on sign-out. | **BLOCKERS (#1, #3)** + **HIGH (#6, #9)**. |

---

## 4. App Review Notes Template (Copy-Paste into App Store Connect)

Paste this into **App Store Connect → App Review Information → Notes** (and check **"Sign-in required"** with the Demo Account email and password filled in):

```text
REVIEWER GUIDE — ALONG (PEPTIDE & GLP-1 PROTOCOL TRACKER)

1. DEMO ACCOUNT & HARD PAYWALL TESTING
Along uses a hard paywall (Yearly $29.99/yr and Monthly $5.99/mo, auto-renewable, no free trial) backed by StoreKit 2 + Superwall. No payment is charged in Apple's Sandbox review environment.

Option A — Test with our pre-seeded Demo Account (fastest way to inspect all 4 tabs):
• Email: review@propernoun.studio
• Password: <INSERT_DEMO_PASSWORD_BEFORE_SUBMIT>
• Steps: On the Welcome screen, tap "Already have an account? Sign in" → "Continue with email" → sign in with the credentials above. Because this account has completed setup, you will see the Membership screen. Tap "Subscribe" to complete a free Sandbox purchase and unlock all four tabs (Home, Progress, Vault, Settings) pre-populated with fictional sample records.

Option B — Test full new-user onboarding:
• Tap "Set up my tracker" (or "Walk me through Along"), confirm 18+, pick any compound(s) and schedule, create an account (Apple, Google, or email), and complete a Sandbox purchase on the paywall.

2. ACCOUNT DELETION & DATA OWNERSHIP (Guideline 5.1.1(v))
• To test account deletion, please create a fresh test account (or sign in with Apple/email) so the shared Demo Account remains available if re-tested.
• Go to Settings → Account → Delete account (also available without a subscription via "Your data" on the paywall). Re-authentication permanently removes the Firestore cloud backup, local files, scheduled reminders, widget data, and Firebase Auth identity (and revokes Sign in with Apple tokens).

3. STRICT NON-MEDICAL TRACKING ARCHITECTURE (Guideline 1.4.1)
• Along is strictly a personal protocol logging journal for adults (18+). It never recommends, prescribes, sells, or calculates peptides, dosages, reconstitution volumes, concentrations, or injection sites.
• Vault (Tab 3) is manual inventory only: logging a dose never deducts from a vial, and no calculator exists anywhere in the app.
• Ask Along (accessible from Home) is a local-first help guide. Even when a signed-in user explicitly opts into "Use online AI" for a single chat session (with an inline consent dialog), the backend ONLY classifies the question into one of 17 predefined static topic keys and NEVER generates free-form medical text. Any symptom, dosing, mixing, or emergency query is intercepted locally with a static clinician/emergency referral.

4. WIDGETS & PRIVACY MODE
• Add the "Along Today" Home Screen or Lock Screen widget, then long-press → "Edit Widget" to toggle "Privacy Mode", which masks compound names on the Home Screen and Lock Screen.

5. OPTIONAL ANALYTICS & BACKEND
• Usage analytics ("Share app usage" in Settings → Your data) is opt-in and off by default. It sends only six non-sensitive app milestone names with `platform: "ios"` — zero health, peptide, or account data.
• Contact for Review Team: support@propernoun.studio
```

---

## 5. First-3-Screenshots Storyboard (High-Conversion Daybook Aesthetic)

Per Playbook Ch. 11 ASO rules: **real UI, big scannable captions, consistent Daybook palette** (`#F6F2E8` warm paper background, `#172C2C` deep ink typography, `#203F9F` cobalt accent, serif headline + crisp SF Pro subcaption). Capture at **6.9" iPhone 16 Pro Max (1320 × 2868)** and **6.5" iPhone (1284 × 2778)**.

> **Compliance guardrail for all screenshots:** Add a discreet `"Example schedule"` footer label or use neutral routine labels so no screenshot implies dosing instructions for unapproved compounds.

### Screenshot 1 — Hero Value Prop (Home / Today)
- **Top Caption (Serif, `#172C2C`, 2 lines max):**
  **"Your whole protocol, in one calm Daybook."**
- **Subcaption (SF Pro Medium, `#51615A`):**
  *One-tap dose logs, clear schedules, and quiet reminders.*
- **Device Frame UI:** `HomeView` showing Today's Daybook progress ring (e.g., 1 of 2 logged), crisp scheduled rows (e.g., `Semaglutide · Weekly · 8:00 AM` checked off in cobalt + next scheduled entry), and Daybook paper cards.
- **Visual Hook:** Immediately differentiates Along from sterile medical charts and busy grey-market calculators in under 2 seconds.

### Screenshot 2 — Interactive 3D Pin-Site History (Progress → Sites)
- **Top Caption (Serif, `#172C2C`):**
  **"Remember every spot you logged."**
- **Subcaption (SF Pro Medium, `#51615A`):**
  *Interactive 3D body map for effortless injection-site history.*
- **Device Frame UI:** `BodyMapView` (`Progress → Sites`) showing the minimalist SceneKit 3D mannequin with recent logged pin markers and clean site history cards underneath (e.g., "Left abdomen · 3 days ago").
- **Visual Hook:** Highest "thumb-stopping" visual feature in the app — immediately answers *"Where did I pin last time?"*

### Screenshot 3 — Privacy-First Widgets & Manual Vault
- **Top Caption (Serif, `#172C2C`):**
  **"Private by design. Even on your Lock Screen."**
- **Subcaption (SF Pro Medium, `#51615A`):**
  *Home Screen widgets with Privacy Mode, manual vial Vault, and on-device storage.*
- **Device Frame UI:** Split / layered composition showing the iOS Home Screen `Along Today` medium widget with the **Privacy Mode lock icon ON** (`Next dose · 8:00 PM · Scheduled dose`) floating subtly over the clean `VaultView` card list behind it.
- **Visual Hook:** Hits the #1 unspoken objection of peptide/GLP-1 users ("I don't want anyone glancing at my phone to see what I take").

### Optional Supporting Screenshots (Slots 4–6)
- **Screenshot 4 — Progress & Adherence Without Shaming:** `"See your rhythm, never red streaks."` — `ProgressScreen` monthly calendar + adherence view + optional weight trend card.
- **Screenshot 5 — Manual Supply Vault:** `"Track vials & BAC water your way."` — `VaultView` showing Unmixed / Mixed / Finished sections with clean manual status pills.
- **Screenshot 6 — Built-In Ask Along & Own Your Data:** `"Your records belong to you."` — `AskAlongView` answering *"When was my last logged dose?"* on-device + badge callouts for *On-Device First · Optional Cloud Sync · 1-Tap Export*.

### 15–30s App Preview Video Script (Optional Slot 0 — Playbook Ch. 11)
1. **0–3s:** Open `HomeView`, tap the circle beside today's scheduled entry → Daybook cobalt check + progress ring completes smoothly.
2. **3–9s:** Open Dose Sheet → tap the 3D body mannequin to drop a site pin → save with a quick note.
3. **9–16s:** Switch to `Progress` → show calendar dots + `Sites` 3D history view.
4. **16–22s:** Switch to `Vault` → tap a vial card showing clean manual status (`Mixed`).
5. **22–28s:** Cut to iOS Home Screen → show `Along Today` widget toggling **Privacy Mode ON** → lock icon appears, compound names hide cleanly. End card: **Along** serif wordmark on warm paper.

---

## 6. Release & Rollback Plan

### Pre-Release Gate (T-48h to T-0)
1. Patch all 5 **Blocker** and 5 **High** items from [compliance-audit-findings.md](compliance-audit-findings.md).
2. Run `bash scripts/check.sh` and full Xcode UI test suite (`AlongUITests`) — zero failures.
3. Complete 100% of the **Real-iPhone QA Script** in [cloud-billing-setup-runbook.md](cloud-billing-setup-runbook.md) on a TestFlight Release build (not Debug).
4. Verify live HTTPS 200 responses on:
   - `https://propernoun.studio/legal/privacy`
   - `https://propernoun.studio/legal/terms`
   - `https://propernoun.studio/legal/eula`
   - `https://propernoun.studio/support`
5. Confirm `Review` demo account (`review@propernoun.studio`) works end-to-end in production Firebase `peptide-tracker-6d1b1`.

### Staged Rollout (Phased Release — 7 Days)
Enable **Phased Release for Automatic Updates** in App Store Connect (note: for v1.0.0 initial launch, manual downloads always get v1.0.0; Phased Release applies to v1.0.1+ updates, while for v1.0.0 launch we gate traffic via **soft launch → paid/creator ramp**):
- **Day 0 (Soft Launch — Manual / Direct Links Only):** Release v1.0.0 live on the App Store with **Manual Release** triggered after approval. Do NOT publish creator posts or X/Product Hunt announcements for the first 4 hours. Make 1 real production purchase (or confirm production StoreKit catalog loads cleanly on a live App Store install), verify `Crashlytics` + `Tinybird` `/events` + `Superwall` live dashboard metrics.
- **Days 1–2 (Organic Soft Wave):** Start daily brand short-form videos + share with waitlist/close beta testers. Monitor crash-free sessions (target **>= 99.5%**), StoreKit product-load failure rate (target **< 0.5%**), and Firebase Auth error rate.
- **Day 3+ (Public Launch & Creator Ramp):** Publish launch day posts (X, LinkedIn, Product Hunt) and unlock SideShift / Trybe creator campaigns once stability metrics stay green for 48 hours.
- **v1.0.1+ Updates:** Always use App Store Connect **7-Day Phased Release** (1% → 2% → 5% → 10% → 20% → 50% → 100%).

### Rollback & Incident Controls (Zero-Rebuild Kill Switches)
| Failure Mode | Immediate Mitigation (No App Review Needed) | Escalation / Hotfix |
| --- | --- | --- |
| **Superwall paywall misconfigured or crashing** | In Superwall Dashboard, disable the `onboarding_end` campaign rule → app automatically falls back to the native SwiftUI paywall (`SetupFlowView.swift:819`, `SuperwallBillingBridge.swift:49`). | Fix Superwall template and re-enable without shipping a binary. |
| **Ask Along online AI erroring or spiking cost** | Set `ASK_ENABLED=false` in Cloudflare Worker production env (`wrangler deploy --env production`) → app gracefully hides/falls back to on-device Apple Foundation Models + built-in static guide (`AskService.swift:33-55`). | Inspect AI Gateway logs (headers/counts only) and `ASK_LIMIT` before re-enabling. |
| **Tinybird `/events` failing or rate-limited** | Set `TINYBIRD_ENABLED=false` on the Worker → iOS `AnalyticsClient` silently treats delivery as best-effort and never blocks UI (`AnalyticsClient.swift:86-93`). | Fix Tinybird token/datasource and re-enable. |
| **Severe iOS crash or billing bug post-launch** | For v1.0.1+: click **Pause Phased Release** in App Store Connect immediately. For v1.0.0: pause all creator/ad traffic and submit an **Expedited App Review** hotfix (`v1.0.1`) via `developer.apple.com/contact/app-store/?topic=expedite`. | Never disable Firestore rules or remove user data during an incident; preserve local journal integrity. |
