# Along — Cloud, Billing & TestFlight Setup Runbook

> Step-by-step operator runbook for every human-gated account, portal, CLI command, secret, and physical-iPhone QA check required to ship **Along v1.0.0** to TestFlight and the App Store.
>
> **Important Bundle ID Decision (Do This First):** Currently `plateful/apps/ios/generate_project.py` uses `dev.along.prototype` (main app), `dev.along.prototype.widget` (widget extension), and `group.dev.along.prototype` (App Group), and Firebase project `peptide-tracker-6d1b1` already has iOS app `dev.along.prototype` (`1:701995397873:ios:7d0fb375a68c8ab4026f50`).
> - **Option A (Fastest):** Keep `dev.along.prototype` if you are comfortable shipping with that permanent bundle ID.
> - **Option B (Recommended before creating the App Store Connect record):** Register a clean permanent bundle ID (e.g., `studio.propernoun.along`, widget `studio.propernoun.along.widget`, App Group `group.studio.propernoun.along`) and add that iOS app to Firebase `peptide-tracker-6d1b1` before Step 2. Once an App Store Connect app is created, its Bundle ID cannot be changed.
>
> The commands below use `dev.along.prototype` to match the current codebase; substitute your chosen production Bundle ID consistently if you choose Option B.

---

## 1. Apple Developer Portal

Open [Apple Developer Portal — Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list).

### 1.1 Register the App Group
1. Go to **Identifiers** → click **+** → select **App Groups** → **Continue**.
2. Description: `Along Shared Container`
3. Identifier: `group.dev.along.prototype` (must match `AlongWidgetStore.appGroupID` in `plateful/apps/ios/Along/WidgetSnapshot.swift:97`).
4. Click **Continue** → **Register**.

### 1.2 Register / Update Main App ID (`dev.along.prototype`)
1. Go to **Identifiers** → open `dev.along.prototype` (or click **+** → **App IDs** → **App**).
2. Enable Capabilities:
   - [x] **App Groups** → click **Configure** → check `group.dev.along.prototype`.
   - [x] **Sign In with Apple** → click **Edit** → **Enable as a primary App ID**.
   - [x] **In-App Purchase** (enabled by default for explicit App IDs).
   - [ ] **HealthKit** → enable for the Along app ID only. Refresh signing profiles. Validate read-only weight import, empty results and revoked access on an iPhone.
3. Click **Save**.

### 1.3 Register Widget Extension App ID (`dev.along.prototype.widget`)
1. Go to **Identifiers** → click **+** → **App IDs** → **App** → **Continue**.
2. Description: `Along Widget Extension`
3. Bundle ID (Explicit): `dev.along.prototype.widget`
4. Enable Capabilities:
   - [x] **App Groups** → click **Configure** → check `group.dev.along.prototype`.
5. Click **Continue** → **Register**.

### 1.4 Create Sign in with Apple Key (`.p8`) for Firebase Token Revocation (Required for Guideline 5.1.1(v))
> **Why this is mandatory:** `AuthStore.swift:319` calls `Auth.auth().revokeToken(withAuthorizationCode: appleCode)` during account deletion. Firebase Auth requires an Apple OAuth `.p8` key + Key ID + Team ID to mint a client secret and revoke tokens with Apple. Without it, **Apple Sign-In account deletion will fail during App Review**.

1. In Apple Developer Portal → **Keys** → click **+**.
2. Key Name: `Along Sign in with Apple Auth Key`.
3. Check **Sign in with Apple** → click **Configure** → select Primary App ID `dev.along.prototype` → **Save**.
4. Click **Continue** → **Register** → **Download** the `AuthKey_<KEY_ID>.p8` file (store in 1Password/Vault; never commit to git).
5. Record:
   - **Team ID** (top-right of Apple Developer Portal, 10 chars)
   - **Key ID** (10 chars from the created key)
   - **Services ID** (optional for iOS-only, or create a Services ID `dev.along.prototype.signin` under **Identifiers → Services IDs** if Firebase requests one alongside the App ID).

### 1.5 Enroll in the App Store Small Business Program (15% Commission)
1. Visit [developer.apple.com/app-store/small-business-program](https://developer.apple.com/app-store/small-business-program/).
2. Submit enrollment with your Apple Developer Account Holder login (must have Paid Applications Agreement active first).
3. Drops Apple's commission from **30% → 15%** up to $1M/year in proceeds.

---

## 2. App Store Connect

Open [App Store Connect](https://appstoreconnect.apple.com).

### 2.1 Agreements, Tax & Banking
1. Go to **Business** (Agreements, Tax, and Banking).
2. Ensure **Paid Applications Agreement** status is **Active** (bank account + W-9/W-8BEN tax forms approved). StoreKit Sandbox products will NOT return in-app until Paid Applications is active!

### 2.2 Create App Record
1. Go to **Apps** → **+** → **New App**.
2. Platform: **iOS**
3. Name: `Along: Peptide & GLP-1 Tracker`
4. Primary Language: `English (U.S.)`
5. Bundle ID: `dev.along.prototype`
6. SKU: `along-ios-v1`
7. User Access: Full Access → **Create**.

### 2.3 Create Subscription Group & Plans (No Free Trial)
> **Critical:** `BillingStore.swift:224-238` actively validates every fetched product and **throws `BillingFailure.trialConfigured`** if ANY introductory offer, free trial, or win-back free trial is attached! Keep Introductory Offers empty at launch.

1. Open your App → **Monetization** → **Subscriptions** → **Create Subscription Group**.
2. Reference Name: `Along Membership`
3. Add **App Store Localization** for the group (`English (U.S.)`): Display Name = `Along Membership`, App Name = `Along`.
4. Create **Product 1 (Yearly)**:
   - Reference Name: `Along Yearly`
   - Product ID: `dev.along.membership.annual`
   - Subscription Duration: **1 Year**
   - Subscription Prices: **$29.99 USD** (auto-equalize all 175 storefronts)
   - Introductory Offers / Promotional Offers: **None** (zero free trial)
   - Localization (`English (U.S.)`): Display Name = `Along Yearly`, Description = `Full access to Along peptide protocol tracking, 3D site history, Vault, and widgets. Billed yearly.`
   - Review Information: upload a clean paywall screenshot + note `"Yearly auto-renewable membership, no free trial."`
5. Create **Product 2 (Monthly)**:
   - Reference Name: `Along Monthly`
   - Product ID: `dev.along.membership.monthly`
   - Subscription Duration: **1 Month**
   - Subscription Prices: **$5.99 USD** (auto-equalize all storefronts)
   - Introductory Offers / Promotional Offers: **None**
   - Localization (`English (U.S.)`): Display Name = `Along Monthly`, Description = `Full access to Along peptide protocol tracking, 3D site history, Vault, and widgets. Billed monthly.`
   - Review Information: upload paywall screenshot + note `"Monthly auto-renewable membership, no free trial."`
6. Confirm both products show status **Ready to Submit** (not *Missing Metadata*).

### 2.4 Create In-App Purchase Key (for Superwall)
1. Go to **Users and Access** → **Integrations** → **In-App Purchase** → click **+**.
2. Name: `Superwall IAP Key` → **Generate** → **Download `.p8`**.
3. Record the **Key ID** and **Issuer ID** (shown at top of the Keys page).

### 2.5 Create Sandbox Tester Account
1. Go to **Users and Access** → **Sandbox** → **Testers** → click **+**.
2. Use a fresh email alias (e.g., `qa+along-sandbox@propernoun.studio`), strong password, App Store Country/Region `United States`.
3. Set **Subscription Renewal Rate** to `Monthly Renewal Every 3 Minutes` for rapid expiration/renewal QA.

---

## 3. Firebase (`peptide-tracker-6d1b1`)

Firebase project `peptide-tracker-6d1b1` already has Email/Password + Google Auth and Firestore (`nam5`). Complete the remaining manual wiring:

### 3.1 Enable Apple Auth Provider (With Revocation Key)
1. Open [Firebase Auth Providers — `peptide-tracker-6d1b1`](https://console.firebase.google.com/project/peptide-tracker-6d1b1/authentication/providers).
2. Click **Apple** → toggle **Enable**.
3. Expand **OAuth code flow configuration** (required so `Auth.auth().revokeToken(withAuthorizationCode:)` succeeds during account deletion):
   - **Services ID / Bundle ID:** `dev.along.prototype` (or your Apple Services ID if configured)
   - **Apple Team ID:** `<10-char Team ID>`
   - **Key ID:** `<10-char Key ID from Step 1.4>`
   - **Private Key:** paste full contents of `AuthKey_<KEY_ID>.p8` (including `-----BEGIN PRIVATE KEY-----` / `-----END PRIVATE KEY-----`)
4. Click **Save**.

### 3.2 Verify `GoogleService-Info.plist` & Firestore Rules
1. Download the latest `GoogleService-Info.plist` from Firebase Console → Project Settings → iOS app `dev.along.prototype`.
2. Place it at:
   `plateful/apps/ios/Along/GoogleService-Info.plist` *(verify it stays gitignored via `git status`)*.
3. Confirm `IS_ANALYTICS_ENABLED` is `false` (or unset) and `REVERSED_CLIENT_ID` is present.
4. Verify and deploy `plateful/firestore.rules` via Firebase CLI:
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful"
firebase login
firebase use peptide-tracker-6d1b1
cat firestore.rules
firebase deploy --only firestore:rules
```
Expected rule:
```
match /users/{userId}/app/{doc} {
  allow read, write: if request.auth != null && request.auth.uid == userId;
}
```

### 3.3 Create App Review Demo Account
1. In Firebase Console → **Authentication** → **Users** → **Add user**:
   - Email: `review@propernoun.studio`
   - Password: generate a strong, readable password and paste it into App Store Connect App Review Notes.
2. Sign in once on a TestFlight build with `review@propernoun.studio`, add 2 realistic example compounds (e.g., `Semaglutide` weekly + `BPC-157` daily), log 3–4 fictional doses with 3D injection sites and 1 manual Vault vial, confirm Settings shows `Last synced ...`, then sign out.

### 3.4 Verify Crashlytics Setup
1. In Firebase Console → **Crashlytics**, confirm the iOS app `dev.along.prototype` is activated.
2. Confirm Xcode Release build setting has `DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym"` (already set in `generate_project.py:154`).
3. Optional: add the Firebase Crashlytics `upload-symbols` Run Script phase or upload dSYMs from Xcode Organizer / App Store Connect after archiving.

---

## 4. Superwall & `Secrets.xcconfig`

Open [Superwall Dashboard](https://superwall.com/dashboard).

### 4.1 Configure Superwall iOS App
1. Create app **Along (iOS)** with Bundle ID `dev.along.prototype`.
2. Go to **Settings → App Store Connect**:
   - Upload the **In-App Purchase Key (`.p8`)**, **Key ID**, and **Issuer ID** from Step 2.4.
3. Go to **Products** → add both StoreKit products:
   - `dev.along.membership.annual` → map to Entitlement **`along.membership`**
   - `dev.along.membership.monthly` → map to Entitlement **`along.membership`**
4. Go to **Campaigns** → create placement **`onboarding_end`** (matches `BillingConfiguration.onboardingPlacement` in `BillingConfiguration.swift:14`):
   - **Option 1 (Launch fast with native Daybook paywall):** Leave `onboarding_end` paused/unassigned or set a 0% holdout so `SetupFlowView.swift:819` falls back seamlessly to the native SwiftUI Daybook paywall while still keeping Superwall ready for future remote A/B tests.
   - **Option 2 (Remote Superwall paywall):** Build a Daybook-styled paywall in Superwall presenting `dev.along.membership.annual` ($29.99/yr) and `dev.along.membership.monthly` ($5.99/mo) with zero free trial, auto-renewal disclosure, Restore button, and `propernoun.studio/legal/*` links, and assign to `onboarding_end`.
5. Go to **Settings → Keys** → copy the **Public API Key** (`pk_...`).

### 4.2 Create `Secrets.xcconfig` (Gitignored)
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/ios/Along"
cp Secrets.example.xcconfig Secrets.xcconfig
```
Edit `plateful/apps/ios/Along/Secrets.xcconfig` with real production values (note Xcode treats `//` as a comment in `.xcconfig`, so escape URLs with `https:/$()/`):
```xcconfig
ALONG_BILLING_ANNUAL_PRODUCT_ID = dev.along.membership.annual
ALONG_BILLING_MONTHLY_PRODUCT_ID = dev.along.membership.monthly
ALONG_SUPERWALL_PUBLIC_KEY = pk_<YOUR_REAL_SUPERWALL_PUBLIC_KEY>
ALONG_BILLING_ENTITLEMENT_ID = along.membership
ALONG_TERMS_URL = https:/$()/propernoun.studio/legal/terms
ALONG_PRIVACY_URL = https:/$()/propernoun.studio/legal/privacy
ALONG_EULA_URL = https:/$()/propernoun.studio/legal/eula
// Optional (enable only after Step 5 & 6 staging/prod smoke tests pass):
// ALONG_ANALYTICS_URL = https:/$()/api.propernoun.studio
// ALONG_EVENTS_URL =
// ALONG_ASK_URL = https:/$()/api.propernoun.studio/ask
```
> **Note:** Remember to ensure `generate_project.py` (or Xcode target Release Build Settings) includes `Secrets.xcconfig` per Blocker #4 in [compliance-audit-findings.md](compliance-audit-findings.md)! Verify `git status` shows `Secrets.xcconfig` is ignored and never committed.

---

## 5. Cloudflare Worker, D1, AI Gateway & Web Legal Pages

> Along's core iOS tracker works with **Firebase Auth + Firestore** and needs **no Cloudflare Worker** unless you enable: (a) opt-in Tinybird `/events` ingestion, (b) optional online `POST /ask` topic classification, or (c) web waitlist/legal pages on `propernoun.studio`.

### 5.1 Authenticate Wrangler & Create D1 Databases
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/api"
npx wrangler login
npx wrangler whoami

# Create staging & production D1 databases
npx wrangler d1 create along-staging
npx wrangler d1 create along-production
```
Copy the returned `database_id` values into `apps/api/wrangler.jsonc` under `env.staging.d1_databases` and `env.production.d1_databases` (binding name `DB`, `migrations_dir: "migrations"`).

### 5.2 Apply D1 Migrations (Staging First)
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/api"
npx wrangler d1 migrations apply along-staging --env staging --remote
```
*(Migrations `0001_app.sql` and `0002_journal.sql` create the reserved billing/usage/waitlist and journal tables.)*

### 5.3 Configure Cloudflare AI Gateway (Only If Enabling Online `POST /ask`)
1. Cloudflare Dashboard → **AI** → **AI Gateway** → **Create Gateway** (e.g., `along-ask`).
2. **CRITICAL PRIVACY SETTING:** In Gateway Settings, **DISABLE Payload Logging** and **DISABLE Logpush payload export** (verified by `AI_GATEWAY_BODY_LOGGING_DISABLED=true` in `apps/api/src/ask.mjs:25`).
3. Create a Cloudflare API token with `AI Gateway - Run` scope (`AI_GATEWAY_TOKEN`).
4. In `apps/api/wrangler.jsonc`, bind a Workers Rate Limiter named `ASK_LIMIT` (e.g., 12 requests per 60 seconds per UID).
5. In OpenRouter (`openrouter.ai`), create an API key (`OPENROUTER_API_KEY`) and confirm the chosen `ASK_MODEL` (e.g. `deepseek/deepseek-v4.1-flash-1017`) supports Zero Data Retention (`zdr: true`, enforced in `ask.mjs:81`).

### 5.4 Push Staging Worker Secrets & Deploy Staging
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/api"

# Required for Tinybird /events ingestion (after Step 6 below):
npx wrangler secret put TINYBIRD_APPEND_TOKEN --env staging

# Required ONLY if enabling online Ask Along (POST /ask):
npx wrangler secret put FIREBASE_WEB_API_KEY --env staging
npx wrangler secret put OPENROUTER_API_KEY --env staging
npx wrangler secret put AI_GATEWAY_TOKEN --env staging

# Deploy staging worker (set custom domain e.g. staging-api.propernoun.studio in wrangler.jsonc routes)
npx wrangler deploy --env staging
```
Set non-secret vars in `wrangler.jsonc` under `env.staging.vars`:
- `TINYBIRD_ENABLED: "true"`, `TINYBIRD_API_URL: "https://api.us-east.tinybird.co"` (match your Tinybird region), `TINYBIRD_DATASOURCE: "along_events_staging"`
- If enabling Ask Along: `ASK_ENABLED: "true"`, `AI_GATEWAY_BODY_LOGGING_DISABLED: "true"`, `FIREBASE_PROJECT_ID: "peptide-tracker-6d1b1"`, `AI_GATEWAY_ACCOUNT_ID: "<32-hex-acct-id>"`, `AI_GATEWAY_NAME: "along-ask"`, `ASK_MODEL: "deepseek/deepseek-v4.1-flash-1017"`.

### 5.5 Staging Health Check
```bash
export ALONG_STAGING_API="https://staging-api.propernoun.studio"
curl -i "$ALONG_STAGING_API/health"
# Note: /health returns 503 with mode:"unconfigured" while live journal routes are intentionally disabled —
# verify headers include `x-content-type-options: nosniff` and `cache-control: no-store`.
```

### 5.6 Deploy Web Legal Pages & Landing Page (`propernoun.studio`)
Before App Store submission, publish public HTTPS 200 pages at:
- `https://propernoun.studio/legal/privacy`
- `https://propernoun.studio/legal/terms`
- `https://propernoun.studio/legal/eula`
- `https://propernoun.studio/support`

Build & verify `apps/web` locally before deploying to Cloudflare Pages / Workers Static Assets:
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/web"
pnpm install
pnpm check && pnpm test && pnpm build
npx wrangler pages deploy dist --project-name along-web
```
Verify all 4 URLs return `HTTP/2 200`:
```bash
for path in legal/privacy legal/terms legal/eula support; do
  echo -n "$path -> "
  curl -s -o /dev/null -w "%{http_code}\n" "https://propernoun.studio/$path"
done
```

### 5.7 Production Worker Deploy (After Staging Smoke Tests Pass)
1. Rename `env.production.name` from `along-api-production-disabled` to `along-api-production` in `wrangler.jsonc` and attach the production custom route (`api.propernoun.studio`).
2. Apply migrations to `along-production`, set **separate** production Tinybird datasource (`along_events_prod`) and production secrets (`--env production`), and run:
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/api"
npx wrangler d1 migrations apply along-production --env production --remote
npx wrangler secret put TINYBIRD_APPEND_TOKEN --env production
npx wrangler deploy --env production
```

---

## 6. Tinybird Analytics Setup & Smoke Test

Along's Worker (`apps/api/src/events.mjs`) sends strictly non-sensitive milestone rows (`id`, `timestamp`, `name`, `platform`) via the Tinybird Events API (`/v0/events?name=<datasource>&wait=true`).

### 6.1 Authenticate & Push Datasource + Pipes from `apps/api/tinybird/`
```bash
pip install tinybird-cli
tb auth --interactive   # Select your workspace & region (e.g. us-east / eu-central)
```
The datasource and pipes are already defined in `plateful/apps/api/tinybird/`:
- `along_events.datasource` (`id UUID`, `timestamp DateTime64(3, 'UTC')`, `name`, `platform`)
- `funnel_daily.pipe`
- `retention_cohorts.pipe`
- `errors_hourly.pipe`

Push them to your staging Tinybird workspace (use a separate Tinybird workspace or datasource name for production) & create an append-only token:
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful/apps/api/tinybird"
tb push along_events.datasource
tb push funnel_daily.pipe
tb push retention_cohorts.pipe
tb push errors_hourly.pipe
tb token create static along_staging_append --scope "DATASOURCES:APPEND:along_events"
```
Copy the returned token and store it as Cloudflare Worker secret `TINYBIRD_APPEND_TOKEN` (Step 5.4). Repeat in your separate production Tinybird workspace/datasource for production.

### 6.2 Staging `/events` Curl Smoke Test
```bash
export ALONG_STAGING_API="https://staging-api.propernoun.studio"

# 1. Valid milestone should return HTTP 200 {"accepted":true,"stored":true}
curl --fail-with-body -X POST "$ALONG_STAGING_API/events" \
  -H 'Content-Type: application/json' \
  --data '{"name":"first_log","properties":{"platform":"ios"}}'

# 2. Sensitive/unknown payload MUST be rejected with HTTP 400
curl -i -X POST "$ALONG_STAGING_API/events" \
  -H 'Content-Type: application/json' \
  --data '{"name":"first_log","properties":{"platform":"ios","peptide":"BPC-157"}}'
```
Verify row landed in Tinybird:
```bash
tb sql "SELECT toDate(timestamp) AS day, name, count() AS events FROM along_events_staging GROUP BY day, name ORDER BY day DESC"
```

---

## 7. Xcode Archive → TestFlight Upload

### 7.1 Regenerate Project & Verify Pre-Archive Checks
```bash
cd "/Users/ibraaheemrashid/documents/ChatGPT/mobile app/plateful"
python3 apps/ios/generate_project.py
bash scripts/check.sh
```
Confirm `generate_project.py` prints `+ GoogleService-Info.plist` and `+ AlongWidgetExtension`.

### 7.2 Archive & Upload to App Store Connect
1. Open `plateful/apps/ios/Along.xcodeproj` in Xcode.
2. Select target **Along** → **Signing & Capabilities**:
   - Select your paid Apple Developer Team for **Along**, **AlongWidgetExtension**, and **AlongUITests**.
   - Verify **App Groups** (`group.dev.along.prototype`) is checked on BOTH **Along** and **AlongWidgetExtension**.
   - Verify **Sign in with Apple** is enabled on **Along**, and **HealthKit** is enabled on the app only. Check the weight read purpose string and confirm that the widget has no Health access.
3. Increment `CURRENT_PROJECT_VERSION` (Build number, e.g., `7`) in `generate_project.py` (for both `Along` and `AlongWidgetExtension` so they match!).
4. Select **Any iOS Device (arm64)** as destination → **Product → Archive**.
5. In Xcode Organizer:
   - Click **Validate App** first → confirm **zero ITMS warnings/errors** (specifically no `ITMS-91053` privacy manifest error, no `ITMS-90683` HealthKit string error, and no `ITSAppUsesNonExemptEncryption` prompt).
   - Click **Distribute App** → **App Store Connect** → **Upload** (keep **Upload your app's symbols** checked for Crashlytics/Organizer).
6. In App Store Connect → **TestFlight**:
   - Wait for build processing (~5–15 min).
   - Add yourself to an **Internal Testing** group and install via the TestFlight app on a physical iPhone.

*(CLI archive alternative once Automatic Signing is configured in Xcode:)*
```bash
xcodebuild archive \
  -project "plateful/apps/ios/Along.xcodeproj" \
  -scheme Along \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "plateful/.build/Along.xcarchive"
```

---

## 8. Real-iPhone TestFlight QA Script (Must Pass 100% Before Submit)

Test on a **physical iPhone** running the **TestFlight Release build** signed into your **Sandbox Apple Account** (`Settings → App Store → Sandbox Account`). Check off every single item:

### A. Onboarding, Auth & Two-Account Offline Sync
- [ ] **Fresh install → Quick Setup:** Confirm 18+ gate, select 2 compounds (`Semaglutide`, `BPC-157`), set schedules, inspect Plan summary. Confirm **no "Open design preview" button** and **no Dev Lab wrench** exist anywhere in the Release build.
- [ ] **Account A (Email/Password) + Sandbox Purchase:** Enter Account A credentials → reach paywall → verify localized prices (`$29.99/yr`, `$5.99/mo`), **no free trial text**, working `Terms`, `Privacy`, and `EULA` Safari links → purchase Monthly or Yearly with Sandbox tester → verify all 4 tabs (`Home`, `Progress`, `Vault`, `Settings`) unlock and Settings shows `Last synced ...`.
- [ ] **Two-Account Offline Sync Check:**
  1. In **Account A**, create distinctly named compound `"Alpha-Test"` and log 1 dose with a 3D injection site + note. Wait for `Last synced`.
  2. Turn **Airplane Mode ON**. Edit `"Alpha-Test"` (add a second dose/note).
  3. Turn Airplane Mode OFF? **NO — stay offline or sign out first:** Sign out of Account A (`Settings → Account → Sign out`).
  4. Verify Home Screen widget **immediately clears** (does NOT leak `"Alpha-Test"` while signed out).
  5. Reconnect internet and sign in to **Account B** (e.g., via Sign in with Apple). Verify Account B starts clean (or shows ONLY Account B's own records — zero bleed from Account A).
  6. Sign out of Account B, reconnect and sign back into **Account A**. Verify Account A's offline edit syncs up cleanly (or triggers the explicit `Choose which journal to keep` conflict prompt if edited on two devices).
- [ ] **Sign in with Google:** Verify Google OAuth round-trips back to Along via `REVERSED_CLIENT_ID` URL scheme without hanging.
- [ ] **Password Reset:** Trigger `Forgot password?` on an email account and verify Firebase delivers the reset email.

### B. Subscriptions, Restore & Cancellation (Guideline 3.1.2)
- [ ] **Restore Purchases:** Delete and reinstall the TestFlight build → sign into Account A → tap **Restore** on the paywall → verify membership unlocks without re-purchasing.
- [ ] **Manage Subscription:** In `Settings → Membership → Manage App Store subscription`, verify Apple's native Manage Subscriptions sheet opens cleanly.
- [ ] **Expiration Handling:** Let the 3-minute Sandbox monthly subscription expire (after max sandbox renewals) → foreground Along → verify access locks cleanly back to `MembershipView(canClose: false)` AND verify **"Your data & reminders"** / **"Export my records"** STILL works without an active membership.

### C. Reminders & Notifications
- [ ] **Dose Reminder:** Enable reminders in `Settings → Reminders`, schedule a compound 2 minutes in the future, lock iPhone → verify notification fires showing **compound name and amount only (no notes, no injection site)**.
- [ ] **Deep Link from Notification:** Tap the delivered notification → verify Along opens directly to `Home` with the `DoseSheet` for that exact slot.
- [ ] **Batch Expiry Reminder:** Add a mixed vial in `Vault` with an expiry date → verify it appears in `Settings → Reminders → Will remind for`.

### D. Home Screen & Lock Screen Widgets + Privacy Mode
- [ ] Add **Small** and **Medium** `Along Today` widgets to Home Screen and **Circular** + **Rectangular** widgets to Lock Screen.
- [ ] Log a dose inside Along → return to Home Screen → verify widget ring and count update within seconds (proving App Group `group.dev.along.prototype` sharing works in Release!).
- [ ] Long-press widget → **Edit Widget** → toggle **Privacy Mode ON** → verify lock icon appears and compound names/amounts are replaced with `"Scheduled dose"`.

### E. Account Deletion (Guideline 5.1.1(v))
- [ ] **Apple Sign-In Account Deletion:** Sign in with a disposable Apple ID → add 1 dose → go to `Settings → Account → Delete account` → complete Apple re-auth → verify deletion finishes **with zero error** (confirms `.p8` `revokeToken` works!).
- [ ] **Verify Cloud Wipe:** Check Firebase Console → **Authentication** (user gone) AND **Firestore** `users/{uid}/app/state` (document gone).
- [ ] Verify local notifications and widget snapshot are cleared.

### F. Accessibility & Resilience
- [ ] **VoiceOver:** Enable VoiceOver on iPhone → step through Welcome, Dose logging tap on Home, 3D site picker (verify accessible region selection fallback), Vault, Settings, and Paywall → confirm all buttons have >= 44pt targets and clear labels.
- [ ] **Dynamic Type XXXL:** Set iOS Text Size to Accessibility XXXL → verify Paywall plan cards stack vertically (`OnboardingComponents.swift:69`), Welcome screen scrolls cleanly, and no text clips.
- [ ] **Dark Mode & Reduced Motion:** Toggle Dark Mode + Reduce Motion → verify Daybook night palette (`#192020` / `#242E2C` / `#B3C6FF`) and opacity-only transitions.
