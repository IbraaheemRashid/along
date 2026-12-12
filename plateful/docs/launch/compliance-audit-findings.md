# Along — Pre-Submission Code-Level Compliance Audit Findings

> **12 December 2026 update** — This audit describes an earlier build. Item 2 covered an unused capability. Along now uses HealthKit for a user-requested weight import, with read permission and an app-only entitlement. Follow the current signing runbook and verify the real permission prompt, import, backup disclosure and revoked access before release. Keep the retired dashboard excluded.

> Grounded directly in inspection of `plateful/apps/ios/Along/*`, `plateful/apps/ios/AlongWidget/*`, `plateful/apps/ios/generate_project.py`, `plateful/apps/api/src/*`, and App Store Review Guidelines / Playbook Ch. 13.
>
> **Submission Readiness Verdict:** **DO NOT SUBMIT YET.** Five **Blocker (P0)** gaps will trigger automatic App Store Connect binary rejection (`ITMS-91053` / `ITMS-90683`) or immediate App Review rejection (`2.1`, `3.1.2`, `4.8`). All 5 are small, concrete patches that can be fixed in one focused PR before archiving for TestFlight.

---

## Summary Table

| # | Severity | Finding | Primary File(s) | Apple Code / Guideline |
| --- | --- | --- | --- | --- |
| 1 | **BLOCKER** | Missing `NSPrivacyAccessedAPICategorySystemBootTime` (`35F9.1`) for `ProcessInfo.processInfo.systemUptime` | `BodyScene.swift:442,459`, `PrivacyInfo.xcprivacy` | `ITMS-91053` (Auto-reject on upload) |
| 2 | **BLOCKER** | Unused `com.apple.developer.healthkit` entitlement & linked `HealthKit.framework` with missing `NSHealthShareUsageDescription` | `Along.entitlements:9-10`, `generate_project.py:41,83`, `BuildInfo.plist` | `ITMS-90683` + Guideline `2.5.1` / `5.1.1` |
| 3 | **BLOCKER** | Missing `1C8F.1` App Group UserDefaults reason in `Along/PrivacyInfo.xcprivacy` + missing `PrivacyInfo.xcprivacy` in `AlongWidgetExtension` *(note: `group.dev.along.prototype` entitlements were just added to both targets, but privacy manifests are still missing)* | `PrivacyInfo.xcprivacy:18-19`, `generate_project.py:187`, `WidgetSnapshot.swift:97` | `ITMS-91053` (Auto-reject on upload) |
| 4 | **BLOCKER** | `Release` build configuration omits all `ALONG_BILLING_*`, `ALONG_SUPERWALL_PUBLIC_KEY`, and `ALONG_*_URL` settings — Release archives permanently disable purchases | `generate_project.py:141-155`, `BuildInfo.plist:18-37`, `Secrets.example.xcconfig` | Guideline `2.1` + `3.1.2` |
| 5 | **BLOCKER** | Custom Cobalt-Blue "Continue with Apple" button violates Sign in with Apple HIG (non-monochrome brand fill) | `SetupFlowView.swift:356-397`, `SetupDesign.swift:486-575` | Guideline `4.8` / Apple HIG |
| 6 | **HIGH** | `PrivacyInfo.xcprivacy` `NSPrivacyCollectedDataTypes` declares only CrashData (omits Email, Name, User ID, Health, Other User Content, Purchase History, Product Interaction) | `PrivacyInfo.xcprivacy:6-15` | Guideline `5.1.1` / `5.1.2` |
| 7 | **HIGH** | Subscription disclosure on Onboarding Paywall omits 24-hour renewal window, Apple Account charge wording, and explicit App Store settings reference | `SetupFlowView.swift:978`, `OnboardingComponents.swift:314` | Guideline `3.1.2(c)` / Schedule 2 §3.8(b) |
| 8 | **HIGH** | Missing `ITSAppUsesNonExemptEncryption = false` in `BuildInfo.plist` & `AlongWidget/Info.plist` | `BuildInfo.plist`, `AlongWidget/Info.plist` | Export Compliance / TestFlight stall |
| 9 | **HIGH** | Widget snapshot privacy leak on account sign-out (and local delete) — previous account's peptide names/amounts remain on Home Screen | `AuthStore.swift:338-354`, `AccountJournals.swift:23-37`, `AlongApp.swift:101-103`, `SettingsView.swift:230` | Guideline `5.1.1` (Privacy / Multi-user exposure) |
| 10 | **HIGH** | Apple Sign-In account deletion calls `Auth.auth().revokeToken(withAuthorizationCode:)` which fails unless Apple `.p8` OAuth key is configured in Firebase | `AuthStore.swift:319` + Firebase Console config | Guideline `5.1.1(v)` |
| 11 | **MEDIUM** | `PrivacyView.swift` omits Crashlytics, Superwall, and Ask Along online AI disclosures (while `CrashReporting.swift` enables Crashlytics unconditionally) | `SettingsView.swift:367-411`, `CrashReporting.swift:20-25`, `BuildInfo.plist:22-23` | Guideline `5.1.1(i)` transparency |
| 12 | **MEDIUM** | Prototype Bundle ID (`dev.along.prototype`) + `Along.storekit` stale prices (`49.99`/`12.99` `en_GB` vs `$29.99`/`$5.99` `en_US`) | `generate_project.py:130,189`, `Along.storekit:74,83,102,111`, `OnboardingComponents.swift:93` | Release hygiene / QA mismatch |
| 13 | **MEDIUM** | `SettingsView.swift:216` fallback routes "Terms of use" to `PrivacyView()`, and Settings lacks a top-level "Restore purchases" row | `SettingsView.swift:103-111,215-219` | Guideline `3.1.2` / Playbook Ch. 13 |
| 14 | **MEDIUM** | Hardcoded example doses (`BPC-157 · 250 mcg`, `Tirzepatide · 2.5 mg`, `GHK-Cu · 1 mg`) in onboarding hero & widget preview lack explicit `"Example"` label | `SetupVisuals.swift:8-10`, `SetupFlowView.swift:460`, `WidgetSnapshot.swift:79-86` | Guideline `1.4.1` reviewer scrutiny |
| 15 | **MEDIUM** | Dead `PeptideReference` uncited numeric scores (`researchAttention`, `studyVolume`, `practicalUse`) + dead `Health*` / `Pip*` / `API.swift` compiled into Release | `SetupModel.swift:130-140,249-294`, `ProtocolModel.swift:245`, `HealthKitStore.swift`, `HealthDashboardView.swift` | Guideline `1.4.1` / Binary hygiene |
| 16 | **LOW** | `AGENTS.md:19` contradicts actual codebase (says "Do not enable Firebase Auth, Firestore") + no "Report issue / Support" link in `SettingsView` / `AskAlongView` | `AGENTS.md:19`, `SettingsView.swift:192-221`, `AskAlongView.swift:107-118` | Playbook Ch. 13 / Repo consistency |

---

## Detailed Findings & Exact Required Fixes

### BLOCKER #1 — Missing `NSPrivacyAccessedAPICategorySystemBootTime` (`35F9.1`)
- **Files:**
  - `plateful/apps/ios/Along/BodyScene.swift:442` (`samples.append((ProcessInfo.processInfo.systemUptime, x))`)
  - `plateful/apps/ios/Along/BodyScene.swift:459` (`let now = ProcessInfo.processInfo.systemUptime`)
  - `plateful/apps/ios/Along/PrivacyInfo.xcprivacy:16-21`
- **Risk:** `ProcessInfo.processInfo.systemUptime` is an Apple Required Reason API (`NSPrivacyAccessedAPICategorySystemBootTime`). App Store Connect's static binary scanner automatically rejects uploads with **`ITMS-91053: Missing API declaration`** when this reason is omitted.
- **Required Fix (choose one — Option A is safest and fastest):**
  - **Option A:** Add `NSPrivacyAccessedAPICategorySystemBootTime` with reason `35F9.1` (measuring elapsed time between events within the app) to `NSPrivacyAccessedAPITypes` in `PrivacyInfo.xcprivacy`:
    ```xml
    <dict>
        <key>NSPrivacyAccessedAPIType</key><string>NSPrivacyAccessedAPICategorySystemBootTime</string>
        <key>NSPrivacyAccessedAPITypeReasons</key><array><string>35F9.1</string></array>
    </dict>
    ```
  - **Option B:** Replace `ProcessInfo.processInfo.systemUptime` in `BodyScene.swift` with `recognizer.velocity(in: view).x` (or `ContinuousClock.now`) so the API is no longer referenced at all.

### BLOCKER #2 — Unused HealthKit Entitlement & Framework With Missing Usage Strings
- **Files:**
  - `plateful/apps/ios/Along/Along.entitlements:9-10` (`<key>com.apple.developer.healthkit</key><true/>`)
  - `plateful/apps/ios/generate_project.py:41-42,83` (links `HealthKit.framework`)
  - `plateful/apps/ios/Along/HealthKitStore.swift`, `HealthDashboardView.swift`, `HealthModel.swift` (unused dead code — Health tab was removed per `docs/accounts-and-billing-setup.md:7`)
  - `plateful/apps/ios/Along/BuildInfo.plist` (contains NO `NSHealthShareUsageDescription` or `NSHealthUpdateUsageDescription`)
- **Risk:** Guaranteed **`ITMS-90683: Missing Purpose String in Info.plist`** upload rejection AND **App Review rejection** for requesting the HealthKit entitlement without active user-facing HealthKit functionality.
- **Required Fix:**
  1. Remove `<key>com.apple.developer.healthkit</key><true/>` from `plateful/apps/ios/Along/Along.entitlements`.
  2. Remove `healthkit` / `healthkitbuild` from `plateful/apps/ios/generate_project.py:41-42,83`.
  3. Delete (or exclude from the `Along` target in `generate_project.py`) `HealthKitStore.swift`, `HealthDashboardView.swift`, and `HealthModel.swift`.

### BLOCKER #3 — Missing `1C8F.1` App Group UserDefaults Reason & Missing Widget `PrivacyInfo.xcprivacy`
- **Files:**
  - `plateful/apps/ios/Along/WidgetSnapshot.swift:97-104` (`UserDefaults(suiteName: "group.dev.along.prototype") ?? .standard`)
  - `plateful/apps/ios/Along/PrivacyInfo.xcprivacy:18-19` (declares only `CA92.1`, missing `1C8F.1`)
  - `plateful/apps/ios/generate_project.py:187` (`AlongWidgetExtension`'s `widgetresources` is empty `files = ()` — no `PrivacyInfo.xcprivacy` bundled)
- **Status Note:** `com.apple.security.application-groups` (`group.dev.along.prototype`) is now present in `Along.entitlements` and `AlongWidget/AlongWidget.entitlements` (`generate_project.py:193`), which solves container sharing — **but** the Required Reason API manifest requirements for App Group `UserDefaults` are still missing.
- **Risk:** Accessing App Group `UserDefaults(suiteName:)` requires reason **`1C8F.1`** alongside `CA92.1` in `NSPrivacyAccessedAPICategoryUserDefaults`, and `AlongWidgetExtension.appex` also needs its own `PrivacyInfo.xcprivacy` bundled in `widgetresources` to pass **`ITMS-91053`** validation.
- **Required Fix:**
  1. Add `<string>1C8F.1</string>` alongside `CA92.1` in `plateful/apps/ios/Along/PrivacyInfo.xcprivacy`.
  2. Create `plateful/apps/ios/AlongWidget/PrivacyInfo.xcprivacy` (declaring `NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, and `NSPrivacyAccessedAPICategoryUserDefaults` with `CA92.1` + `1C8F.1`) and add it to `widgetresources` in `generate_project.py:187`.

### BLOCKER #4 — Release Configuration Omits All Billing, Superwall, and Legal URL Settings
- **Files:**
  - `plateful/apps/ios/generate_project.py:141-155` (only populates `ALONG_BILLING_*`, `ALONG_SUPERWALL_PUBLIC_KEY`, and `ALONG_*_URL` inside `if config == "Debug":`; the `else:` Release block sets ZERO of these keys!)
  - `plateful/apps/ios/Along/BuildInfo.plist:18-37` (references `$(ALONG_...)` macros)
  - `plateful/apps/ios/Along/BillingConfiguration.swift:65-117`
- **Risk:** Every Release / TestFlight archive evaluates `$(ALONG_...)` as empty/placeholder strings → `BillingConfiguration.load()` returns `.unconfigured` → **hard paywall displays "Purchases unavailable" and disables the Subscribe button** (`SetupFlowView.swift:909`), locking every user and Apple Reviewer out of the app!
- **Required Fix:**
  1. In `plateful/apps/ios/generate_project.py`, detect `Along/Secrets.xcconfig` (if present) and attach it as `baseConfigurationReference` on `targetRelease` (or parse its non-comment `KEY = VALUE` pairs into `targetRelease` build settings), and print a clear warning if generating without `Secrets.xcconfig`.
  2. Never commit `Secrets.xcconfig` (verify `.gitignore` covers `**/Secrets.xcconfig`).
  3. Ensure `https://propernoun.studio/legal/{terms,privacy,eula}` are live public HTTPS 200 pages before archiving.

### BLOCKER #5 — Custom Cobalt-Blue "Continue with Apple" Button Violates Apple HIG (Guideline 4.8)
- **Files:**
  - `plateful/apps/ios/Along/SetupFlowView.swift:356-397` (`filled ? Daybook.cobalt : SetupTheme.surface` renders "Continue with Apple" in `#203F9F` cobalt blue!)
  - `plateful/apps/ios/Along/SetupDesign.swift:486-575` (renders "Sign in with Apple" in custom `SetupTheme.ink` `#172C2C` dark green-slate instead of native `SignInWithAppleButton` or pure `#000000`/`#FFFFFF`)
- **Risk:** Apple App Review routinely rejects apps under **Guideline 4.8 / Sign in with Apple HIG** when the Sign in with Apple button uses brand colors (like cobalt blue) instead of Apple's strictly mandated Black (`#000000`), White (`#FFFFFF`), or White with Outline styles, or diverges from Apple's logo proportions.
- **Required Fix:**
  - Replace the custom buttons in `SetupFlowView.swift:356` and `SetupDesign.swift:486` with SwiftUI's official `SignInWithAppleButton(.continue)` / `SignInWithAppleButton(.signIn)` (from `AuthenticationServices`) with `.signInWithAppleButtonStyle(.black)` in light mode / `.white` in dark mode, matching the 56pt height and capsule/rounded corner style (or strictly pure `Color.black` / `Color.white` with official Apple button chrome).

---

### HIGH #6 — Incomplete `PrivacyInfo.xcprivacy` Collected Data Declarations
- **File:** `plateful/apps/ios/Along/PrivacyInfo.xcprivacy:6-15`
- **Issue:** Currently declares ONLY `NSPrivacyCollectedDataTypeCrashData`. Does not declare:
  - `NSPrivacyCollectedDataTypeEmailAddress` (Linked: true, Tracking: false, Purpose: AppFunctionality — Firebase Auth)
  - `NSPrivacyCollectedDataTypeName` (Linked: true, Tracking: false, Purpose: AppFunctionality — optional Apple/Google OAuth display name)
  - `NSPrivacyCollectedDataTypeUserID` (Linked: true, Tracking: false, Purpose: AppFunctionality — Firebase UID / Superwall ID)
  - `NSPrivacyCollectedDataTypeHealth` (Linked: true, Tracking: false, Purpose: AppFunctionality — optional Firestore cloud backup of protocol/dose/weight records)
  - `NSPrivacyCollectedDataTypeOtherUserContent` (Linked: true, Tracking: false, Purpose: AppFunctionality — optional cloud-backed notes & opt-in Ask Along online question)
  - `NSPrivacyCollectedDataTypePurchaseHistory` (Linked: false, Tracking: false, Purposes: AppFunctionality, Analytics — StoreKit/Superwall)
  - `NSPrivacyCollectedDataTypeProductInteraction` (Linked: false, Tracking: false, Purpose: Analytics — Superwall `.superwallOnly` & opt-in Tinybird `/events`)
- **Required Fix:** Populate `NSPrivacyCollectedDataTypes` in `PrivacyInfo.xcprivacy` to match the exact App Store Connect Privacy Nutrition Labels table in [app-store-submission.md](app-store-submission.md).

### HIGH #7 — Auto-Renewable Subscription Disclosure Missing 24-Hour Window & Apple Account Wording
- **Files:**
  - `plateful/apps/ios/Along/SetupFlowView.swift:978` (`"\($0.priceWithPeriod), renews automatically until cancelled in Settings."`)
  - `plateful/apps/ios/Along/OnboardingComponents.swift:314` (`MembershipDisclosure`)
- **Risk:** **Guideline 3.1.2(c) / Schedule 2 §3.8(b)** requires clear disclosure of subscription title, duration, price, payment charged to Apple Account at confirmation, and auto-renewal unless cancelled **at least 24 hours before the end of the current period** in **App Store Account Settings** (not ambiguous "Settings").
- **Required Fix:** Replace the ad-hoc line in `SetupFlowView.swift:978` with `MembershipDisclosure(plan: draft.plan)`, and update `MembershipDisclosure` (`OnboardingComponents.swift:314`) to:
  > `"\($0.displayName) (\($0.priceWithPeriod)). No free trial. Payment is charged to your Apple Account at confirmation of purchase and renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in App Store Account Settings."`

### HIGH #8 — Missing `ITSAppUsesNonExemptEncryption = false`
- **Files:** `plateful/apps/ios/Along/BuildInfo.plist`, `plateful/apps/ios/AlongWidget/Info.plist`
- **Issue:** Without `<key>ITSAppUsesNonExemptEncryption</key><false/>`, every TestFlight upload stalls awaiting manual Export Compliance answers. Along uses only exempt standard HTTPS/TLS, Apple CryptoKit SHA-256 nonces/hashes, and standard iOS encryption.
- **Required Fix:** Add `<key>ITSAppUsesNonExemptEncryption</key><false/>` to both `BuildInfo.plist` and `AlongWidget/Info.plist`.

### HIGH #9 — Widget Snapshot Privacy Leak on Account Sign-Out & Local Delete
- **Files:**
  - `plateful/apps/ios/Along/AuthStore.swift:338-354` (`signOut()`)
  - `plateful/apps/ios/Along/AccountJournals.swift:23-37` (`select(_:)`)
  - `plateful/apps/ios/Along/AlongApp.swift:101-103,267-269`
  - `plateful/apps/ios/Along/SettingsView.swift:230-238` & `LocalDataView.swift:37-46`
- **Issue:** `AlongWidgetStore.clear()` is only called when `journals.deletionPending == true` (`AlongApp.swift:102`). When a signed-in user taps **Sign out**, `AccountJournals.select(nil)` sets `chooseDeviceJournal = true` (if a local device journal exists), unmounting `RootView` — leaving the signed-out user's peptide names and dose amounts cached in `AlongWidgetStore` on the Home Screen and Lock Screen!
- **Required Fix:**
  1. Call `AlongWidgetStore.clear()` inside `AccountJournals.select(_:)` whenever `userID == nil` or `chooseDeviceJournal == true` (and inside `AuthStore.signOut()`).
  2. Call `AlongWidgetStore.clear()` inside `SettingsView.deleteLocalData()` and `LocalDataView`'s delete action immediately after `store.clearJournal()` succeeds.

### HIGH #10 — Apple Sign-In Token Revocation Prerequisite for Account Deletion
- **File:** `plateful/apps/ios/Along/AuthStore.swift:319` (`try await Auth.auth().revokeToken(withAuthorizationCode: appleCode)`)
- **Issue:** Code implementation is compliant with Apple's June 2022 revocation rule, **but** Firebase Auth's `revokeToken(withAuthorizationCode:)` fails at runtime unless the Apple `.p8` Private Key, Key ID, Team ID, and Services/Bundle ID are configured in Firebase Console → Authentication → Sign-in method → Apple.
- **Required Fix:** Follow Step 1.4 & Step 3.1 in [cloud-billing-setup-runbook.md](cloud-billing-setup-runbook.md) and verify Apple Sign-In deletion end-to-end on a physical iPhone before submission.

---

### MEDIUM #11 — `PrivacyView.swift` Omits Crashlytics, Superwall & Ask Along Online Disclosures
- **Files:** `plateful/apps/ios/Along/SettingsView.swift:367-411`, `CrashReporting.swift:20-25`, `BuildInfo.plist:22-23`
- **Issue:** `CrashReporting.start()` unconditionally calls `setCrashlyticsCollectionEnabled(true)` whenever `GoogleService-Info.plist` is present (overriding `FirebaseCrashlyticsCollectionEnabled = false` in `BuildInfo.plist`), yet `PrivacyView` only mentions on-device storage, cloud backup, exports, and the optional Tinybird toggle — omitting Crashlytics, Superwall, and optional Ask Along online classification.
- **Required Fix:** Add a short `privacyBlock` in `PrivacyView.swift` summarizing Crash Diagnostics (Firebase Crashlytics, no journal content), Subscription Infrastructure (StoreKit & Superwall), and Optional Online Ask Along (per-chat consent, zero data retention).

### MEDIUM #12 — Prototype Bundle ID & Stale `Along.storekit` / Debug Prices
- **Files:**
  - `plateful/apps/ios/generate_project.py:130,189,229` (`dev.along.prototype`)
  - `plateful/apps/ios/Along/Along.storekit:74,83,102,111` (`49.99` / `12.99`, `en_GB`)
  - `plateful/apps/ios/Along/OnboardingComponents.swift:93` (`£49.99` / `£12.99`)
- **Required Fix:**
  1. Finalize whether to ship on `dev.along.prototype` or switch to a permanent production Bundle ID (e.g. `studio.propernoun.along`) **before** creating the App Store Connect app record.
  2. Update `Along.storekit` and `OnboardingComponents.swift:93` to `$29.99` / `$5.99` (`en_US`) so simulator StoreKit tests and QA screenshots match launch pricing.

### MEDIUM #13 — Settings Fallback Bug & Direct "Restore purchases" Row
- **File:** `plateful/apps/ios/Along/SettingsView.swift:103-111,215-219`
- **Issue:**
  1. Line 216 binds fallback `"Terms of use"` to `{ showPrivacy = true }` instead of `{ showTerms = true }`.
  2. `"Restore purchases"` is currently inside `MembershipView` rather than directly visible in `Settings → Membership`.
- **Required Fix:** Fix line 216 to present `MembershipTermsView()`, and add a direct `Restore purchases` row in `SettingsGroup(title: "Membership")`.

### MEDIUM #14 — Unlabeled Example Dose Amounts in Onboarding Hero & Widget Preview
- **Files:**
  - `plateful/apps/ios/Along/SetupVisuals.swift:8-10` (`"BPC-157", "250 mcg"`, `"Tirzepatide", "2.5 mg"`, `"GHK-Cu", "1 mg"`)
  - `plateful/apps/ios/Along/SetupFlowView.swift:460` (`"Next · BPC-157, tomorrow at 8:00"`)
  - `plateful/apps/ios/Along/WidgetSnapshot.swift:79-86` (`"BPC-157", "250 mcg"`, `"GHK-Cu", "1 mg"`)
- **Risk:** Strict Guideline `1.4.1` reviewers occasionally question specific `mcg`/`mg` numbers paired with unapproved research peptides (`BPC-157`) on welcome screens/placeholders.
- **Required Fix:** Add a subtle `"Example protocol"` caption beneath `SetupPhoneDemo` (and keep `Sample` pill visible in widget previews), or replace specific `mcg` figures in the animated welcome mockup with `"Morning · Daily"` / `"Weekly · Mon"` so no numeric dose is shown before the user enters their own.

### MEDIUM #15 — Dead `PeptideReference` Scores & Legacy Files Compiled in Release
- **Files:** `plateful/apps/ios/Along/SetupModel.swift:130-140,249-294`, `ProtocolModel.swift:245`, `API.swift`, `PipProgression.swift`
- **Issue:** `PeptideReference` contains uncited numeric scores (`researchAttention`, `studyVolume`, `practicalUse`) for unapproved compounds like `bpc-157` and `retatrutide`. Although not currently rendered in any SwiftUI view, keeping dead medical-claim-adjacent tables and retired `Health*`/`Pip*` files in the compiled binary creates unnecessary audit/regression risk.
- **Required Fix:** Delete `PeptideReference` / `referenceTable` / `categoryDefaults` and remove retired `Health*` / `PipProgression.swift` dead files.

### LOW #16 — Repo Docs Drift (`AGENTS.md`) & Support/Feedback Link
- **Files:** `plateful/AGENTS.md:19`, `plateful/apps/ios/Along/SettingsView.swift:192-221`, `AskAlongView.swift:107-118`
- **Issue:** `AGENTS.md:19` still says *"Do not enable Firebase Analytics, Auth, Firestore..."* even though Firebase Auth & Firestore are intentionally shipped (`docs/accounts-and-billing-setup.md`). Also adding a `"Support & Feedback"` (`mailto:support@propernoun.studio` or `https://propernoun.studio/support`) row in `Settings → About` and `"Report an issue"` in `AskAlongView`'s menu satisfies Playbook Ch. 13's AI/user-support hygiene.

---

## What Is Already Strong & Compliant (Preserve These!)

- **StoreKit 2 Entitlement Authority (`BillingStore.swift`, `BillingPolicy.swift`, `SuperwallBillingBridge.swift`):** Verified StoreKit 2 transactions are the sole authority; `options.testModeBehavior = .never`; `options.eventTrackingBehavior = .superwallOnly`; `#if DEBUG` strips Xcode transactions, `DevLabView`, and `Open design preview` cleanly from Release builds.
- **Non-Medical Vault & Ask Along Architecture (`VaultModel.swift`, `AskService.swift`, `AskTopic.swift`, `apps/api/src/ask.mjs`):** Vault never deducts or calculates reconstitution/concentration; Ask Along is strictly a topic classifier into 17 static replies with hardcoded local emergency/medical interception and OpenRouter `zdr: true` + `data_collection: 'deny'`.
- **Account Deletion Architecture (`AuthStore.swift:270-336`, `AccountJournals.swift:41-63`, `LocalDataView.swift:25`):** Survives network interruption via `account-deletion-pending`, re-authenticates per provider, revokes Apple tokens, transactionally removes Firestore docs, resets reminders, and stays accessible without an active subscription.
- **Opt-In Non-Sensitive Analytics (`AnalyticsClient.swift`, `apps/api/src/events.mjs`):** Off by default, ephemeral no-cookie `URLSession`, strict 6-event allowlist with `platform: "ios"` only — zero health, peptide, or user identifiers.
- **Notification Privacy (`ReminderSettingsView.swift:22`):** Dose notifications never include notes or injection sites.
