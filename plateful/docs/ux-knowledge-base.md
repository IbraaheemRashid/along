# Along — iOS UX, Information Architecture & Design Standards Knowledge Base

This knowledge base synthesizes our comparative research across **Apple HIG (iOS 26)**, **Mobbin iOS references** (Cal AI, WHOOP, Headspace Ebb, MyFitnessPal, stoic., Ladder, Bevel, Apple Health, Atoms, Duolingo), **category competitor teardowns** (Shotsy, MeAgain, Glowise, Pep AI, Lilly Health, Glapp), and five independent architecture, ergonomics, onboarding, and end-to-end QA audits.

All design decisions strictly obey Along's product boundaries (`plateful/AGENTS.md`):
- **Zero dosing advice** (never suggest peptides, doses, schedules, reconstitution math, or discard/expiry dates).
- **100% manual Vault** (logging a dose never deducts from vials; mixing never deducts from BAC water; zero concentration or doses-left calculations).
- **Zero streak shaming** (missed logs are unknown, never failures; no judgmental grades or percentages).
- **Hard paywall, no free trial** (transparent upfront disclosure).
- **Native SwiftUI only** (`Daybook` paper `#F6F2E8`, surface `#FFFCF4`, ink `#172C2C`, muted `#51615A`, cobalt `#203F9F`, sage `#EAF0E1`, bold SF Pro sans-serif display headings with tracked uppercase micro-labels).

---

## 1. Quantitative iOS Page-Length Budgets

Measured on iPhone 17 Pro (`402×874`, `1V ≈ 729 pt` visible viewport between status bar and floating tab bar; less inside modal sheets):

| Screen Type | Target Height | Hard Ceiling | Above-the-Fold Requirement |
|---|---|---|---|
| **Home / Today** | `1.0V` | `1.3V` | 7-day strip + up to 3 scheduled doses + primary 1-tap `Log` CTA |
| **Protocol** | `1.0V` | `1.5V` | Active peptide schedule cards + header `+ Add` |
| **Progress (each segment)** | `1.3V` | `2.0V` | Primary visual (calendar / 3D body / weight chart / notes search) visible on Screen 1 |
| **Vault** | `1.0V` | `1.5V` | Active mixed vials / open BAC bottles in use + header `+ Add` |
| **Settings** | `1.4V` | `2.0V` | Account/Membership, Preferences/Reminders, Data, Help/Legal (drill-downs via push) |
| **Onboarding step** | `1.0V` | `1.2V` | Question, all choices, and sticky bottom CTA without hiding choices |
| **Plan / Paywall** | `1.2V` | `1.5V` | Value summary, Yearly/Monthly cards, honest no-trial disclosure, and sticky CTA |
| **Create / Edit Sheet** | `0.8V` | `1.3V` | Required fields + sticky Save CTA; optional metadata folded in `DisclosureGroup` |
| **History / Archive List** | Unbounded | — | Must be date-grouped, lazy (`LazyVStack`/`List`), and `.searchable` |

### Onboarding layout

Use the same 560 pt maximum column for the header, content and pinned action. `SetupSpacing` gives each side 24 pt, starts content 20 pt below the header and leaves 24 pt between the heading and the first control. Keep 12 pt between choices. Questions use leading alignment. On steps with an optional secondary action, place it above Continue so the primary button stays put. The welcome page keeps its route and sign-in links below the primary action.

Use `SetupSummaryPage` for the weight goal, privacy and local journal confirmations. The illustration, centered heading and two-row card share the same alignment. Allow text to wrap and content to scroll at larger sizes. Describe what the tracker saves and what the person can do next without promising a health outcome.

---

## 2. Component Selection Taxonomy (Apple HIG + Top Consumer Apps)

| Need / Cardinality | Standard iOS Component | Anti-Pattern to Avoid |
|---|---|---|
| Binary on/off setting applying immediately | `Toggle` (`.tint(Daybook.cobalt)`) | Segmented toggle for boolean settings |
| Choosing between 2 named peer values (e.g., `kg / lb`) | Compact `SetupUnitToggle` (`minHeight: 44`, caller-owned width) | Hardcoded fixed width (`240pt`) inside a narrow row |
| Switching 2–4 peer views of one screen (labels ≤ 10 chars) | `AppSegmentedPicker` (one row max) | Stacking two segmented bars; >5 segments on iPhone; duplicating a segment as a card on another segment |
| Choosing 1 of 3–7 occasional options (e.g., peptide filter, units) | Native `Menu` with `Picker` (shows active checkmark, `44×44` min target) | Horizontal chip walls for 8–30 items; 1-item menus |
| Filtering 1–6 visible items applying to the *entire* screen | Horizontal filter chips (single row) | Chips that filter only half the screen while ignoring cards below |
| Picking from 8+ items (e.g., 71-peptide library) | Starter shortlist (≤ 8 items) + `.searchable` / search field | Rendering 49–71 chips expanded by default (`3.35V` wall) |
| Drilling into lists, details, archives, settings subpages | `NavigationStack` push (`NavigationLink`) | Stacking modal sheets 3 deep (`History → Dose → Site Picker`) |
| Quick 1–2 field entry (`≤ 380pt`) | `.medium` + `.large` sheet detent with grabber | Full `.large` sheet with giant illustration for a single number |
| Multi-field create/edit form | `.large` sheet, leading `Cancel`, sticky bottom `Save`, `.interactiveDismissDisabled(hasUnsavedChanges)`, root `.alongKeyboardDismiss()` | Inconsistent `✕` vs leading `Done` vs trailing `Done`; swipe-dismissing unsaved edits silently |
| Primary action on a screen | **One primary action per screen**, consistent position (row `Log` on Today; header `+ Add` on Protocol & Vault; header `Share` on Progress) | Two different `+` buttons on one screen; floating capsule overlapping content above iOS 26 Liquid Glass tab bar |

---

## 3. Card Density, Hierarchy & Repetition Rules

1. **Max 5 top-level blocks per tab** (≤ 3 visible on Screen 1).
2. **One inset grouped card with hairline dividers** for homogeneous rows (Recent doses, Weigh-ins, Settings groups, Protocol/Notes archive); separate raised cards only when each item carries its own primary action (Today dose rows, active Vault vials).
3. **Never nest a card inside a card.**
4. **Every fact appears ONCE per screen.** Never repeat Today's `1/3` across a section header, DayStrip ring, dedicated hero summary card, and bottom bridge card simultaneously.
5. **Every destination has ONE entry point per screen.** Never build a "Your journal" link drawer at the bottom of Home that duplicates tabs already sitting in the bottom Tab Bar.
6. **Consistent definitions across tabs.** Calendar completion rings and Today's summary must agree on `taken` vs `skipped`.

---

## 4. Competitive & Reference Pattern Synthesis

| App / Reference | Pattern Studied | Adopted in Along | Rejected & Why |
|---|---|---|---|
| **Shotsy** | Clear split between active schedule, shot logbook, calendar, and settings gear | Dedicated `Protocol` tab + `Today` log focus + `Settings` gear on Today | Pharmacokinetic blood-level curves (clinical/efficacy claim boundary) |
| **Pep AI / PepPal** | Clean top-bar profile/settings access; body-map rotation; clinician export | Settings gear in header; 3D site rotation first on Sites; 1-tap `Share` weekly summary in Progress header | Coaching/dosing AI chatbot & nutrition macro bloat |
| **Cal AI** | Crisp `~1.0V` Today screen; 7-day strip; minimal vertical bloat; centered unit toggle | `~1.0V` Today focus; clean `kg / lb` toggle | Floating `+` button colliding with scroll content |
| **Apple Health / stoic. / Ladder** | Search-driven lookup; compact recent preview + pushed full date-grouped logbook; clean right-aligned monospaced values | Inline `"Search or ask"` on Progress → History; 3-row Recent doses → pushed date-grouped `DoseHistoryView`; editable weigh-ins | Multi-page clinical dashboards |
| **WHOOP / Headspace Ebb** | Assistant only gets top-level chrome when it's a core generative coach | Along's deterministic journal lookup lives cleanly as `"Search or ask"` in History (+ Help in Settings), never pretending to be a free-form LLM coach | Dedicated assistant tab or bottom-of-Home junk-drawer card |
| **Duolingo / Quitter** | Unmistakable first action on landing ("One Screen, One Job"); zero friction to first win | Clean empty states + direct `Log dose` on Today without a blocking 4-step coach-mark overlay | Streak shaming / broken-streak loss aversion |
| **Glapp** | In-use → unopened → used-up inventory hierarchy | Manual Vault ordered Mixed/Open → Not mixed/Sealed → pushed Used up, with editable entries for typo correction | Any vial auto-deduction or reconstitution calculator |

---

## 5. Target Information Architecture (Along v1.0 — 4 Tabs + Profile Avatar)

```
┌─────────────────────────────────────────────────────────────────────────┐
│ Tab 0: Today        Tab 1: Protocol      Tab 2: Progress   Tab 3: Vault │
│ "Log what's due"    "What I follow"      "What I've done"  "What I have"│
├───────────────────  ───────────────────  ────────────────  ─────────────┤
│ Header: [A] Profile Header: [+ Add]      Medals · Share    Header:[+Add]│
│ • Check-in          • Plan calendar      • Recap          • Activity    │
│ • DayStrip rings    • Reminders-off row  • History|Weight* • Vials|BAC* │
│ • Due today (1/3)   • Active peptides      Sites|Notes     • Mixed/Open │
│ • Dose rows [Log]     (schedule, times,  • History:          (editable) │
│ • Inline + Extra      batch expiry)        - Search or ask • Unmixed /  │
│   dose row          • Paused peptides      - Peptide Menu    Sealed     │
│ • 1-line Next dose  • Tap → edit;          - Calendar      • Used up →  │
│   (only when done     long-press Pause     - 3 Recent doses  push view  │
│   or rest day)                               → push all                 │
│ • Pinned medal                                                          │
│   (optional)                                                            │
│                                          • Sites:                       │
│                                            - 3D Body first              │
│                                            - Ranked areas               │
│                                          • Notes:                       │
│                                            - Search + month             │
│                                              groups + [+New]            │
│                                          • Weight:                      │
│                                            - Chart + period             │
│                                            - Editable rows              │
└─────────────────────────────────────────────────────────────────────────┘
  * Weight is available by default. A confirmed goal puts Weight immediately after Recap. Profile can hide tracking without removing entries.
  * Vault segments hidden when Vault is completely empty.
  * Profile opens as a clean NavigationStack sheet from Today's top-right
    monogram avatar (Apple Health style), featuring the identity summary card
    and 4 groups: Account & Membership · Preferences · Your data · Help & Legal.
```

---

### What should Progress open on?

Open Recap first. Show the last seven days of actual entries and the latest check-in. Put Weight next for a personal target, followed by History, Sites and Notes. Otherwise follow Recap with History and then Weight unless explicitly hidden. With no entries, offer a dismissible starting weight prompt. Dismissing the prompt leaves Weight available. Preserve the chosen segment during the session. Keep the calendar, search and dose corrections together in History.

[Glapp](https://apps.apple.com/us/app/glapp-smart-glp-1-tracker/id6756984097) breaks a goal into steps and lets people arrange charts. [MeAgain](https://meagain.com/glp-1-progress-tracker-app) puts personal milestones beside a trend. [Shotsy](https://shotsyapp.com/why-glp-1-users-need-a-new-kind-of-health-tracking-app/) brings recorded weight and shot history into its results. Along uses the goal someone confirmed in guided setup. The bar follows the latest entry. The first quarter, halfway point and finish have dated medals. A reached goal offers a review. A maintenance range counts recorded weigh-ins in that range from a chosen date. Changing weight plans preserves earlier milestones in Plan history and leaves medication schedules alone.

### How visible should rewards be?

Keep Today focused on the next task. Celebrate a newly earned medal briefly, put the full collection behind the medal button in Progress and let someone pin one favourite on Today. A person who checks in once a week can build a useful history without opening the app every day. Count days and weeks with entries, including notes, check-ins and recorded skips. Recognise 3, 10 and 30 different check-in dates, with gaps allowed. Never reward a higher dose count, a dose amount or a weight change.

[Pep AI](https://play.google.com/store/apps/details?id=app.replit.pepai) offers logging badges. [MeAgain](https://apps.apple.com/us/app/meagain-glp-1-tracker-app/id6744178534) combines streaks with daily habit tracking. People describe both [motivation](https://www.reddit.com/r/MeAgain_GLP1/comments/1v910dj/share_your_happy_capy/) and [guilt](https://www.reddit.com/r/MeAgain_GLP1/comments/1u6f9i9/what_daily_habit_is_keeping_your_capy_from_being/) in response to that feedback. [Shotsy reviewers](https://apps.apple.com/us/app/shotsy-glp-1-tracker/id6499510249?platform=iphone&see-all=reviews) also describe motivation from seeing their history in charts. These anecdotes leave the effect on retention open.

In usability sessions, check whether weekly users notice the recognition, can find their history and understand what counts after a break. Watch for anyone feeling pressure to log an extra dose or confusion about whether their entry saved.

---

## 6. Sheet, Keyboard & Safety Standards

- **Unified Sheet Wrapper:** Every modal uses `Daybook.paper` (`.appBackground()`), `.presentationDragIndicator(.visible)`, `.presentationCornerRadius(28)`, and explicit detents (`.large` for editors, `[.medium, .large]` for quick logs/viewers).
- **Dismissal Consistency:**
  - Create/Edit forms: leading **`Cancel`** + sticky bottom **`Save`**, plus `.interactiveDismissDisabled(hasUnsavedChanges)` and root `.alongKeyboardDismiss()` so multiline note fields always have a keyboard `Done` button.
  - Read-only viewers / Settings root: trailing **`Done`**.
- **Destructive Safety:** Every irreversible action (account deletion across ALL auth providers, delete on-device journal with honest copy listing Vault & Notes, clear chat, mark finished, undo logged dose toast/confirm) requires explicit confirmation or immediate undo.
- **Compliance & Neutrality:** No `"Popular"` endorsement label (use `"Commonly tracked"`), no pre-seeded −8% weight loss target, no auto-suggested `+3 months` expiry or discard date, no fabricated 8:00 AM schedules on unscheduled paths, and zero cancer-dictionary links.
