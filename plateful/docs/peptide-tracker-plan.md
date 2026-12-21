# Along: build plan

**Along: your first peptide protocol, without the spreadsheet.**

Along is for people running 1–3 peptides who aren't biohackers, especially
people who have just bought, or are about to start, their first peptides. It
sets up their week, reminds them, logs a dose in one tap and, after 4 weeks,
shows how their own check-ins have changed. It never recommends peptides,
doses, schedules, reconstitution volumes or cycle lengths, and it makes no
efficacy claims.

The first build (November 2026) delivered the protocol model, schedule engine,
dose sheet, reminders, Progress, Settings, local StoreKit and Superwall. The
December 2026 reposition below narrows it for first-timers: more than 20
trackers already offer the same features, most aimed at biohackers, and the top
one is free. Along competes on being the simplest.

## Reposition, December 2026

Each phase is one commit on `reposition-beginner`.

0. **Docs.** `AGENTS.md`, READMEs, this plan and `docs/progress.md` describe
   the new position, the onboarding order, freemium and the simplified tabs.
1. **One name.** No user-visible "Daybook" or "journal"; leftover GLP-1
   journal copy removed. A copy check in `scripts/check.sh` keeps it that way.
2. **Onboarding around the first week.** Welcome → age → experience →
   peptides → a schedule per peptide → what you hope to notice → baseline
   check-in → reminders → log your first dose or see your week → account →
   paywall. Every answer changes something the person sees later.
3. **Weekly check-ins and the 4-week card.** Goals map to 1–3 measures. A
   weekly card on Today, an optional weekly reminder, and a deterministic
   on-device summary of the person's own ratings with a permanent caveat.
4. **Freemium.** Free: one active peptide, logging, reminders, history and
   check-ins. Along Plus: unlimited peptides, the 4-week summary, backup and
   restore, CSV export and vials. A 7-day trial on the yearly plan when the
   App Store offers one. Extra peptides without Plus are paused at read time,
   never deleted.
5. **Simplify.** Three tabs: Today, Protocol and Progress. Vials move into
   Protocol. Progress shows History and Check-ins, Weight only when turned on
   and the last 5 sites as a list.
6. **Verify.** Checks, UI tests, a simulator walkthrough as a new user with
   Tirzepatide (weekly) and BPC-157 (daily), and screenshots.

## Out of scope until approved

AppsFlyer, Firebase beyond Crashlytics and account backup, AI features,
reconstitution or dose calculators, PDF export and a production release.
