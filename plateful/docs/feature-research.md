# Along feature research

1 December 2026 · iPhone · Based on the Vault branch

Home dose logging is the first implementation. The other briefs are research for later decisions. Each experiment uses fictional records in usability sessions. For a live pilot, measure return at the person's next scheduled occasion and at any review they chose. A weekly user can get full value without opening the app every day.

## 1. Home dose logging

**Evidence.** Apple Health distinguishes a scheduled entry marked taken or skipped from an unscheduled log. Apple recommends a 44 × 44 pt hit region for buttons. These are useful interaction precedents. What remains to test is whether the action labels and hierarchy are clear in Along. [Apple Health medication logging](https://support.apple.com/en-gb/guide/iphone/iph811670c81/ios) · [Apple button guidance](https://developer.apple.com/design/human-interface-guidelines/buttons)

**Decision.** Put the day's entries before the aggregate completion card. A labelled action saves today's unlogged scheduled entry. Activating a saved entry opens its editor. Keep a deliberate deletion step, distinct skipped and unrecorded states, and an explicit path for an extra entry.

**Check.** Log one of two entries, return to it, edit or cancel, and relaunch. Verify the correct scheduled slot, original time and saved details. Include two times for the same peptide and a past entry with no record.

## 2. Vault inventory

**Evidence.** PeptidePal advertises vial tracking and alerts. A reviewer expected logging to decrement the balance, and the developer described linked deductions. One review identifies a concrete expectation to test. It gives no estimate of how many people want manual inventory. [PeptidePal release history](https://apps.apple.com/gb/app/peptidepal-peptide-tracker/id6762102880) · [Review and developer response](https://apps.apple.com/us/app/peptidepal-peptide-tracker/id6762102880?see-all=reviews)

**Decision and check.** Link a peptide on Home to its own vials. Label manual quantities **Last recorded** with the date. Ask vial users to predict the balance after logging, then observe whether they voluntarily look it up again. A pen-only participant should be able to finish their routine without opening Vault.

## 3. History, sites and dated observations

**Evidence.** Shotsy puts symptoms and shots on a timeline. Timestamped diary research illustrates that the day a person enters an observation can differ from the day it describes. The study concerned chronic pain. Whether the distinction improves Along's repeat use needs its own test. [Shotsy symptom history](https://shotsyapp.com/glp-1-side-effects-tracker/) · [Electronic and paper diary study](https://pmc.ncbi.nlm.nih.gov/articles/PMC111114/)

**Decision and check.** Extend existing Notes so a person can record a Tuesday observation on Wednesday and find it under Tuesday in History. Retain one editable record across views, allow date-only entries, and let users associate a peptide explicitly. A named list should offer the same site choice as the body map. Test this on a day with no scheduled dose.

## 4. The 90-day plan

**Evidence.** A meta-analysis of 138 randomised studies found that monitoring progress improved goal attainment on average. A review of habit-formation research found widely varying timescales. The evidence supports testing reviews, while the 90-day duration and day-30/60 cadence remain Along hypotheses. [Progress-monitoring meta-analysis](https://doi.org/10.1037/bul0000025) · [Habit-formation review](https://pmc.ncbi.nlm.nih.gov/articles/PMC11641623/)

**Decision and check.** Offer **Plan a review** in Progress. Let the person choose its purpose and date, then bring their actual entries together. Test whether they can find a note and move a review unaided. In a pilot, observe voluntary use when that date arrives. Moving or ending the review window should preserve the medication schedule and recorded history.

## 5. Milestones

**Evidence.** Shotsy's designer reports that people were already taking screenshots to share achievements before a sharing feature was introduced. That is a precedent for observing demand. It does not demonstrate that celebration graphics increase retention in Along. [Shotsy design case study](https://www.augustwanner.com/projects/shotsy.html) · [Apple Reduce Motion criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/reduced-motion-evaluation-criteria/)

**Decision and check.** Acknowledge a meaningful saved action once, such as **Your first review is saved · View my notes**. Support static confirmation and dismissal. Editing, reopening, synchronising, losing weight, logging an injection or passing a date must never award another celebration. Compare ordinary save feedback and optional celebration for clarity and ease of finding the review later.

## 6. Appointment summary

**Evidence.** NHS appointment guidance recommends preparing priority questions and dated symptom details. A Cochrane review found small benefits for question asking and satisfaction from pre-visit interventions. It did not test Along or PDF exports. [NHS appointment preparation](https://www.nhs.uk/nhs-services/gps/what-to-ask-your-doctor/) · [Cochrane review](https://www.cochrane.org/evidence/CD004565_interventions-healthcare-consultations-helping-patients-get-information-they-require)

**Decision and check.** In Progress, select dates and records, put **My questions** first, preview the exact summary, then use the share sheet. Compare the task with the existing readable export in Settings. Verify excluded notes stay private, corrections appear once, units are visible and an empty period is described accurately.

## 7. Ask Along

**Evidence.** A UK survey found that 61% of people aged 55–64 and 46% aged 65+ had tried a chatbot for any purpose. GOV.UK's chat pilot found users valued sources they could check. Neither establishes demand for AI access to a health journal. [King's College London survey, page 9](https://www.kcl.ac.uk/policy-institute/assets/use-of-ai-in-healthcare.pdf#page=9) · [GOV.UK chat pilot](https://insidegovuk.blog.gov.uk/2026/03/16/5-things-we-learned-testing-gov-uk-chat-an-ai-assistant-for-government/)

**Decision and check.** Prototype read-only retrieval of a site, an open bottle or an appointment note. Link each factual answer to its dated record. Use exact lookups, clarify ambiguous peptides and distinguish missing from skipped. Compare with visible native controls on equivalent fictional histories. Count voluntary second use, time, accuracy and incorrect disclosures before funding a hosted assistant.

## 8. Next-dose widget

**Evidence.** Shotsy's release notes describe widget links into its shot editor and a fix for stuck widgets. Apple's WidgetKit timelines and refresh budgets mean an entry can become stale. [Shotsy version history](https://apps.apple.com/us/app/shotsy-glp-1-tracker/id6499510249?platform=ipad) · [Widget refresh behaviour](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)

**Decision and check.** Defer until people repeatedly open Home to check a date. Prototype a read-only glance with a generic label by default. A tap resolves the current slot inside the app. Test edits, sign-out and repeated taps, particularly when two times are scheduled for one peptide. Stale content should never create a dose record.

## 9. Accessible controls across the features

**Evidence.** Apple provides task-based VoiceOver evaluation criteria. W3C recommends involving people with a range of disabilities in evaluating accessibility. Recruiting people over 50 and recruiting regular assistive-technology users answer different questions. [Apple VoiceOver evaluation](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/voiceover-evaluation-criteria/) · [W3C guidance on involving users](https://www.w3.org/WAI/test-evaluate/involving-users/)

**Decision and check.** Test two same-peptide entries on Home, a dated balance in Vault and a site lookup in Progress at the largest Dynamic Type setting and with VoiceOver. Record wrong selections, clipped controls, focus loss and whether people can retrieve what they saved. Include ages 50–64 and 65+ and people who already use large type or VoiceOver.
