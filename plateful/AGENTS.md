# Along agent guide

Along is a peptide protocol tracker. **Along: your first peptide protocol, without the spreadsheet.** It is for people running 1–3 peptides who aren't biohackers, especially people who have just bought, or are about to start, their first peptides. It sets up their week, reminds them, logs a dose in one tap and, after 4 weeks, shows how their own check-ins have changed. Along is the *simplest* tracker, not the deepest: if a feature doesn't help a first-timer in their first month, hide it or cut it. It is a supporting tool: it never sells, recommends or replaces peptides or clinical care. The build plan is [docs/peptide-tracker-plan.md](docs/peptide-tracker-plan.md). The old GLP-1 journal and its companion, Pip, are retired. The old apps/ios/Plateful files are abandoned experiments and must not be compiled into Along.

## Product

- **One name.** The product is Along. User-visible text never says "Daybook" or "journal" (`tests/ios/check_copy.py` enforces this). Internal type, file and asset names such as `JournalStore` and `DaybookStationery` stay as they are.
- **Onboarding is one route built around the first week:** welcome ("Your first peptide protocol, without the spreadsheet."), age check, experience, which peptides, a schedule per peptide, what they hope to notice (goals → check-in measures), an optional baseline check-in, reminders (only when something is scheduled), log the first dose or see the first week, account, then the paywall. Every question changes something the person sees later. Never apply one peptide's schedule to another. Retired screens stay in `SetupDraft.retiredSteps` so old drafts decode.
- **Freemium.** Free: 1 active peptide, one-tap logging, dose details, reminders, history and weekly check-ins. Along Plus ($29.99/yr with a 7-day trial when the App Store offers one, or $5.99/mo): unlimited peptides, the 4-week summary, backup and restore, CSV export, vials and site history. Gating reads only the verified `BillingEntitlement`. Without Plus, extra peptides show as "Paused, Plus needed": derived at read time, never stored, never deleted. The Superwall `onboarding_end` placement stays, with the SwiftUI paywall as fallback.
- **Three tabs:** Today, Protocol and Progress. Profile & settings opens from the avatar on Today. Today shows what's due, the next dose, the weekly check-in card when one is due and the 4-week card when it's ready. Progress has History and Check-ins; Weight appears only after the person turns it on. Sites is a "Last 5 sites" list; the 3D picker stays in the dose sheet.
- **Vials** live in Protocol (Plus). Storage is manual only: vials (unmixed, mixed, used up) and bac water bottles (unopened, open, used up); lot, source, location and price sit behind "More details". Amounts are exactly what the person enters. Logging a dose never deducts from a vial, and mixing a vial never subtracts from a bottle. Never calculate or show concentration, mg left, doses left or units per dose, and never suggest a bac water volume or a discard date.
- **Check-ins.** Weekly, optional, three taps or fewer. Goals map to 1–3 measures (see `FeelingEntry.Measure.measures(for:)`). Pain is scored so that lower means less pain. A skipped baseline makes the first check-in the baseline, labelled "Your first check-in". Missed check-ins and logs are unknown, not failures: they are left out, never counted as zero. No streaks and no guilt. One optional weekly reminder sits under Reminders.
- **The 4-week card** describes the person's own ratings: "Your recovery check-ins averaged 2.1 before you started and 3.4 over the last 4 weeks." It never says or implies that a peptide caused a change, and always carries the caveat "Based on N of your check-ins. Many things affect how you feel, so this isn't a measure of whether a peptide works." It notes overlapping peptides.
- **Visual language:** paper, ink and cobalt, with bold SF Pro headings, tracked uppercase section labels and stationery artwork, as defined in `AppDesign.swift` and `SetupDesign.swift`.

## Stack

- SwiftUI, Observation and URLSession for iOS. No third-party UI libraries.
- Cloudflare Worker with plain fetch handler; D1 with parameterised SQL; KV, R2 and Queues only when needed.
- Better Auth for live identity; OpenRouter/DeepSeek behind Cloudflare AI Gateway for live AI.
- Superwall and StoreKit for native payments, Stripe for web payments, Tinybird for events.
- Optional Firebase Crashlytics only when `GoogleService-Info.plist` is present. Do not enable Firebase Analytics, Auth, Firestore, Messaging or Remote Config.
- React and Vite for the web waitlist. No new vendors, router framework, ORM or UI kit.

## Boundaries

No dosing advice: the app never suggests a peptide, dose amount, schedule, reconstitution volume or cycle length. Dose amounts and schedules come from the person. No treatment, diagnostic or efficacy claims. Missed logs are unknown, not failures; no streak penalties or shaming. Demo mode must be conspicuous. Never present sample records as real history, a mock purchase as a real one, or local test data as real demand. No secrets in clients. Production routes remain disabled until configured and reviewed. AI is optional; do not invent an AI dependency.

Use separate git worktrees for parallel API, iOS and research work. Own only assigned paths. Do not modify another contributor's files.

## Verification

Run `bash scripts/check.sh` and the Xcode UI tests. Build the iOS Simulator target and inspect the running app where the environment permits. Document actual results and remaining account configuration in docs/progress.md. Never deploy production, make purchases, post social content or invent test results.

Named stack dependencies are authorised. Ask before introducing others, including attribution SDKs such as AppsFlyer. Prefer platform APIs.
