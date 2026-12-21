# Along · onboarding and Sites review

13 December 2026 · Design recommendations for testing. The production flows are unchanged.

[Explore the annotated screens, interactive plan example and Sites comparison](along-screen-review.html)

## The experience to test

The current primary button opens quick setup with up to nine main screens. Guided setup has up to eighteen, including age, weight, target and schedule branches. The example capture uses local storage and unavailable purchases. In a configured build the account and subscription states can differ. A screen count includes selection states in some third-party captures, so it does not measure the number of questions or conversion.

Test **Build my tracking plan** as the main action, with **Quick setup** and **Sign in** always available on Welcome. State up front that continuing after the preview requires membership. Give someone who has already picked a tracker a short path to getting their records in. Keep long setup for people who want the extra personalisation.

### A guided route with a purpose for each screen

| Step | What we ask or show | What it changes |
| --- | --- | --- |
| 1 | Show the Daybook with a real interaction and explain the membership gate | Make the choice of route clear |
| 2 | Are you 18 or older? | Confirm eligibility before collecting personal information |
| 3 | Getting ready, just starting or already tracking? | Let someone defer a schedule, or show the import option for existing records |
| 4 | What would you like to feel more on top of? | Choose the first preview card |
| 5 | What feels hardest to keep track of? | Offer optional choices such as remembering a time, checking in or keeping lots straight |
| 6 | Respond with an example of that task | Show a timestamp, an energy check-in or a lot search. Let the person try it without saving |
| 7 | What do you want to track? | Use only items the person selects. Keep search, custom names and Set up later |
| 8 | How is your current schedule set up? | Show timing controls only when relevant |
| 9 | Which days and times? | Reflect their entries in the same week strip they will see on Today |
| 10 | Would a reminder help? | Preview the notification and ask permission only on an explicit tap |
| 11 | What belongs in your check-in? | Pin the chosen fields. Leave the rest available and optional |
| 12 | Optional starting weight | Use a confirmed value only. Allow skipping |
| 13 | Target, maintenance range or just a record? | Reveal only the relevant controls and never prefill a target |
| 14 | What would you like to notice when you look back? | Let people choose a recap focus, or skip. Drop this question if it duplicates step 4 |
| 15 | Show the first meaningful milestone | A dated entry starts a timeline. Three check-in dates earn a medal, with no reset |
| 16 | Reveal an editable week and personalised Progress and Vault previews | Confirm what is scheduled and what is still blank |
| 17 | Explain where the journal is saved | Preserve answers through sign-in, back and relaunch |
| 18 | Show membership with two relevant benefits | Real prices and billing intervals, renewal, restore, terms, privacy and a route back |

Keep the discovery-source question outside setup. Replace the generic trust and commitment interludes with relevant information next to each decision. Never make a user justify a body goal, invent social proof or show a synthetic loading delay.

### Why the examples matter

- [Duolingo on Mobbin](https://mobbin.com/flows/b0b4f93f-5637-46ec-9d77-49ecda6b991d?tab=screens) · Reviewed the 20 captured frames. The app explains the task first, reflects language and level in later questions, then turns a daily choice into a first-week example. The captured route includes a free option. Its conversion cannot predict Along’s hard-paywall performance.
- [PeptidePal by Blank Labs](https://screensdesign.com/apps/peptidepal-peptide-tracker/) · The 53-frame sequence includes a three-part roadmap, a conversational opening, a goal question and a plan reveal. Several frames are successive lines of the same interaction. Preserve that sense of continuity without requiring a tap for each sentence.
- [Shotsy](https://screensdesign.com/apps/shotsy-glp-1-tracker/) · Product previews before a question about whether someone has started. For Along, give one decision a visible consequence early.
- [MeAgain](https://screensdesign.com/apps/meagain-glp-1-all-in-one-app/) · The recorded flow includes concern and motivation questions before a personal plan. [Another recording](https://shotik.app/teardowns/meagain) counts 26 steps and 13 questions. These are examples of particular versions.
- [Pep AI](https://screensdesign.com/apps/pep-ai-peptide-glp-1-tracker/) · Early authentication, then stage, medication, health and motivation questions. Keep early questions relevant and offer an unsure option.
- [Glowise](https://screensdesign.com/apps/glowise-glp-1-tracker-diary/) · The goal and concern are followed by acknowledgement. Demonstrate exactly what the app can remember in response.
- The five tracker walkthroughs above were assessed using the opening eight public images of each plus published descriptions of the subsequent frames through the paywall. Locked pixels, live experiments and purchase behaviour were not verified.
- Only partial product evidence was available for [PepPal](https://getpeppal.com/), [PepTracker](https://apps.apple.com/bs/app/peptracker-peptide-tracker/id6747189889), [PeptideCalc](https://peptidecalc.io/faq), [Glapp](https://apps.apple.com/us/app/glapp-smart-glp-1-tracker/id6756984097) and [Lilly Health](https://zepbound.lilly.com/support-resources). Glapp’s customisable Progress and PepTracker’s mood and energy tracking are useful product references. Their screen order is unverified. No separate tracker called Peptide Power could be reliably identified.

### Evidence and measurement

Use personal tracking facts such as dates entered, upcoming scheduled days and recorded check-ins. No predicted body weight, guaranteed outcomes or treatment claims. A medicine trial does not test Along. For example, [STEP 1](https://pubmed.ncbi.nlm.nih.gov/33567185/) compared two study groups of adults with overweight or obesity without diabetes over 68 weeks, both with lifestyle support. Its results cannot be used as a forecast for an individual or a claim about app membership.

Test guided-first against quick-first with the same membership offer. Measure paid starts per eligible setup start, first saved personal record, week-two return, refunds and exits by step. Distinguish the effect of showing the paywall from the effect of setup. Keep the live analytics consent boundary and exclude answers, notes, medication and weight. No new tracking was added.

### Motion prototype

| Element | Role | Start | Duration | Motion | Relationship |
| --- | --- | --- | --- | --- | --- |
| Answer row | Feedback | Tap | Immediate | Outline and check | Choice is legible without colour |
| Next question or personalised example | Lead | Continue | 240 ms | Fade and rise 8 pt | Single entrance for the entire panel |
| Progress line | Support | Continue | 240 ms | Update width | Runs alongside the panel |
| Back, Continue and page frame | Static | Always | None | Stay in place | Preserve the touch target |

In the app, carry one element forward at the plan reveal, preferably the calendar the person just edited. Never replay a staged sequence on every back tap. Honour Reduce Motion with direct state changes. Check rapid back and forward taps, an interrupted transition, large text, VoiceOver focus and whether the example remains readable on a small iPhone. Judge the timing on hardware before shipping.

## Sites

Keep the SceneKit model. The current overview has two horizontal chip lists, multiple dark count markers, a three-colour legend and a ranked list below the fold. The most recent date takes extra work to find.

1. **Recent** should be the default. One peptide menu above the map, the last recorded site with its date, one selected marker and a link to the entry. If the latest log has no site, label the older one “Last recorded site” with its actual date. If only an area was recorded, highlight the area without making up a spot.
2. **Frequency** can show the last 30 days using one hue and text counts. Keep the time window visible and explain counts on demand. Drop the hot and cold language. It can be mistaken for a recommendation.
3. Put the three most recent dated entries below the model. A tap focuses that area. Include a list alternative, a clear reset and accessible area names. Leave the dose entry picker independent.

[Shotsy](https://shotsyapp.com/) and [MeAgain](https://meagain.com/providers) both describe a visual map. [PeptidePal](https://play.google.com/store/apps/details?id=com.blanklabs.peptidepal) highlights recent site use. A [community discussion](https://www.reddit.com/r/zepboundRX/comments/1lrgfpu/) illustrates difficulty finding the site control. This is qualitative evidence. Test whether people can find the last recorded site for a particular peptide within five seconds and understand that the map describes their history only.
