import Foundation

@main struct CoreTests {
    @MainActor private static func checkInsights(in directory: URL, expect: (Bool, String) -> Void) throws {
        let store = JournalStore(directory: directory, arguments: [], clearCredentials: {})
        let today = store.todayKey
        func day(_ offset: Int) -> String { ProtocolSchedule.key(today, adding: offset)! }
        func reading(_ offset: Int, _ kg: Double) -> WeightEntry {
            WeightEntry(date: DayIdentity.date(for: day(offset))!, kilograms: kg, dateKey: day(offset))
        }

        let partial = FeelingEntry(dayKey: day(-1), ratings: ["Energy": 4])
        expect(store.saveFeeling(partial) && store.newMedals.map(\.id) == ["days1"], "A first check-in earns a journal day")
        let saved = store.journal.orderedFeelings[0]
        expect(saved.ratings["Mood"] == nil && saved.symptoms["Nausea"] == nil && !saved.symptomFree
               && saved.summary == "Energy 4/5", "Unanswered fields are neither zeros nor symptom-free reports")
        var edited = partial
        edited.symptoms = ["Nausea": 1, "Backache": 3]
        edited.note = "Afternoon"
        expect(store.saveFeeling(edited) && store.journal.feelings == [edited] && store.newMedals.isEmpty,
               "Editing the same day replaces its record without earning a second medal")
        expect(edited.summary == "Energy 4/5 · Backache · Severe · Nausea · Mild · Afternoon",
               "Each symptom has its own severity and deterministic summary")
        let free = FeelingEntry(dayKey: day(-3), symptomFree: true)
        let middle = FeelingEntry(dayKey: day(-2), ratings: ["Mood": 5, "Sleep quality": 1])
        expect(store.saveFeeling(free) && free.summary == "No symptoms", "An explicit symptom-free day is a complete answer")
        expect(store.saveNote(JournalNote(dateKey: free.dayKey, text: "Rest day"))
               && !store.medals.earned.contains { $0.id == "days3" }, "A note and check-in on the same day count once")
        expect(store.saveFeeling(middle) && store.journal.orderedFeelings == [edited, middle, free],
               "Backdated entries sort by civil date")
        expect(Set(store.newMedals.map(\.id)) == ["days3", "feeling3"]
               && store.newMedals.allSatisfy { $0.earnedKey == edited.dayKey }, "Backfill dates awards at the actual crossing")
        expect(store.removeFeeling(middle.dayKey) && store.journal.orderedFeelings == [edited, free]
               && !store.medals.earned.contains { $0.id == "feeling3" }, "Removing a check-in updates milestone counts")
        var history = Journal()
        history.feelings = (1...30).map { FeelingEntry(dayKey: day(-$0), symptomFree: true) }
        expect(Set(JournalMedals(history).earned.filter { $0.series == .wellbeing }.map(\.id)) == ["feeling3", "feeling10", "feeling30"],
               "Check-in milestones cover three, ten and thirty different days")
        history.hasSampleData = true
        expect(!JournalMedals(history).items.contains { $0.series == .wellbeing }, "Examples contribute no personal check-in awards")
        let invalid: [FeelingEntry] = [
            .init(dayKey: today, note: "Only a note"), .init(dayKey: day(1), symptomFree: true),
            .init(dayKey: "2025-02-30", symptomFree: true), .init(dayKey: today, ratings: ["Mood": 0]),
            .init(dayKey: today, ratings: ["Energy": 6]), .init(dayKey: today, ratings: ["Other": 3]),
            .init(dayKey: today, symptoms: ["Pain": 1, "pain": 3]), .init(dayKey: today, symptoms: [" ": 1]),
            .init(dayKey: today, symptoms: ["Pain": 4]), .init(dayKey: today, symptoms: ["Pain": 0]),
            .init(dayKey: today, symptoms: ["Pain": 1], symptomFree: true),
            .init(dayKey: today, symptomFree: true, note: String(repeating: "a", count: 301))
        ]
        for entry in invalid {
            expect(!store.saveFeeling(entry) && store.journal.orderedFeelings == [edited, free],
                   "Reject invalid check-in without overwriting history: \(entry)")
        }
        store.error = nil

        var legacy = reading(-10, 78)
        legacy.dateKey = nil
        store.journal.weights = [legacy]
        let earlier = reading(-6, 86)
        var later = reading(-6, 85)
        later.date.addTimeInterval(60)
        later.fromHealth = true
        later.dateKey = day(-9)
        var sample = reading(-7, 81)
        sample.isSample = true
        let conflicting = reading(-5, 79)
        let future = WeightEntry(date: Date.now.addingTimeInterval(3600), kilograms: 81)
        let batch = [later, earlier, conflicting, future, sample, reading(-10, 79), reading(-8, .nan), reading(-9, 0)]
        let preview = WeightImport.candidates(batch, journal: store.journal)
        expect(preview.map(\.id) == [conflicting.id, later.id] && preview.last?.dateKey == day(-6),
               "Health uses latest valid local readings and excludes legacy days, samples and future measurements")
        var duplicateID = reading(-7, 82)
        duplicateID.id = later.id
        var reused = reading(-8, 83)
        reused.id = legacy.id
        expect(WeightImport.candidates([later, duplicateID, reused], journal: store.journal) == [preview[1]],
               "Health imports cannot duplicate IDs within a preview or reuse an existing ID")
        let manual = reading(-5, 80)
        store.journal.weights.append(manual)
        expect(store.importHealthWeights(preview) && store.journal.weights.count == 3 && store.journal.weights.contains(manual)
               && store.journal.weights.last?.fromHealth == true && store.journal.showWeight,
               "Confirmation rechecks manual entries added after preview and preserves Health provenance")
        expect(!store.importHealthWeights(batch) && store.journal.weights.count == 3 && store.newMedals.isEmpty,
               "Import is repeatable without duplication or backfill celebrations")
        store.error = nil
        store.journal.weights.append(reading(-4, 84))
        store.journal.setupProfile = { var draft = SetupDraft.example(at: .paywall); draft.usesMetric = true; draft.weightKg = 88.4; draft.targetKg = 80; draft.hasChosenTarget = true; return draft }() // A profile from before weight left setup.
        let profile = store.journal.setupProfile
        let peptide = TrackedPeptide(name: "Example", schedule: .daily(at: DoseTime(hour: 8, minute: 0)), startKey: day(-10))
        expect(store.savePeptide(peptide), "Save a protocol before changing goals")
        let schedule = store.journal.protocolPeptides
        let weights = store.journal.weights
        let target = WeightPlan(startKey: day(-7), kind: .target, baseline: 90, target: 80)
        expect(store.startPlan(target) && store.journal.activePlan == target, "An explicit phase supersedes setup")
        let progress = store.medals.weightGoal
        expect(progress?.firstKey(at: 50) == day(-6) && progress?.firstKey(at: 100) == day(-5)
               && progress?.bestPercent == 100 && progress?.current == 0.6, "Goal medals ignore earlier phases and retain first crossings")
        expect(store.journal.readings(since: day(-6), through: day(-5)).map(\.kilograms) == [85, 80],
               "A bounded phase includes both endpoints in chronological order")
        expect(store.pinMedal("goal100"), "A completed goal may be pinned")
        let range = WeightPlan(startKey: day(-3), kind: .range, lower: 78, upper: 82)
        expect(store.startPlan(range) && store.journal.activePlan == range && store.medals.weightGoal == nil
               && store.journal.pinnedMedalID == nil, "Maintenance retires the previous target and its pinned award")
        let tracking = WeightPlan(startKey: day(-2), kind: .journal)
        expect(store.pinMedal("days1") && store.startPlan(tracking) && store.medals.weightGoal == nil
               && store.journal.pinnedMedalID == "days1", "Tracking without a goal preserves unrelated awards")
        for plan in [tracking, WeightPlan(startKey: day(-4), kind: .journal), WeightPlan(startKey: day(1), kind: .journal),
                     WeightPlan(startKey: today, kind: .range, lower: 80, upper: 80),
                     WeightPlan(startKey: today, kind: .target, baseline: 80, target: 80.2),
                     WeightPlan(startKey: today, kind: .journal, target: 80)] {
            expect(!store.startPlan(plan) && store.journal.activePlan == tracking, "Invalid phase leaves current goal intact")
        }
        store.error = nil
        let next = WeightPlan(startKey: day(-1), kind: .target, baseline: 84, target: 86)
        expect(store.startPlan(next) && store.medals.weightGoal?.bestPercent == 0
               && store.journal.weightPlans == [target, range, tracking, next], "A new target starts fresh and preserves phase history")
        expect(store.journal.setupProfile == profile && store.journal.weights == weights && store.journal.protocolPeptides == schedule,
               "Goal changes preserve onboarding, weigh-ins and protocol")
        let reloaded = JournalStore(directory: directory, arguments: [], clearCredentials: {})
        expect(reloaded.journal.weightPlans == store.journal.weightPlans && reloaded.journal.orderedFeelings == [edited, free],
               "Check-ins and goal phases survive relaunch")
        let data = try JournalBackup.make(from: store.journal).encoded()
        let restored = try JournalBackup.decode(data).restoring(into: Journal())
        expect(restored.weightPlans == store.journal.weightPlans && restored.activePlan == next && restored.setupProfile == profile
               && restored.orderedFeelings == [edited, free] && restored.weights.contains { $0.fromHealth == true },
               "Backup preserves check-ins, phases, original setup and Health origin")
        func reject(_ key: String, _ reason: String, _ mutate: (inout [[String: Any]]) -> Void) throws {
            var envelope = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var content = envelope["content"] as! [String: Any]
            var records = content[key] as! [[String: Any]]
            mutate(&records)
            content[key] = records
            envelope["content"] = content
            let malformed = try JSONSerialization.data(withJSONObject: envelope)
            do {
                _ = try JournalBackup.decode(malformed)
                expect(false, reason)
            } catch { expect(true, reason) }
        }
        try reject("feelings", "Reject duplicate check-in dates") { $0.append($0[0]) }
        try reject("feelings", "Reject invalid symptom severity") { $0[0]["symptoms"] = ["Pain": 4] }
        try reject("feelings", "Reject unknown check-in fields") { $0[0]["unexpected"] = true }
        try reject("weightPlans", "Reject duplicate phase IDs") { $0.append($0.last!) }
        try reject("weightPlans", "Reject reversed phase chronology") { $0.reverse() }
        try reject("weightPlans", "Reject inverted maintenance bounds") { $0[1]["lower"] = 85 }
        store.journal.hasSampleData = true
        expect(store.journal.activePlan == nil && store.medals.weightGoal == nil
               && !store.startPlan(WeightPlan(startKey: today, kind: .journal)) && !store.importHealthWeights([reading(-1, 82)]),
               "Sample mode hides personal goals and blocks plan changes and Health imports")
    }

    @MainActor static func main() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = ISO8601DateFormatter().date(from: "2026-11-01T12:00:00Z")!
        var checks = 0
        func expect(_ condition: Bool, _ name: String) { precondition(condition, name); checks += 1 }
        for (firstWeekday, firstKey) in [(1, "2026-11-01"), (2, "2026-10-26")] {
            var gridCalendar = calendar
            gridCalendar.firstWeekday = firstWeekday
            let grid = DayIdentity.monthGrid(containing: now, calendar: gridCalendar)
            expect(grid.first == firstKey && grid.last == "2026-11-30", "Calendar cells start under the locale’s first weekday")
            expect(DayIdentity.weekdays(in: gridCalendar).first == firstWeekday, "Week headings and dates agree")
        }
        var journal = Journal()
        let first = CheckIn(day: now, mood: .steady, appetite: .comfortable, routines: [.nutrition], note: "Original")
        journal.save(first, calendar: calendar)
        journal.save(CheckIn(day: now.addingTimeInterval(3600), mood: .tough, appetite: .low, routines: [], note: "Edited"), calendar: calendar)
        expect(journal.checkIns.count == 1, "A day must not award duplicate check-ins")
        expect(journal.checkIns[0].id == first.id, "Edits preserve identity")
        expect(journal.checkIns[0].note == "Edited" && journal.checkIns[0].routines.isEmpty, "Editing can clear previous routines")
        for offset in [-7, -6, -1, 1] { journal.save(CheckIn(day: calendar.date(byAdding: .day, value: offset, to: now)!, mood: .steady, appetite: .comfortable, routines: [], note: ""), calendar: calendar) }
        expect(journal.week(ending: now, calendar: calendar).count == 3, "Week includes six prior days and today, excludes previous week and future")
        expect(!JournalValidation.checkIn(note: "", day: now.addingTimeInterval(86400), now: now, calendar: calendar), "Future check-ins are rejected")
        expect(!JournalValidation.checkIn(note: String(repeating: "a", count: 501), day: now, now: now), "Oversized journal note rejected")
        expect(JournalValidation.checkIn(note: "", day: now, now: now), "Notes and routines can be skipped")
        expect(abs(WeightUnit.lb.kilograms(WeightUnit.lb.display(94.2)) - 94.2) < 0.000001, "Units round trip without stored-data drift")
        expect(!JournalValidation.weight(.nan) && !JournalValidation.weight(.infinity) && !JournalValidation.weight(-2), "Invalid numeric weights rejected")
        expect(JournalValidation.weight(80.5), "Valid weight accepted")
        let weight = WeightEntry(date: now, kilograms: 81)
        journal.save(weight, calendar: calendar); journal.save(WeightEntry(date: now, kilograms: 80), calendar: calendar)
        expect(journal.weights.count == 1 && journal.weights[0].id == weight.id && journal.weights[0].kilograms == 80, "Daily weight upsert is stable")
        expect(!journal.canUse(.scarf), "Weight changes do not unlock rewards")
        journal.unlockedAccessories.insert(.scarf); journal.checkIns.removeAll()
        expect(journal.canUse(.scarf), "Deleting entries never takes away an earned keepsake")
        expect(!JournalValidation.milestone(title: "   ", note: ""), "Blank milestone rejected")
        expect(!JournalValidation.milestone(title: "A day", note: String(repeating: "x", count: 301)), "Oversized milestone note rejected")
        let sample = Journal.sample(now: now, calendar: calendar)
        expect(sample.hasSampleData && sample.checkIns.count == 8 && sample.milestones.count == 3, "Sample history is clearly identified")
        expect(sample.week(ending: now, calendar: calendar).count == 4, "Sample weekly recap counts actual records")
        let thisWeek = WeekSummary(journal: sample, ending: now, calendar: calendar)
        let previousWeek = WeekSummary(journal: sample, ending: now.addingTimeInterval(-7 * 86400), calendar: calendar)
        expect(thisWeek.recordedDays == 4 && previousWeek.recordedDays == 4, "Weekly history counts each selected seven-day period")
        expect(Set(thisWeek.checkIns.map(\.id)).isDisjoint(with: Set(previousWeek.checkIns.map(\.id))), "Adjacent weekly reflections do not repeat boundary records")
        expect(thisWeek.milestones.count == 2 && previousWeek.milestones.count == 1, "Each reflection keeps its own milestone dates")
        expect(sample.checkIns.allSatisfy { !calendar.isDate($0.day, inSameDayAs: now) }, "Demo begins with today available for user's first action")
        expect(sample.checkIns.allSatisfy(\.isSample) && sample.milestones.allSatisfy(\.isSample) && sample.weights.allSatisfy(\.isSample), "Sample provenance survives mixed user/demo history")
        var datedStock = sample
        expect(!datedStock.batchExpiryReminderSources.contains(where: \.isVaultDate), "Samples never create discard alerts")
        datedStock.vaultVials?[0].isSample = false
        datedStock.bacWaterBottles?[0].isSample = false
        datedStock.bacWaterBottles?[0].discardByKey = sample.vault[0].discardByKey
        let dates = datedStock.batchExpiryReminderSources.filter(\.isVaultDate)
        expect(dates.count == 1 && dates.first?.expiryKey == sample.vault[0].discardByKey && dates.first?.name == "Vials", "One private alert per saved date")
        datedStock.vaultVials?[0].state = .finished
        datedStock.bacWaterBottles?[0].state = .finished
        expect(!datedStock.batchExpiryReminderSources.contains(where: \.isVaultDate), "Finishing removes the last alert source")
        var editedSample = sample
        editedSample.save(CheckIn(day: sample.checkIns[0].day, mood: .bright, appetite: .hungry, routines: [], note: "Updated"), calendar: calendar)
        expect(editedSample.checkIns[0].isSample, "Editing a fictional example doesn't silently turn it into genuine history")
        let data = try JSONEncoder().encode(sample)
        expect(try JSONDecoder().decode(Journal.self, from: data) == sample, "Journal survives persistence round trip")

        let legacy = try JSONDecoder().decode(Journal.self, from: data)
        expect(legacy.onboardingPreferences == nil && legacy.isDesignPreview == nil, "Legacy journals decode without the optional onboarding fields")
        expect(OnboardingDraft.totalSteps == 26 && OnboardingPlan.allCases.map(\.rawValue) == ["annual", "monthly"], "Setup has 26 screens and only direct paid plan choices")
        var draft = OnboardingDraft()
        expect(draft.step == 0 && draft.frequency == "Flexible" && draft.reminder == "Off" && draft.displayCompanionName == "Pip", "Optional routine and reminder defaults are usable")
        expect(!draft.canContinue(at: -1) && !draft.canContinue(at: 26), "Step validation rejects out-of-range indices")
        expect(!draft.canContinue(at: 2) && !draft.canContinue(at: 4) && !draft.canContinue(at: 5), "Required journey choices cannot be skipped accidentally")
        expect(!draft.canContinue(at: 7), "Progress preview needs at least one chosen area")
        draft.progressAreas = ["Energy", "Comfort", "Confidence", "Strength"]
        expect(!draft.canContinue(at: 7), "At most three progress areas are allowed")
        draft.routines = Set(Routine.allCases)
        expect(!draft.canContinue(at: 12), "At most two optional routines are allowed")
        draft.routines = []
        expect(draft.canContinue(at: 12), "Choosing no routine remains valid")
        draft.routineNames = ["movement": ""]
        expect(!draft.canContinue(at: 13) && draft.isValidForPersistence == false, "Empty wording cannot advance while another oversized choice still invalidates this draft")
        draft.progressAreas = ["Energy"]
        expect(draft.isValidForPersistence, "An in-progress empty routine label can still be resumed")
        draft.routineNames = ["unknown": "My routine"]
        expect(!draft.canContinue(at: 13), "Routine names must use actual routine keys")
        draft.routineNames = [:]
        draft.companionName = "   "
        expect(draft.displayCompanionName == "Pip" && draft.canContinue(at: 19), "A blank optional companion name uses Pip")
        draft.name = String(repeating: "x", count: 31)
        expect(!draft.canContinue(at: 1), "Preferred name has a bounded length")
        draft.name = ""
        draft.showWeight = true
        expect(draft.baselineKilograms == nil && draft.canContinue(at: 10), "Opting into weight never forces a first measurement")
        for text in ["nan", "inf", "-1", "0", "1,234.5", "80kg", "8e1", "501"] {
            draft.weightValue = text
            expect(draft.baselineKilograms == nil && !draft.canContinue(at: 10), "Invalid baseline weight rejected: \(text)")
        }
        draft.weightValue = "80,5"
        expect(draft.baselineKilograms == 80.5, "A decimal comma is supported without ambiguous grouping")
        draft.weightUnit = .lb; draft.weightValue = "176.369809748"
        expect(abs((draft.baselineKilograms ?? 0) - 80) < 0.000001, "Optional pounds are stored as kilograms")
        draft.hasStartDate = true; draft.startDate = Calendar.current.startOfDay(for: .now).addingTimeInterval(172800)
        expect(!draft.canContinue(at: 3), "Selected treatment start date cannot be in the future")
        draft.hasStartDate = false
        expect(draft.canContinue(at: 3), "Unknown start date is valid without inventing treatment context")
        draft.mood = .steady
        expect(!draft.canContinue(at: 20), "Mood alone does not complete the real first check-in")
        draft.appetite = .comfortable
        expect(draft.canContinue(at: 20), "Mood and appetite complete the required first check-in")
        draft.note = String(repeating: "x", count: 501)
        expect(!draft.canContinue(at: 21), "First moment shares the 500-character journal limit")
        expect(try JSONDecoder().decode(OnboardingDraft.self, from: JSONEncoder().encode(draft)) == draft, "Draft contract is Codable and Equatable")

        func readyDraft() -> OnboardingDraft {
            var value = OnboardingDraft()
            value.name = "Ada"; value.stage = "Recently started"; value.priority = "Keep a clear record"
            value.obstacle = "Remembering details"; value.progressAreas = ["Energy", "Confidence"]
            value.routines = [.movement]; value.routineNames = ["movement": "A walk when it suits me"]
            value.mood = .steady; value.appetite = .comfortable; value.note = "A real first moment."
            value.step = 22; value.accessory = .flower
            return value
        }
        let testRoot = FileManager.default.temporaryDirectory.appendingPathComponent("along-onboarding-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: testRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: testRoot) }
        let storeDirectory = testRoot.appendingPathComponent("round-trip", isDirectory: true)
        let store = JournalStore(directory: storeDirectory, arguments: [], clearCredentials: {})
        store.onboardingDraft = readyDraft()
        expect(store.onboardingEntry == nil, "Draft-only examples are not presented as persisted journal entries")
        store.onboardingDraft.step = 4
        store.onboardingDraft.name = "Ada B"
        let resumed = JournalStore(directory: storeDirectory, arguments: [], clearCredentials: {})
        expect(resumed.onboardingDraft == store.onboardingDraft && resumed.onboardingDraft.step == 4, "Back navigation and answer edits autosave and resume exactly")
        resumed.onboardingDraft.step = 22
        let entryTime = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        expect(resumed.saveOnboardingEntry(now: entryTime), "First real entry persists")
        expect(resumed.journal.checkIns.count == 1 && !resumed.journal.checkIns[0].isSample && !resumed.journal.hasOnboarded, "Saving a first entry does not grant app access or create sample history")
        expect(resumed.onboardingEntry == resumed.journal.checkIns[0], "The onboarding card can read the actual persisted check-in")
        expect(resumed.journal.checkIns[0].routines.isEmpty, "Choosing future routines does not claim they were already completed")
        expect(resumed.journal.weights.isEmpty && resumed.journal.onboardingPreferences != nil, "An omitted baseline creates no fabricated weight")
        expect(resumed.journal.canUse(.flower), "The chosen starter accessory is actually available")
        let firstEntryID = resumed.journal.checkIns[0].id
        let originalEntryDay = resumed.journal.checkIns[0].day
        resumed.onboardingDraft.showWeight = true; resumed.onboardingDraft.weightValue = "80.5"
        expect(resumed.saveOnboardingEntry(now: entryTime), "An optional baseline can be added when going back")
        let firstWeightID = resumed.journal.weights[0].id
        let nextDayStore = JournalStore(directory: storeDirectory, arguments: [], clearCredentials: {})
        nextDayStore.onboardingDraft.note = "Added a little more."
        nextDayStore.onboardingDraft.weightValue = "80.2"
        expect(nextDayStore.saveOnboardingEntry(now: entryTime.addingTimeInterval(86400)), "A resumed first entry can be edited after midnight")
        expect(nextDayStore.journal.checkIns.count == 1 && nextDayStore.journal.checkIns[0].id == firstEntryID && nextDayStore.journal.checkIns[0].day == originalEntryDay, "Repeated entry saves preserve both identity and original date")
        expect(nextDayStore.onboardingEntry?.id == firstEntryID && nextDayStore.onboardingEntry?.day == originalEntryDay && nextDayStore.onboardingEntry?.note == "Added a little more.", "Resumed cards receive the saved entry and its original date instead of today's draft label")
        expect(nextDayStore.journal.weights.count == 1 && nextDayStore.journal.weights[0].id == firstWeightID && nextDayStore.journal.weights[0].kilograms == 80.2, "Baseline edits are idempotent")
        nextDayStore.onboardingDraft.showWeight = false
        expect(nextDayStore.saveOnboardingEntry(now: entryTime.addingTimeInterval(86400)) && nextDayStore.journal.weights.isEmpty, "Skipping removes only the baseline created by this setup")
        #if DEBUG
        expect(nextDayStore.finishOnboardingPreview() && nextDayStore.journal.hasOnboarded && nextDayStore.journal.isDesignPreview == true, "Development access is explicitly marked as a design preview")
        #else
        expect(!nextDayStore.finishOnboardingPreview() && !nextDayStore.journal.hasOnboarded, "Release builds cannot open a design-preview access bypass")
        #endif
        let beforeReview = nextDayStore.journal
        nextDayStore.resetOnboarding()
        expect(!nextDayStore.journal.hasOnboarded && nextDayStore.onboardingDraft.step == 0 && nextDayStore.journal.checkIns == beforeReview.checkIns, "Reviewing setup keeps the existing journal records")
        nextDayStore.clearJournal()
        expect(nextDayStore.journal.checkIns.isEmpty && !FileManager.default.fileExists(atPath: storeDirectory.appendingPathComponent("onboarding-draft-v1.json").path), "Explicitly clearing local data also removes the setup draft")

        let legacyDirectory = testRoot.appendingPathComponent("legacy", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDirectory, withIntermediateDirectories: true)
        var existing = Journal()
        existing.hasOnboarded = true
        existing.save(CheckIn(day: entryTime, mood: .bright, appetite: .hungry, routines: [.nutrition], note: "Do not overwrite this recorded day."))
        existing.save(WeightEntry(date: entryTime, kilograms: 91))
        existing.milestones = [Milestone(date: entryTime, title: "My existing moment", note: "Keep it", kind: .other)]
        let journalURL = legacyDirectory.appendingPathComponent("journal-v1.json")
        try JSONEncoder().encode(existing).write(to: journalURL)
        existing.normalizeDayKeys() // Loading stamps legacy milestones without changing their content.
        let existingStore = JournalStore(directory: legacyDirectory, arguments: [], clearCredentials: {})
        existingStore.onboardingDraft = readyDraft()
        existingStore.onboardingDraft.showWeight = true; existingStore.onboardingDraft.weightValue = "75"
        expect(existingStore.saveOnboardingEntry(now: entryTime), "A legacy journal can acquire optional onboarding preferences")
        expect(existingStore.journal.checkIns == existing.checkIns && existingStore.journal.weights == existing.weights && existingStore.journal.milestones == existing.milestones, "Setup never overwrites unrelated existing history or same-day measurements")
        expect(existingStore.onboardingEntry == existing.checkIns[0], "When an existing day is preserved, the card gets that actual record rather than unsaved draft answers")
        let savedJournal = try Data(contentsOf: journalURL)
        let corruptDraftURL = legacyDirectory.appendingPathComponent("onboarding-draft-v1.json")
        try Data("{broken draft".utf8).write(to: corruptDraftURL)
        let protected = JournalStore(directory: legacyDirectory, arguments: [], clearCredentials: {})
        expect(protected.journal.checkIns == existing.checkIns && protected.error != nil, "A malformed draft does not prevent loading the journal")
        protected.onboardingDraft = readyDraft()
        let refusedCorruptDraft = !protected.saveOnboardingEntry(now: entryTime)
        let unchangedJournalData = try Data(contentsOf: journalURL)
        expect(refusedCorruptDraft && unchangedJournalData == savedJournal, "Unreadable draft state cannot silently overwrite a healthy journal")
        protected.resetOnboarding()
        expect(protected.journal.checkIns == existing.checkIns && protected.saveOnboardingDraft(), "Explicitly restarting setup recovers the draft while preserving journal records")
        #if DEBUG
        for flag in ["--ui-testing", "--onboarding-step", "--review-onboarding"] {
            var credentialClears = 0
            let directory = testRoot.appendingPathComponent("credential-isolation-\(flag)", isDirectory: true)
            let reviewStore = JournalStore(directory: directory, arguments: [flag, "0", "--reset-demo"], clearCredentials: { credentialClears += 1 })
            expect(credentialClears == 0, "\(flag) startup reset does not clear the normal keychain session")
            reviewStore.clearJournal()
            expect(credentialClears == 0, "\(flag) explicit review-data deletion remains isolated from the normal keychain")
        }
        #endif
        var ordinaryCredentialClears = 0
        let ordinaryStore = JournalStore(directory: testRoot.appendingPathComponent("ordinary-clear", isDirectory: true), arguments: [], clearCredentials: { ordinaryCredentialClears += 1 })
        expect(ordinaryCredentialClears == 0, "Opening a normal journal does not clear credentials")
        ordinaryStore.clearJournal()
        expect(ordinaryCredentialClears == 1, "Explicitly deleting normal local data still clears its own credentials once")
        let petDirectory = testRoot.appendingPathComponent("pet-stories", isDirectory: true)
        let petStore = JournalStore(directory: petDirectory, arguments: [], clearCredentials: {})
        let beforePetStory = petStore.journal
        expect(legacy.companionDiscoveries == nil, "Old journals decode without pet discoveries")
        expect(!petStore.rememberPipStory(PipStory.all[0], choice: "invalid"), "Unknown story choices are rejected")
        expect(petStore.rememberPipStory(PipStory.all[0], choice: "rain"), "A chosen fictional discovery persists")
        let petReload = JournalStore(directory: petDirectory, arguments: [], clearCredentials: {})
        expect(petReload.journal.companionDiscoveries?["window"] == "rain", "Pet discovery survives store restart")
        expect(petReload.journal.checkIns == beforePetStory.checkIns && petReload.journal.weights == beforePetStory.weights && petReload.journal.unlockedAccessories == beforePetStory.unlockedAccessories && !petReload.journal.hasOnboarded, "Pet stories do not fabricate records, unlock keepsakes or bypass membership")
        expect(petReload.rememberPipStory(PipStory.all[0], choice: "birds") && petReload.journal.companionDiscoveries?.count == 1, "Revisiting a story replaces its choice without duplicate progress")
        expect(petReload.exportText.contains("Fictional companion discovery · Birdsong"), "Export distinguishes fictional pet discoveries")
        petReload.clearJournal()
        expect(petReload.journal.companionDiscoveries == nil, "Deleting local data removes pet memories too")

        var progression = Journal.sample(now: now, calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 0 && !progression.canUse(.scarf), "Fictional samples cannot earn days or keep demo-only cosmetic unlocks")
        expect(!progression.canRead(PipStory.all[1]) && progression.canRead(PipStory.all[0]), "A starter story is available; later stories need actual progress")
        let realDay = CheckIn(day: now, mood: .tough, appetite: .hungry, routines: [], note: "")
        progression.save(realDay, calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 1 && progression.availableRewards == [.notebook], "A real first day earns the notebook regardless of mood or appetite")
        progression.save(CheckIn(day: now, mood: .bright, appetite: .low, routines: [], note: "Edit"), calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 1, "Repeated saves do not award another day")
        progression.toggleRoutine(.movement, on: now, calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 1, "A routine and a check-in on one date count once")
        progression.toggleRoutine(.reflection, on: calendar.date(byAdding: .day, value: -2, to: now)!, calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 2 && progression.checkIns.count == 9, "A separate routine day earns progress without inventing a mood or appetite")
        progression.checkIns.removeAll()
        progression.routineDays = []
        progression.reconcileProgress(now: now.addingTimeInterval(86400 * 30))
        expect(progression.recordedDayCount == 2, "Deleting history or time away never removes earned days")
        progression.save(realDay, calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 2, "Deleting and readding the same day cannot farm progress")
        progression.save(CheckIn(day: now.addingTimeInterval(172800), mood: .steady, appetite: .comfortable, routines: [], note: "Future"), calendar: calendar)
        progression.reconcileProgress(now: now)
        expect(progression.recordedDayCount == 2, "A day beyond the latest possible civil date cannot earn progress")
        var travel = PipProgress(timeZoneID: "Pacific/Kiritimati")
        travel.credit(id: realDay.id, day: now, now: now)
        travel.timeZoneID = "America/Los_Angeles"
        travel.credit(id: realDay.id, day: now, now: now)
        expect(travel.recordedDays.count == 1, "A previously credited record cannot gain a second day after a timezone change")
        let progressStore = JournalStore(directory: testRoot.appendingPathComponent("progress"), arguments: [], clearCredentials: {})
        expect(progressStore.toggleRoutine(.nutrition), "A chosen routine records without opening a check-in")
        expect(progressStore.journal.checkIns.isEmpty && progressStore.journal.recordedRoutines(on: .now) == [.nutrition], "Quick routine logging never invents feelings")
        expect(progressStore.claimReward(.notebook), "An earned keepsake can be claimed")
        expect(!progressStore.claimReward(.notebook) && !progressStore.claimReward(.lantern), "Claiming is idempotent and locked rewards cannot be claimed")
        expect(progressStore.toggleRoutine(.nutrition) && progressStore.journal.recordedRoutines(on: .now).isEmpty && progressStore.journal.roomRewards.contains(.notebook), "Undoing a routine keeps permanent earned rewards")
        let progressReload = JournalStore(directory: testRoot.appendingPathComponent("progress"), arguments: [], clearCredentials: {})
        expect(progressReload.journal.roomRewards.contains(.notebook) && progressReload.journal.recordedDayCount == 1, "Claimed rewards and earned day ledger survive relaunch")
        let failureDirectory = testRoot.appendingPathComponent("failed-writes")
        let failureStore = JournalStore(directory: failureDirectory, arguments: [], clearCredentials: {})
        let failureURL = failureDirectory.appendingPathComponent("journal-v1.json")
        try FileManager.default.removeItem(at: failureURL)
        try FileManager.default.createDirectory(at: failureURL, withIntermediateDirectories: false)
        let beforeFailure = failureStore.journal
        expect(!failureStore.saveCheckIn(day: .now, mood: .steady, appetite: .comfortable, routines: [], note: "Unwritten"), "A failed disk write reports failure")
        expect(failureStore.journal == beforeFailure, "Failed saving cannot publish a phantom entry or reward in memory")
        expect(!failureStore.toggleRoutine(.movement) && failureStore.journal == beforeFailure, "Failed quick logging keeps both UI state and ledger unchanged")
        expect(!failureStore.clearJournal() && failureStore.journal == beforeFailure, "A failed reset cannot claim data was cleared")
        let restoreDirectory = testRoot.appendingPathComponent("restore-boundary")
        let restoreStore = JournalStore(directory: restoreDirectory, arguments: [], clearCredentials: {})
        restoreStore.onboardingDraft = readyDraft()
        expect(restoreStore.saveOnboardingEntry(now: entryTime), "Restore fixture has an owned setup entry")
        let staleDraft = try Data(contentsOf: restoreDirectory.appendingPathComponent("onboarding-draft-v1.json"))
        var replacement = Journal()
        replacement.hasOnboarded = true; replacement.isDesignPreview = true
        replacement.name = "Restored"
        replacement.save(CheckIn(day: entryTime, mood: .bright, appetite: .comfortable, routines: [], note: "Restored record"))
        expect(restoreStore.restoreJournal(replacement), "Restored journal persists atomically")
        expect(!restoreStore.journal.hasOnboarded && restoreStore.journal.isDesignPreview != true, "Restore preserves local access flags even if the supplied journal tries to grant access")
        try staleDraft.write(to: restoreDirectory.appendingPathComponent("onboarding-draft-v1.json"))
        let restoredReload = JournalStore(directory: restoreDirectory, arguments: [], clearCredentials: {})
        expect(restoredReload.onboardingEntry == nil && restoredReload.onboardingDraft.step == 0, "A stale setup file cannot reclaim ownership after an interrupted restore")
        expect(restoredReload.journal.checkIns.first?.note == "Restored record", "Restored history survives stale draft recovery")
        expect(restoredReload.onboardingDraft.name == "Restored", "Recovery seeds current restored profile instead of old setup answers")
        try FileManager.default.removeItem(at: restoreDirectory.appendingPathComponent("onboarding-draft-v1.json"))
        let missingDraftReload = JournalStore(directory: restoreDirectory, arguments: [], clearCredentials: {})
        expect(missingDraftReload.onboardingDraft.name == "Restored", "Interruption before writing the first restored draft still recovers saved preferences")
        try Data("{corrupt".utf8).write(to: restoreDirectory.appendingPathComponent("journal-v1.json"))
        let corruptStore = JournalStore(directory: restoreDirectory, arguments: [], clearCredentials: {})
        expect(!corruptStore.saveNote(JournalNote(dateKey: DayIdentity.key(for: .now)!, text: "Test"))
               && corruptStore.newMedals.isEmpty && corruptStore.medals.earned.isEmpty, "A failed disk save never awards a medal")
        expect(corruptStore.error != nil && corruptStore.restoreJournal(replacement), "Explicit validated restore can recover an unreadable local journal")
        expect(corruptStore.journal.checkIns.first?.note == "Restored record", "Successful recovery publishes the restored data")
        let routineRestore = JournalStore(directory: testRoot.appendingPathComponent("routine-restore"), arguments: [], clearCredentials: {})
        var routineReplacement = Journal()
        routineReplacement.toggleRoutine(.movement, on: entryTime)
        routineReplacement.reconcileProgress()
        expect(routineRestore.restoreJournal(routineReplacement), "Routine-only backup restores before setup")
        routineRestore.onboardingDraft = readyDraft()
        expect(routineRestore.saveOnboardingEntry(now: entryTime), "Setup can add a check-in to a restored routine day")
        expect(routineRestore.journal.checkIns.first?.routines == [.movement] && (routineRestore.journal.routineDays ?? []).isEmpty, "Setup consolidates restored routines without inventing or dropping completion")
        _ = try JournalBackup.make(from: routineRestore.journal)
        expect(true, "Consolidated journal remains exportable")
        let travelStore = JournalStore(directory: testRoot.appendingPathComponent("travel-edits"), arguments: [], clearCredentials: {})
        let travelledTime = ISO8601DateFormatter().date(from: "2026-10-12T23:30:00Z")!
        let travelledCheckIn = CheckIn(day: travelledTime, mood: .steady, appetite: .comfortable, routines: [], note: "Original", isSample: true, dayKey: "2026-10-13")
        let travelledWeight = WeightEntry(date: travelledTime, kilograms: 93.8, isSample: true, dateKey: "2026-10-13")
        expect(travelStore.updateJournal { $0.hasSampleData = true; $0.checkIns = [travelledCheckIn]; $0.weights = [travelledWeight] }, "Travelled records persist")
        expect(travelStore.saveCheckIn(day: travelledCheckIn.displayDay, mood: .bright, appetite: .low, routines: [.movement], note: "Edited", editing: travelledCheckIn.id), "A travelled check-in can be edited by ID")
        expect(travelStore.addWeight(value: 93.8, unit: .kg, date: travelledWeight.displayDate, editing: travelledWeight.id), "A travelled weight can be edited by ID")
        expect(travelStore.journal.checkIns.count == 1 && travelStore.journal.checkIns[0].day == travelledTime && travelStore.journal.checkIns[0].dayKey == "2026-10-13" && travelStore.journal.checkIns[0].isSample, "Store edits preserve date identity and sample provenance")
        expect(travelStore.journal.weights.count == 1 && travelStore.journal.weights[0] == travelledWeight, "Untouched weight edits preserve exact value, ID and civil date")
        expect(!travelStore.saveCheckIn(day: .now, mood: .steady, appetite: .comfortable, routines: [], note: "", editing: UUID()), "An editor cannot resurrect a deleted check-in")
        travelStore.referenceDate = DayIdentity.date(for: "2026-10-13")!
        expect(travelStore.today?.id == travelledCheckIn.id, "Today resolves the recorded civil day")
        travelStore.referenceDate = DayIdentity.date(for: "2026-10-14")!
        expect(travelStore.today == nil && travelStore.weekRecordedDays == 1, "Day rollover clears Today while retaining the rolling recap")
        _ = try JournalBackup.make(from: travelStore.journal)
        expect(true, "Travelled store edits remain exportable")
        let resumedTravel = JournalStore(directory: testRoot.appendingPathComponent("travel-setup"), arguments: [], clearCredentials: {})
        resumedTravel.onboardingDraft = readyDraft()
        var london = calendar; london.timeZone = TimeZone(identifier: "Europe/London")!
        var newYork = calendar; newYork.timeZone = TimeZone(identifier: "America/New_York")!
        expect(resumedTravel.saveOnboardingEntry(now: travelledTime, calendar: london), "Setup records the original civil day")
        let preservedWeight = WeightEntry(date: travelledTime, kilograms: 91, dateKey: "2026-10-13")
        expect(resumedTravel.updateJournal { $0.weights = [preservedWeight] }, "An independently recorded weight exists on the setup day")
        resumedTravel.onboardingDraft.showWeight = true; resumedTravel.onboardingDraft.weightValue = "75"
        expect(resumedTravel.saveOnboardingEntry(now: .now, calendar: newYork), "Setup resumes after travel")
        expect(resumedTravel.journal.weights == [preservedWeight], "Travelled setup cannot duplicate or overwrite an independent same-day weight")

        var setup = SetupDraft()
        expect(setup.step == .welcome && setup.progress == 0, "Peptide setup starts on the welcome screen")
        expect(SetupDraft.route.first == .welcome && SetupDraft.route.last == .paywall, "Peptide setup ends on the paywall")
        expect(SetupStep.flowOrder.count == SetupStep.allCases.count && Set(SetupStep.flowOrder) == Set(SetupStep.allCases),
               "Every screen, retired or not, has exactly one place in the flow order")
        expect(SetupDraft.route.allSatisfy { !SetupDraft.retiredSteps.contains($0) }
               && Set(SetupDraft.route).union(SetupDraft.retiredSteps) == Set(SetupStep.allCases),
               "Every screen is either on the one route or retired")
        expect(SetupDraft.route.count == 11, "One route of about ten screens replaces quick and guided setup")
        expect(setup.goals.isEmpty, "No goal is preselected before the user chooses")
        expect(!setup.canContinue(at: .experience) && !setup.canContinue(at: .birthday), "Required setup choices need an explicit answer")
        expect(setup.canContinue(at: .goals) && setup.canContinue(at: .baseline), "Goals and the baseline check-in are optional")
        expect(setup.steps == [.welcome, .birthday, .experience, .compounds, .goals, .account, .paywall],
               "With no peptides or goals there is nothing to schedule, rate, remind or log")
        expect(setup.step(after: .welcome) == .birthday && setup.step(after: .birthday) == .experience
               && setup.step(after: .experience) == .compounds, "Age, experience, then peptides: the peptide question is fourth")
        setup.toggleCompound("Tirzepatide"); setup.toggleCompound("BPC-157")
        expect(setup.step(after: .compounds) == .schedules && !setup.canContinue(at: .schedules), "Each chosen peptide needs its own schedule answer")
        setup.peptideSchedules["Tirzepatide"] = .on([1], at: DoseTime(hour: 9, minute: 0))
        expect(!setup.canContinue(at: .schedules) && setup.schedule(for: "BPC-157") == .unscheduled,
               "One peptide's schedule is never applied to another")
        setup.peptideSchedules["BPC-157"] = .daily(at: DoseTime(hour: 8, minute: 0))
        expect(setup.canContinue(at: .schedules) && setup.hasScheduledPeptides && setup.isValid, "Daily and weekly answers are both valid draft schedules")
        setup.goals = [.weightLoss, .recovery]
        expect(setup.checkInMeasures == [.appetite, .energy, .recovery], "Goals map to check-in measures, capped at three")
        expect(setup.steps == [.welcome, .birthday, .experience, .compounds, .schedules, .goals, .baseline, .reminders, .firstDose, .account, .paywall],
               "The full route asks about peptides, schedules, goals and a baseline before the first dose and price")
        expect(setup.step(before: .paywall) == .account && setup.step(before: .account) == .firstDose
               && setup.step(before: .firstDose) == .reminders && setup.step(before: .reminders) == .baseline,
               "Going back from the paywall retraces the route")
        setup.step = .schedules
        let scheduleProgress = setup.progress
        setup.step = .firstDose
        expect(scheduleProgress > 0 && scheduleProgress < setup.progress && setup.progress < 1, "The progress bar follows the shorter route")
        setup.peptideSchedules["Tirzepatide"] = .unscheduled; setup.peptideSchedules["BPC-157"] = .unscheduled
        expect(setup.canContinue(at: .schedules) && !setup.steps.contains(.reminders) && setup.steps.contains(.firstDose),
               "“Set later” is an answer; reminders drop out when nothing is scheduled")
        expect(SetupDraft.retiredSteps.allSatisfy { !setup.steps.contains($0) }, "Retired screens are never shown")
        expect(setup.step(after: .source) == .compounds && setup.step(after: .shelf) == .schedules
               && setup.step(after: .frequency) == .schedules && setup.step(after: .doseTime) == .schedules,
               "Drafts saved on attribution, shelf or shared-frequency screens resume at the next new screen")
        expect(setup.step(after: .motivation) == .baseline && setup.step(after: .weight) == .baseline
               && setup.step(after: .trust) == .firstDose && setup.step(after: .plan) == .firstDose
               && setup.step(after: .building) == .firstDose && setup.step(after: .referral) == .firstDose,
               "Drafts saved on retired personal, weight, trust or plan screens move forward")
        setup.baselineRatings = ["Recovery": 2, "Appetite": 4]
        expect(setup.isValid && setup.canContinue(at: .baseline), "Baseline ratings are saved in the draft")
        setup.baselineRatings["Pain"] = 6
        expect(!setup.isValid && !setup.canContinue(at: .baseline), "Ratings outside 1–5 are rejected")
        setup.baselineRatings = ["Unknown": 3]
        expect(!setup.isValid, "Unknown measures are rejected")
        setup.baselineRatings = ["Recovery": 2]
        expect(try JSONDecoder().decode(SetupDraft.self, from: JSONEncoder().encode(setup)) == setup, "Per-peptide schedules and the baseline survive relaunch")
        setup.baselineRatings = [:]
        setup.compounds = []
        setup.goals = [.recovery]
        do {
            var guided = SetupDraft()
            guided.confirmedAdult = true
            guided.goals = [.weightLoss]
            guided.compounds = ["Tirzepatide"]
            expect(guided.step(after: .compounds) == .schedules && guided.step(after: .glpSurvey) == .baseline,
                   "Schedules follow peptides; old survey drafts move forward")
            guided.hasChosenTarget = true
            expect(!guided.steps.contains(.weight) && !guided.steps.contains(.target) && !guided.steps.contains(.commitment),
                   "Nothing about goal weight appears in setup, even with a weight-loss goal")
            guided.hasChosenTarget = false
            guided.motivation = .reset
            guided.focus = .walking
            guided.horizon = .moments
            expect(guided.weeklyQuestion == nil && guided.preferredProgressSegment == "history",
                   "Retired GLP-1 focus copy is never shown, while the saved horizon still opens History")
            guided.includeReflection = true
            guided.step = .letter
            guided.firstPage = .hopeful
            guided.setLetter("  A private thought  ")
            guided.remindAtMilestones = true
            let resumed = try JSONDecoder().decode(SetupDraft.self, from: JSONEncoder().encode(guided))
            expect(resumed == guided && resumed.focus == .walking && resumed.weeklyQuestion == nil && resumed.letter == "A private thought", "Guided answers and consent survive draft restoration")
            expect(SetupDraft.retiredSteps.contains(.firstPage) && SetupDraft.retiredSteps.contains(.letter), "Notes and letter steps stay retired")
            let personal = JournalStore(directory: testRoot.appendingPathComponent("opening-page"), arguments: [], clearCredentials: {})
            personal.setup = resumed
            expect(personal.finishSetup(now: now, calendar: calendar), "Setup can finish without inventing Notes entries")
            expect(personal.journal.weights.isEmpty, "A weight-loss goal never creates a weight record during setup")
            expect(personal.progressSegmentRequest == "history" && personal.selectedTab == 0, "An old horizon still queues History, while setup lands on Today")
            expect(personal.journal.hasCompletedAppTutorial == true, "Finishing setup never opens the retired vial tour over Today")
            expect(!personal.journal.showWeight, "A weight-loss goal still leaves Weight off until the person turns it on")
            personal.selectedTab = 2
            expect(personal.selectedTab == 2, "Progress is the third tab")
            personal.selectedTab = 3
            expect(personal.selectedTab == 0, "The retired fourth tab falls back to Today")
            var feelingsFirst = SetupDraft()
            feelingsFirst.horizon = .feelings
            expect(feelingsFirst.preferredProgressSegment == "checkins", "A feelings answer opens Check-ins in Progress")
            expect(personal.journal.journalNotes.isEmpty, "Retired opening-page answers are not written into Notes")
            expect(personal.journal.setupProfile?.firstPage == nil && personal.setup.firstPage == nil && personal.setup.letter.isEmpty, "Transient drafts are cleared after handoff")
            expect(personal.journal.setupProfile?.letter.isEmpty == true && personal.journal.setupProfile?.remindAtMilestones != true, "Setup no longer keeps a future letter on the profile")
            expect(personal.journal.setupProfile?.focus == .walking && personal.journal.setupProfile?.weeklyQuestion == nil, "An old focus answer stays saved but its question is no longer shown")
            expect(!personal.exportText.contains("private thought") && !personal.exportText.contains(SetupFocus.walking.example), "Letters and examples stay out of shared text")
            let archived = try JournalBackup.decode(JournalBackup.make(from: personal.journal).encoded()).restoring(into: Journal())
            expect(archived.setupProfile?.letter.isEmpty == true && archived.setupProfile?.remindAtMilestones != true, "Finished setup does not archive a setup letter")
            expect(personal.finishSetup(now: now, calendar: calendar) && personal.journal.journalNotes.isEmpty, "Repeat completion cannot invent Notes entries")
            guided.setLetter(String(repeating: "A", count: 301))
            expect(!guided.isValid, "Reject oversized letters")
            guided.setLetter("")
            expect(guided.isValid && !guided.remindAtMilestones, "Clearing a note removes milestone permission")
            guided.quickSetup = true
            guided.clearGuidedAnswers()
            expect(guided.letter.isEmpty && guided.firstPage == nil && guided.weeklyQuestion == nil && guided.goals.isEmpty, "Quick setup ignores prior guided choices")
        }
        do {
            var quick = SetupDraft()
            quick.quickSetup = true
            expect(quick.steps == SetupDraft().steps, "An old quick-setup draft follows the same single route")
            expect(!quick.isAdult() && quick.birthDate == nil, "An untouched draft never invents a birthday or adult consent")
            quick.confirmedAdult = true
            quick.step = .compounds
            expect(quick.progress > 0 && quick.progress < 1, "Progress reflects visible questionnaire steps")
            quick.toggleCompound("My peptide")
            quick.peptideSchedules["My peptide"] = .on([2], at: DoseTime(hour: 8, minute: 0))
            expect(quick.steps == [.welcome, .birthday, .experience, .compounds, .schedules, .goals, .reminders, .firstDose, .account, .paywall],
                   "A weekly peptide with no goals adds schedules, reminders and the first dose")
            quick.peptideSchedules["My peptide"] = .unscheduled
            expect(!quick.steps.contains(.reminders) && quick.steps.contains(.firstDose), "Setting a schedule later skips reminders")
            expect(quick.initialPeptides(startKey: "2026-11-01").allSatisfy { $0.schedule == .unscheduled }, "“Set later” leaves the resulting peptide unscheduled")
            quick.step = .account
            let data = try JSONEncoder().encode(quick)
            let restored = try JSONDecoder().decode(SetupDraft.self, from: data)
            expect(restored == quick && restored.isAdult() && restored.birthDate == nil, "A quick setup resumes with age confirmation and no date of birth")
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            expect(json?["birthDate"] == nil, "New adult confirmations do not write a birthday")
            var legacy = setup
            legacy.step = .building
            let legacyStore = JournalStore(directory: testRoot.appendingPathComponent("retired-setup-step"), arguments: [], clearCredentials: {})
            legacy.birthDate = calendar.date(byAdding: .year, value: -30, to: now)!
            legacyStore.setup = legacy
            _ = legacyStore.saveSetup()
            let reopened = JournalStore(directory: legacyStore.storageDirectory, arguments: [], clearCredentials: {})
            expect(!reopened.setup.quickSetup && reopened.setup.step == .account && reopened.setup.birthDate == legacy.birthDate,
                   "A draft stopped on retired building advances to the next visible screen")
            var accountDraft = legacy
            accountDraft.step = .account
            let accountStore = JournalStore(directory: testRoot.appendingPathComponent("guided-account-step"), arguments: [], clearCredentials: {})
            accountStore.setup = accountDraft
            _ = accountStore.saveSetup()
            let reopenedAccount = JournalStore(directory: accountStore.storageDirectory, arguments: [], clearCredentials: {})
            expect(reopenedAccount.setup.step == .account, "Guided onboarding stopped at account is never kicked back to paywall")
            let mayNotFinish = JournalStore(directory: testRoot.appendingPathComponent("pending-age"), arguments: [], clearCredentials: {})
            mayNotFinish.setup.quickSetup = true
            expect(!mayNotFinish.finishSetup(now: now), "Checkout cannot finish without explicit adult confirmation")
            mayNotFinish.setup = restored
            expect(mayNotFinish.finishSetup(now: now) && mayNotFinish.journal.weights.isEmpty, "Quick setup creates a journal without an invented weight")
            let archive = try JournalBackup.decode(JournalBackup.make(from: mayNotFinish.journal).encoded()).restoring(into: Journal())
            expect(!archive.showWeight && !archive.offersStartingWeight && archive.weightPromptDismissed == false,
                   "Weight stays out of Progress after setup, and the hidden choice survives a backup")
            var optedIn = archive
            optedIn.migrateWeightPreference()
            expect(!optedIn.showWeight, "Reopening never turns Weight on by itself")
            optedIn.setWeightHidden(false)
            expect(optedIn.showWeight && optedIn.offersStartingWeight, "Turning Weight on shows it, ready for a first reading")
            var oldQuick = archive
            oldQuick.weightPromptDismissed = nil
            oldQuick.showWeight = false
            oldQuick.migrateWeightPreference()
            expect(oldQuick.offersStartingWeight, "Empty older quick journals gain the weight invitation")
            oldQuick.weightPromptDismissed = true
            let dismissed = try JournalBackup.decode(JournalBackup.make(from: oldQuick).encoded()).restoring(into: Journal())
            expect(!dismissed.offersStartingWeight && dismissed.showWeight, "Dismissing the prompt keeps Weight discoverable across restore")
            oldQuick.setWeightHidden(true)
            let hidden = try JournalBackup.decode(JournalBackup.make(from: oldQuick).encoded()).restoring(into: Journal())
            expect(!hidden.showWeight && !hidden.offersStartingWeight, "A deliberate opt-out survives restore even without readings")
            oldQuick.weightPromptDismissed = nil
            oldQuick.weights = [WeightEntry(date: now, kilograms: 80)]
            oldQuick.migrateWeightPreference()
            expect(!oldQuick.showWeight && !oldQuick.offersStartingWeight, "Never reveal an existing hidden reading on migration")
            oldQuick.setWeightHidden(false)
            expect(oldQuick.showWeight && !oldQuick.offersStartingWeight, "Showing existing entries needs no starting weight prompt")
            expect(archive.setupProfile?.confirmedAdult == true && archive.setupProfile?.birthDate == nil, "Backup restores a confirmed adult without requiring a birthday")
        }
        setup.goals = [.recovery]
        expect(setup.step(before: .target) == .goals, "Back from a retired step lands on the nearest visible screen")
        setup.goals = [.weightLoss]; setup.weightKg = 90
        setup.prepareTarget()
        expect(setup.targetKg == setup.weightKg && setup.targetDirection == "Maintain weight", "Target weight starts neutrally at current weight without assuming weight loss")
        setup.hasChosenTarget = true; setup.targetKg = 95; setup.prepareTarget()
        expect(setup.targetKg == 95, "A chosen target is never overwritten")
        setup.birthDate = calendar.date(byAdding: .year, value: -17, to: now)!
        expect(!setup.canContinue(at: .birthday, now: now) && !setup.isAdult(now: now), "Under-18s cannot continue")
        setup.birthDate = calendar.date(byAdding: .year, value: -30, to: now)!
        expect(setup.canContinue(at: .birthday, now: now), "Adults can continue")
        do {
            var draft = SetupDraft()
            let eighteen = Calendar.current.date(byAdding: .year, value: -18, to: now)!
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: eighteen)!
            expect(SetupDraft.adultAge(for: tomorrow, now: now) == nil, "One day before turning 18 is too early")
            expect(!draft.confirmAge(18, birthday: tomorrow, now: now), "An incorrect age cannot bypass eligibility")
            expect(!draft.confirmAge(17, birthday: eighteen, now: now) && !draft.confirmedAdult, "A stale confirmation must be repeated")
            expect(SetupDraft.adultAge(for: eighteen, now: now) == 18, "Eligible on the 18th birthday")
            expect(draft.confirmAge(18, birthday: eighteen, now: now), "The confirmed age matches the selected date")
            let restored = try JSONDecoder().decode(SetupDraft.self, from: JSONEncoder().encode(draft))
            expect(restored.canContinue(at: .birthday) && restored.birthDate == nil, "Only eligibility survives a relaunch")
            draft.birthDate = tomorrow
            expect(!draft.isAdult(now: now), "A legacy underage date takes precedence over any saved confirmation")
            expect(draft.confirmAge(18, birthday: eighteen, now: now) && draft.birthDate == nil, "Correcting a legacy date retains only eligibility")
        }
        setup.toggleCompound("BPC-157"); setup.toggleCompound("bpc-157")
        expect(setup.compounds.isEmpty, "Compound toggles are case-insensitive")
        setup.toggleCompound("BPC-157"); setup.toggleCompound("TB-500"); setup.toggleCompound("GHK-Cu")
        expect(setup.compounds.count == 3, "Each peptide can be added once")
        expect(Peptide.library.count >= 60, "Search catalogue covers a broad peptide set")
        expect(Peptide.matches("sema").contains(where: { $0.name == "Semaglutide" }), "Catalogue search matches by name")
        expect(Peptide.matches("recovery").contains(where: { $0.name == "BPC-157" }), "Catalogue search matches by category")
        expect(Peptide.matches("Zepbound").contains(where: { $0.name == "Tirzepatide" })
               && Peptide.matches("mounjaro").contains(where: { $0.name == "Tirzepatide" }), "GLP-1 brand aliases surface Tirzepatide")
        expect(Peptide.matches("Wegovy").contains(where: { $0.name == "Semaglutide" })
               && Peptide.matches("Ozempic").contains(where: { $0.name == "Semaglutide" })
               && Peptide.matches("Rybelsus").contains(where: { $0.name == "Semaglutide" }), "GLP-1 brand aliases surface Semaglutide")
        expect(Peptide.matches("Saxenda").contains(where: { $0.name == "Liraglutide" })
               && Peptide.matches("Victoza").contains(where: { $0.name == "Liraglutide" })
               && Peptide.matches("Trulicity").contains(where: { $0.name == "Dulaglutide" }), "GLP-1 brand aliases surface Liraglutide and Dulaglutide")
        setup.toggleCompound(String(repeating: "x", count: 41)); setup.toggleCompound("  ")
        expect(setup.compounds.count == 3, "Blank or oversized custom peptides are rejected")
        setup.referralCode = "CREATOR-10"
        expect(setup.canContinue(at: .referral), "Referral codes accept letters, numbers and dashes")
        setup.referralCode = "NO SPACES"
        expect(!setup.canContinue(at: .referral) && !setup.isValid, "Invalid referral codes are rejected")
        setup.referralCode = ""
        expect(setup.isValid, "A complete setup is valid")
        let setupData = try JSONEncoder().encode(setup)
        expect(try JSONDecoder().decode(SetupDraft.self, from: setupData) == setup, "Setup survives persistence round trip")
        expect(try JSONDecoder().decode(SetupDraft.self, from: Data("{\"step\":\"goals\"}".utf8)).step == .goals, "Partial setup files decode with defaults")
        let retired = try JSONDecoder().decode(SetupDraft.self, from: Data("{\"step\":\"height\",\"experience\":\"stack\",\"obstacles\":[\"forgetting\",\"retired\"]}".utf8))
        expect(retired.step == .welcome && retired.experience == nil && retired.obstacles == [.forgetting], "Retired screens and answers fall back safely")

        let setupRoot = testRoot.appendingPathComponent("peptide-setup")
        let setupStore = JournalStore(directory: setupRoot, arguments: [], clearCredentials: {})
        let eight = DoseTime(hour: 8, minute: 0)
        for name in setup.compounds { setup.peptideSchedules[name] = .daily(at: eight) }
        setup.step = .schedules
        setupStore.setup = setup
        let resumedSetup = JournalStore(directory: setupRoot, arguments: [], clearCredentials: {})
        expect(resumedSetup.setup == setup && !resumedSetup.journal.hasOnboarded, "Incomplete setup resumes at the saved screen")
        resumedSetup.setup.weightKg = 88.4
        resumedSetup.setup.setupVials = [
            "BPC-157": SetupVial(labelAmount: 5, labelUnit: .mg, lot: "BPC-22"),
            "TB-500": SetupVial(labelAmount: 10, labelUnit: .mg, lot: ""),
        ]
        expect(resumedSetup.finishSetup(now: now, calendar: calendar), "A valid setup completes")
        expect(resumedSetup.journal.hasOnboarded && resumedSetup.journal.setupProfile?.weightKg == 88.4, "Setup answers are saved to the journal")
        expect(resumedSetup.selectedTab == 0, "Finishing setup lands on Today")
        expect(resumedSetup.journal.vault.count == 2
               && resumedSetup.journal.vault.contains { $0.peptideName == "BPC-157" && $0.details?.lot == "BPC-22" && $0.state == .unmixed }
               && resumedSetup.journal.vault.contains { $0.peptideName == "TB-500" && $0.labelAmount == 10 && $0.details == nil },
               "Labeled setup vials become sealed shelf records with optional lots")
        expect(resumedSetup.setup.setupVials.isEmpty, "Transient shelf drafts are cleared after handoff")
        expect(resumedSetup.journal.weights.isEmpty, "An old draft's weight answer stays on the profile and never becomes a weigh-in")
        expect(resumedSetup.finishSetup(now: now, calendar: calendar) && resumedSetup.journal.weights.isEmpty && resumedSetup.journal.vault.count == 2, "Finishing twice never duplicates shelf vials")
        let noWeightGoal = JournalStore(directory: testRoot.appendingPathComponent("skin-setup"), arguments: [], clearCredentials: {})
        noWeightGoal.setup = setup
        noWeightGoal.setup.goals = [.skin]
        expect(noWeightGoal.finishSetup(now: now, calendar: calendar) && noWeightGoal.journal.weights.isEmpty, "Goals without weight never invent a weight record")
        _ = try JournalBackup.make(from: resumedSetup.journal)
        expect(true, "Journals with a setup profile remain exportable")
        let underage = JournalStore(directory: testRoot.appendingPathComponent("underage-setup"), arguments: [], clearCredentials: {})
        underage.setup = setup
        underage.setup.birthDate = calendar.date(byAdding: .year, value: -16, to: now)!
        expect(!underage.finishSetup(now: now, calendar: calendar) && !underage.journal.hasOnboarded, "Under-18 setups never complete")
        let handover = resumedSetup.journal.protocolPeptides
        expect(handover.map(\.name) == setup.compounds, "Setup peptides become the starting protocol")
        expect(handover.allSatisfy { $0.amount == nil && $0.startKey == "2026-11-01" }, "Setup never fills in a dose amount")
        expect(handover.allSatisfy { $0.schedule == .daily(at: DoseTime(hour: setup.doseHour, minute: setup.doseMinute)) }, "Onboarding carries forward the chosen daily schedule")
        expect(resumedSetup.finishSetup(now: now, calendar: calendar) && resumedSetup.journal.protocolPeptides.count == handover.count, "Finishing twice never duplicates peptides")
        var weeklySetup = setup; weeklySetup.quickSetup = true; weeklySetup.frequency = .weekly; weeklySetup.peptideSchedules = [:]
        let morning = DoseTime(hour: setup.doseHour, minute: setup.doseMinute)
        expect(weeklySetup.initialPeptides(startKey: "2026-11-04").allSatisfy { $0.schedule == .unscheduled }, "Old weekly drafts never infer a weekday from completion")
        weeklySetup.sharedWeekdays = [6]
        expect(weeklySetup.initialPeptides(startKey: "2026-11-04").first?.schedule == .on([6], at: morning), "Weekly setup uses the selected weekday")
        var fewSetup = setup; fewSetup.quickSetup = true; fewSetup.frequency = .fewPerWeek; fewSetup.peptideSchedules = [:]
        expect(!fewSetup.canContinue(at: .doseTime), "Several dose days must be selected explicitly")
        fewSetup.sharedWeekdays = [3, 7]
        expect(fewSetup.canContinue(at: .doseTime) && fewSetup.initialPeptides(startKey: "2026-11-04").allSatisfy { $0.schedule == .on([3, 7], at: morning) }, "Shared weekdays match the user's choices")
        var varied = setup; varied.quickSetup = true; varied.frequency = .varies; varied.peptideSchedules = [:]
        let evening = DoseTime(hour: 20, minute: 45)
        varied.peptideSchedules[setup.compounds[0]] = .on([3], at: evening)
        varied.peptideSchedules[setup.compounds[1]] = .on([2, 6], at: morning)
        let mixed = varied.initialPeptides(startKey: "2026-11-01")
        expect(mixed.map(\.schedule) == [.on([3], at: evening), .on([2, 6], at: morning), .unscheduled], "Mixed protocols retain each chosen time and leave undecided peptides unscheduled")
        expect(mixed[2].isValid && !ProtocolSchedule.isDue(mixed[2], on: "2026-11-03"), "An unscheduled peptide is valid and never due")
        expect(ProtocolSchedule.nextDose(after: now, peptides: [mixed[2]], logs: []) == nil, "Unscheduled peptides cannot be the next dose")
        var mixedJournal = Journal()
        mixedJournal.setupProfile = varied
        mixedJournal.adoptSetupPeptides(mixed)
        let archive = try JournalBackup.make(from: mixedJournal).encoded()
        let restoredMixed = try JournalBackup.decode(archive).restoring(into: Journal())
        expect(restoredMixed.setupProfile == varied && restoredMixed.protocolPeptides == mixed, "Backup preserves specific and deferred schedules")
        varied.toggleCompound(setup.compounds[0])
        expect(varied.peptideSchedules[setup.compounds[0]] == nil, "Removing a peptide clears its draft schedule")
        do {
            var weeklySetup = setup
            weeklySetup.peptideSchedules = [:]
            weeklySetup.quickSetup = true
            weeklySetup.frequency = .weekly
            expect(!weeklySetup.canContinue(at: .doseTime) && weeklySetup.schedule(for: setup.compounds[0]) == .unscheduled, "Weekly setup waits for the person to choose a day")
            weeklySetup.sharedWeekdays = [2]
            let friday = ISO8601DateFormatter().date(from: "2026-11-06T12:00:00Z")!
            let confirmed = weeklySetup.initialPeptides(startKey: "2026-11-06")
            let nextMonday = ProtocolSchedule.nextDose(after: friday, peptides: confirmed, logs: [], timeZone: calendar.timeZone)
            expect(nextMonday?.slot.dayKey == "2026-11-09", "Finishing on Friday preserves the selected Monday")
            var mixed = setup
            mixed.peptideSchedules = [:]
            mixed.quickSetup = true
            mixed.frequency = .varies
            mixed.peptideSchedules[mixed.compounds[0]] = .on([2], at: DoseTime(hour: 8, minute: 0))
            let different = mixed.initialPeptides(startKey: "2026-11-06")
            expect(different[0].schedule.weekdays == [2] && different[1].schedule == .unscheduled, "Each peptide keeps its own confirmed schedule")
            expect(ProtocolSchedule.nextDose(after: friday, peptides: [different[1]], logs: [], timeZone: calendar.timeZone) == nil, "Deferred schedules have no next dose")
            let earlyMonday = ISO8601DateFormatter().date(from: "2026-11-09T06:00:00Z")!
            let earlyLog = SetupInjection(takenAt: earlyMonday, dayKey: "2026-11-09").log(for: different[0])
            let following = ProtocolSchedule.nextDose(after: earlyMonday, peptides: [different[0]], logs: [earlyLog], timeZone: calendar.timeZone)
            expect(following?.slot.dayKey == "2026-11-16", "An injection logged early answers its single slot that day")
            let oldDraft = try JSONDecoder().decode(SetupDraft.self, from: Data("{\"frequency\":\"varies\",\"compounds\":[\"Example\"]}".utf8))
            expect(oldDraft.lastInjections.isEmpty && oldDraft.schedule(for: "Example") == .unscheduled, "Old drafts keep unconfirmed times unset")

            let injectionStore = JournalStore(directory: testRoot.appendingPathComponent("last-injection"), arguments: [], clearCredentials: {})
            var intake = weeklySetup
            let monday = ISO8601DateFormatter().date(from: "2026-11-02T12:00:00Z")!
            let dayKey = DayIdentity.key(for: monday, timeZone: calendar.timeZone)!
            let name = intake.compounds[0]
            intake.sharedWeekdays = [ProtocolSchedule.weekday(of: dayKey)!]
            let entry = SetupInjection(takenAt: monday, dayKey: dayKey, site: .armLeft)
            intake.lastInjections[name] = entry
            injectionStore.setup = intake
            expect(injectionStore.journal.protocolLogs.isEmpty && !injectionStore.journal.hasOnboarded, "Pre-purchase entries only exist in the draft")
            let persisted = JournalStore(directory: testRoot.appendingPathComponent("last-injection"), arguments: [], clearCredentials: {})
            expect(persisted.setup.lastInjections[name] == entry, "Last injection and civil day survive relaunch")
            expect(persisted.finishSetup(now: monday, calendar: calendar), "A confirmed last injection can become a dose record")
            let archived = try JournalBackup.decode(JournalBackup.make(from: persisted.journal).encoded()).restoring(into: Journal())
            expect(archived.protocolLogs.count == 1 && archived.protocolLogs.first?.id == entry.id && archived.protocolLogs.first?.site == .armLeft, "A note-free setup entry survives backup")
            expect(persisted.finishSetup(now: monday, calendar: calendar) && persisted.journal.protocolLogs.count == 1, "Finishing twice preserves a single injection")
            expect(persisted.setup.lastInjections.isEmpty, "Completed setup keeps a single copy in the journal")
            intake.toggleCompound(name)
            expect(intake.lastInjections[name] == nil, "Removing a peptide clears only its draft injection")
        }

        do {
            // The December 2026 acceptance case: two peptides, two different schedules.
            let sunday = "2026-11-01"
            expect(ProtocolSchedule.weekday(of: sunday) == 1, "The fixture day is a Sunday")
            let nine = DoseTime(hour: 9, minute: 0), eight = DoseTime(hour: 8, minute: 0)
            var draft = SetupDraft()
            draft.confirmedAdult = true
            draft.experience = .planning
            draft.toggleCompound("Tirzepatide"); draft.toggleCompound("BPC-157")
            draft.peptideSchedules["Tirzepatide"] = .on([1], at: nine)
            draft.peptideSchedules["BPC-157"] = .daily(at: eight)
            draft.goals = [.weightLoss, .recovery]
            draft.baselineRatings = ["Appetite": 3, "Energy": 2, "Recovery": 2]
            let week = draft.firstWeek(starting: sunday)
            expect(week.count == 7 && week[0].slots.map(\.peptide.name) == ["BPC-157", "Tirzepatide"]
                   && week[1].slots.map(\.peptide.name) == ["BPC-157"] && week.filter { $0.slots.contains { $0.peptide.name == "Tirzepatide" } }.count == 1,
                   "The first week shows BPC-157 every day and Tirzepatide once, in time order")
            expect(draft.firstScheduledDose(from: sunday)?.peptide.name == "BPC-157" && draft.firstScheduledDose(from: sunday)?.time == eight,
                   "The first dose is the earliest scheduled one")
            draft.markTakenToday("Tirzepatide", at: now, timeZone: calendar.timeZone)
            draft.markTakenToday("Not chosen", at: now, timeZone: calendar.timeZone)
            expect(draft.lastInjections.keys.sorted() == ["Tirzepatide"] && draft.isValid, "“Log it now” is kept in the draft for chosen peptides only")
            draft.step = .paywall
            let store = JournalStore(directory: testRoot.appendingPathComponent("tirzepatide-bpc"), arguments: [], clearCredentials: {})
            store.setup = draft
            expect(store.journal.protocolLogs.isEmpty && store.journal.feelings == nil, "Nothing is written to the saved data before setup finishes")
            expect(store.finishSetup(now: now, calendar: calendar), "The acceptance setup finishes")
            let tracked = store.journal.protocolPeptides
            expect(tracked.map(\.name) == ["Tirzepatide", "BPC-157"]
                   && tracked[0].schedule == DoseSchedule(kind: .weekdays, weekdays: [1], times: [nine])
                   && tracked[1].schedule == DoseSchedule(kind: .daily, times: [eight]),
                   "Tirzepatide weekly on Sunday 09:00 and BPC-157 daily at 08:00 produce exactly those two schedules")
            let tirzepatideSlot = store.slots(on: sunday).first { $0.peptide.name == "Tirzepatide" }
            let expected = DoseLog(answering: DoseSlot(peptide: tracked[0], dayKey: sunday, time: nine), at: now)
            let logged = store.journal.protocolLogs
            expect(logged.count == 1 && tirzepatideSlot?.isTaken == true && logged[0].peptideID == expected.peptideID
                   && logged[0].dayKey == expected.dayKey && logged[0].scheduledTime == expected.scheduledTime
                   && logged[0].takenAt == expected.takenAt && logged[0].amount == expected.amount && logged[0].status == .taken,
                   "“Log it now” becomes the same record Today's one-tap log creates, answering today's slot")
            expect(store.slots(on: sunday).first { $0.peptide.name == "BPC-157" }?.log == nil, "Other peptides are not marked taken")
            let baseline = store.journal.feelings?.first
            expect(store.journal.feelings?.count == 1 && baseline?.dayKey == sunday && baseline?.baseline == true
                   && baseline?.ratings == ["Appetite": 3, "Energy": 2, "Recovery": 2], "Before-you-start ratings become today's baseline check-in")
            expect(store.finishSetup(now: now, calendar: calendar) && store.journal.protocolLogs.count == 1 && store.journal.feelings?.count == 1,
                   "Finishing twice never duplicates the first dose or the baseline")
            let restored = try JournalBackup.decode(JournalBackup.make(from: store.journal).encoded()).restoring(into: Journal())
            expect(restored.feelings?.first?.baseline == true && restored.protocolPeptides == tracked, "The baseline flag and both schedules survive backup")

            var existing = Journal()
            existing.feelings = [FeelingEntry(dayKey: sunday, ratings: ["Energy": 4])]
            expect(existing.adoptSetupBaseline(["Energy": 1, "Appetite": 3], dayKey: sunday, now: now)
                   && existing.feelings?.count == 1 && existing.feelings?[0].ratings == ["Energy": 4, "Appetite": 3] && existing.feelings?[0].baseline == true,
                   "A same-day check-in keeps its own ratings and gains the missing baseline ones")
            expect(!existing.adoptSetupBaseline(["Energy": 9], dayKey: sunday, now: now) || existing.feelings?[0].ratings["Energy"] == 4,
                   "An invalid baseline never overwrites saved ratings")
            let legacyFeeling = try JSONDecoder().decode(FeelingEntry.self, from: Data(#"{"dayKey":"2026-10-01","ratings":{"Mood":3},"symptoms":{},"symptomFree":false,"note":""}"#.utf8))
            expect(legacyFeeling.baseline == nil && legacyFeeling.isValid(now: now), "Check-ins saved before baselines decode unchanged")
            expect(String(data: try JSONEncoder().encode(legacyFeeling), encoding: .utf8)?.contains("baseline") == false,
                   "Re-saving an old check-in adds no baseline key")
        }
        do {
            let table: [(SetupGoal, [FeelingEntry.Measure])] = [
                (.weightLoss, [.appetite, .energy]), (.recovery, [.recovery, .pain]), (.skin, [.skin]),
                (.longevity, [.energy, .sleep]), (.muscle, [.recovery, .energy]), (.energy, [.energy, .sleep]),
            ]
            expect(table.count == SetupGoal.allCases.count
                   && table.allSatisfy { FeelingEntry.Measure.measures(for: $0.0) == $0.1 && FeelingEntry.Measure.measures(for: [$0.0]) == $0.1 },
                   "Every goal maps to its agreed check-in measures")
            expect(FeelingEntry.Measure.measures(for: [.longevity, .energy]) == [.energy, .sleep], "Duplicate measures are removed")
            expect(FeelingEntry.Measure.measures(for: Set(SetupGoal.allCases)).count == 3 && FeelingEntry.Measure.measures(for: []).isEmpty,
                   "At most three measures, and none without a goal")
            expect(FeelingEntry.Measure.pain.scale == ["None", "Mild", "Moderate", "Strong", "Severe"] && FeelingEntry.Measure.pain.lowerMeansLess
                   && FeelingEntry.Measure.allCases.filter(\.lowerMeansLess) == [.pain], "Only pain is scored so that lower means less")
            expect(FeelingEntry(dayKey: "2026-10-01", ratings: ["Skin": 4, "Pain": 1]).isValid(now: now), "Skin and pain ratings are valid check-ins")
        }
        do {
            // Weekly check-in rhythm: Monday-to-Sunday weeks, one card a week.
            let later = ISO8601DateFormatter().date(from: "2027-01-31T12:00:00Z")!
            expect(WeeklyCheckIn.weekStart(of: "2026-12-21") == "2026-12-21" && WeeklyCheckIn.weekStart(of: "2026-12-27") == "2026-12-21"
                   && WeeklyCheckIn.weekStart(of: "2026-12-28") == "2026-12-28", "Check-in weeks run Monday to Sunday")
            expect(WeeklyCheckIn.measures(for: Journal()) == [.energy, .mood], "Skipping goals still leaves a check-in question")
            let recovery: [FeelingEntry.Measure] = [.recovery, .pain]
            let lastWeek = [FeelingEntry(dayKey: "2026-12-18", ratings: ["Recovery": 3])]
            expect(WeeklyCheckIn.isDue(feelings: lastWeek, measures: recovery, today: "2026-12-23", dismissedWeek: nil),
                   "A new week brings a new check-in card")
            expect(!WeeklyCheckIn.isDue(feelings: lastWeek, measures: recovery, today: "2026-12-23", dismissedWeek: "2026-12-21"),
                   "A dismissed card stays away for the rest of its week")
            expect(WeeklyCheckIn.isDue(feelings: lastWeek, measures: recovery, today: "2026-12-28", dismissedWeek: "2026-12-21"),
                   "Dismissing one week never hides the next")
            let answered = lastWeek + [FeelingEntry(dayKey: "2026-12-22", ratings: ["Pain": 2])]
            expect(!WeeklyCheckIn.isDue(feelings: answered, measures: recovery, today: "2026-12-23", dismissedWeek: nil),
                   "One answer this week is enough")
            let otherMeasure = lastWeek + [FeelingEntry(dayKey: "2026-12-22", ratings: ["Mood": 2])]
            expect(WeeklyCheckIn.isDue(feelings: otherMeasure, measures: recovery, today: "2026-12-23", dismissedWeek: nil),
                   "A check-in about something else doesn't answer this week's card")

            var fresh = Journal()
            expect(fresh.recordCheckIn(.recovery, rating: 2, dayKey: "2026-12-21", now: later) && fresh.feelings?.first?.baseline == true,
                   "With no setup baseline, the first check-in becomes the baseline")
            expect(fresh.recordCheckIn(.pain, rating: 4, dayKey: "2026-12-21", now: later) && fresh.feelings?.count == 1
                   && fresh.feelings?[0].ratings == ["Recovery": 2, "Pain": 4], "Each tap saves into the same day's check-in")
            expect(fresh.recordCheckIn(.recovery, rating: 3, dayKey: "2026-12-28", now: later)
                   && fresh.feelings?.first { $0.dayKey == "2026-12-28" }?.baseline == nil, "Later check-ins are never baselines")
            expect(!fresh.recordCheckIn(.recovery, rating: 9, dayKey: "2026-12-29", now: later) && fresh.feelings?.count == 2,
                   "An invalid rating writes nothing")
            var fromSetup = Journal()
            _ = fromSetup.adoptSetupBaseline(["Recovery": 2], dayKey: "2026-12-21", now: later)
            expect(fromSetup.recordCheckIn(.recovery, rating: 3, dayKey: "2026-12-28", now: later)
                   && fromSetup.feelings?.filter { $0.baseline == true }.map(\.dayKey) == ["2026-12-21"], "Setup's baseline stays the only baseline")

            // The 4-week summary.
            let baseline = FeelingEntry(dayKey: "2026-11-02", ratings: ["Recovery": 2, "Pain": 4, "Appetite": 3], baseline: true)
            let weeks = [
                FeelingEntry(dayKey: "2026-11-09", ratings: ["Recovery": 3]),
                FeelingEntry(dayKey: "2026-11-23", ratings: ["Recovery": 4, "Pain": 2]),
                FeelingEntry(dayKey: "2026-11-30", ratings: ["Recovery": 3, "Pain": 2]),
            ]
            let measures: [FeelingEntry.Measure] = [.recovery, .pain, .appetite]
            func summary(_ feelings: [FeelingEntry], today: String, peptides: [TrackedPeptide] = [], logs: [DoseLog] = []) -> FourWeekSummary.Status {
                FourWeekSummary.status(feelings: feelings, measures: measures, peptides: peptides, logs: logs, today: today, now: later,
                                       timeZone: TimeZone(secondsFromGMT: 0)!)
            }
            expect(summary(weeks, today: "2026-11-30") == .noBaseline, "Without a baseline there is nothing to compare")
            expect(summary([baseline, weeks[0]], today: "2026-11-16") == .waiting(daysLeft: 7, checkInsLeft: 1),
                   "The countdown counts days and check-ins still needed")
            expect(summary([baseline, weeks[0], FeelingEntry(dayKey: "2026-11-16", ratings: ["Recovery": 3])], today: "2026-11-23")
                   == .waiting(daysLeft: 0, checkInsLeft: 1), "Two early check-ins aren't enough: one must be three weeks after the baseline")
            expect(summary([baseline, weeks[2]], today: "2026-11-30") == .waiting(daysLeft: 0, checkInsLeft: 1),
                   "One late check-in isn't enough either")

            let bpc = TrackedPeptide(name: "BPC-157", schedule: .daily(at: DoseTime(hour: 8, minute: 0)), startKey: "2026-11-02")
            let tirz = TrackedPeptide(name: "Tirzepatide", schedule: .on([1], at: DoseTime(hour: 9, minute: 0)), startKey: "2026-11-02")
            let sample = TrackedPeptide(name: "Sample", schedule: .daily(at: DoseTime(hour: 8, minute: 0)), startKey: "2026-11-02", isSample: true)
            let logs = ["2026-11-05", "2026-11-06", "2026-11-20"].map {
                DoseLog(peptideID: bpc.id, dayKey: $0, scheduledTime: DoseTime(hour: 8, minute: 0), takenAt: later)
            }
            guard case .ready(let ready) = summary([baseline] + weeks, today: "2026-11-30", peptides: [bpc, tirz, sample], logs: logs) else {
                preconditionFailure("Baseline plus check-ins three weeks later unlocks the summary")
            }
            checks += 1
            let byMeasure = Dictionary(uniqueKeysWithValues: ready.lines.map { ($0.measure, $0) })
            expect(ready.start == "2026-11-03" && ready.end == "2026-11-30" && ready.checkInCount == 4,
                   "The window is the last 4 weeks after the baseline, and the count includes the baseline")
            expect(byMeasure[.recovery]?.before == 2 && FourWeekSummary.number(byMeasure[.recovery]?.average ?? 0) == "3.3"
                   && byMeasure[.recovery]?.count == 3, "Averages use only the check-ins that exist")
            expect(byMeasure[.recovery]?.weekly == [3, nil, 4, 3], "A missed week is a gap, never a zero")
            expect(byMeasure[.appetite]?.before == 3 && byMeasure[.appetite]?.average == nil && byMeasure[.appetite]?.count == 0,
                   "A measure with no recent check-ins has no average")
            expect(byMeasure[.pain]?.before == 4 && byMeasure[.pain]?.average == 2, "Pain keeps its own numbers")
            let painText = FourWeekSummary.sentence(for: byMeasure[.pain]!)
            expect(painText.contains("4 (Strong) before you started") && painText.contains("averaged 2.0")
                   && painText.contains("a lower number means less pain"), "Pain's sentence explains its direction")
            expect(!FourWeekSummary.sentence(for: byMeasure[.recovery]!).contains("lower number"), "Only pain explains direction")
            expect(ready.doses == [FourWeekSummary.Doses(name: "BPC-157", taken: 3, scheduled: 28),
                                   FourWeekSummary.Doses(name: "Tirzepatide", taken: 0, scheduled: 4)],
                   "Doses logged and scheduled, per real peptide; sample peptides are left out")
            expect(ready.overlaps && ready.overlapNote?.contains("BPC-157 and Tirzepatide were both part of these weeks") == true,
                   "Overlapping peptides are noted")
            expect(ready.caveat == "Based on 4 of your check-ins. Many things affect how you feel, so this isn’t a measure of whether a peptide works.",
                   "The caveat is always there, with the real count")
            let everything = ready.lines.map(FourWeekSummary.sentence(for:)) + [ready.caveat, ready.overlapNote ?? ""]
                + ready.doses.map(FourWeekSummary.doseLine)
            expect(["better", "worse", "improv", "because", "caused", "effective", "missed"].allSatisfy { word in
                       !everything.joined(separator: " ").lowercased().contains(word) },
                   "The summary describes numbers and never judges them or credits a peptide")
            guard case .ready(let single) = summary([baseline] + weeks, today: "2026-11-30", peptides: [bpc], logs: logs) else {
                preconditionFailure("One peptide still unlocks")
            }
            expect(!single.overlaps && single.overlapNote == nil, "One peptide has no overlap note")
            let deterministic = summary([baseline] + weeks.reversed(), today: "2026-11-30", peptides: [tirz, bpc], logs: logs.reversed())
            expect(deterministic == summary([baseline] + weeks, today: "2026-11-30", peptides: [bpc, tirz], logs: logs),
                   "The summary doesn't depend on record order")
        }
        do {
            // Free plan and Along Plus: extras are paused when read, never stored or deleted.
            let eight = DoseTime(hour: 8, minute: 0)
            let first = TrackedPeptide(name: "BPC-157", schedule: .daily(at: eight), startKey: "2026-12-01")
            let second = TrackedPeptide(name: "Tirzepatide", schedule: .on([1], at: DoseTime(hour: 9, minute: 0)), startKey: "2026-12-01")
            var userPaused = TrackedPeptide(name: "GHK-Cu", schedule: .daily(at: eight), startKey: "2026-12-01"); userPaused.isPaused = true
            let sample = TrackedPeptide(name: "Sample", schedule: .daily(at: eight), startKey: "2026-12-01", isSample: true)
            let all = [first, second, userPaused, sample]
            expect(AlongPlus.pausedForPlan(all, hasPlus: true).isEmpty, "Plus pauses nothing")
            expect(AlongPlus.pausedForPlan(all, hasPlus: false) == [second.id], "Free keeps the first active peptide; only real extras are paused")
            expect(AlongPlus.pausedForPlan([userPaused, second], hasPlus: false).isEmpty, "A peptide the person paused doesn't use the free slot")
            expect(AlongPlus.canAddActivePeptide([], hasPlus: false) && !AlongPlus.canAddActivePeptide([first], hasPlus: false)
                   && AlongPlus.canAddActivePeptide([first], hasPlus: true) && AlongPlus.canAddActivePeptide([userPaused, sample], hasPlus: false),
                   "Free allows one active peptide; Plus allows more")
            let planned = AlongPlus.scheduled(all, hasPlus: false, today: "2026-12-21")
            let plannedSecond = planned.first { $0.id == second.id }!
            expect(ProtocolSchedule.isDue(plannedSecond, on: "2026-12-13") && !ProtocolSchedule.isDue(plannedSecond, on: "2026-12-27"),
                   "A plan-paused peptide keeps its past schedule and is paused from today on")
            expect(ProtocolSchedule.isDue(planned[0], on: "2026-12-21") && planned.map(\.id) == all.map(\.id)
                   && AlongPlus.scheduled(all, hasPlus: true, today: "2026-12-21") == all, "Everything else is untouched")

            let store = JournalStore(directory: testRoot.appendingPathComponent("plus-gating"), arguments: [], clearCredentials: {})
            store.referenceDate = ISO8601DateFormatter().date(from: "2026-12-21T06:00:00Z")!
            store.journal.peptides = [first, second]
            store.journal.doseLogs = [DoseLog(peptideID: second.id, dayKey: "2026-12-13", scheduledTime: DoseTime(hour: 9, minute: 0),
                                              takenAt: ISO8601DateFormatter().date(from: "2026-12-13T09:00:00Z")!)]
            expect(store.persist(), "Fixture saves")
            store.hasPlus = true
            let withPlus = store.reminderSources.count
            store.hasPlus = false
            expect(withPlus == 2 && store.reminderSources.count == 1 && store.reminderSources[0].name == "BPC-157",
                   "When Plus ends, extra peptides stop reminding")
            expect(store.planPausedIDs == [second.id] && !store.canAddActivePeptide, "Store reports the paused extra and blocks a new active peptide")
            expect(store.journal.protocolPeptides == [first, second] && store.journal.protocolPeptides.allSatisfy { !$0.isPaused }
                   && store.journal.protocolLogs.count == 1, "Nothing is deleted or rewritten when Plus ends")
            expect(store.slots(on: "2026-12-27").allSatisfy { $0.peptide.id == first.id }
                   && store.slots(on: "2026-12-13").contains { $0.peptide.id == second.id && $0.isTaken }, "Past doses stay; future slots skip the extra")
            let reopened = JournalStore(directory: store.storageDirectory, arguments: [], clearCredentials: {})
            expect(reopened.journal.protocolPeptides == [first, second], "The saved file never records the plan pause")
            store.hasPlus = true
            expect(store.planPausedIDs.isEmpty && store.reminderSources.count == 2, "Restoring Plus resumes every peptide")

            var paywallDraft = SetupDraft()
            paywallDraft.compounds = ["BPC-157", "Tirzepatide"]
            paywallDraft.peptideSchedules = ["BPC-157": .daily(at: eight), "Tirzepatide": .on([1], at: DoseTime(hour: 9, minute: 0))]
            paywallDraft.remindersRequested = true
            expect(paywallDraft.firstWeekSummary == "Your first week: 2 peptides, reminders at \(eight.text) and \(DoseTime(hour: 9, minute: 0).text).",
                   "The paywall describes the person's own setup")
            expect(paywallDraft.pausedOnFreePlan == ["Tirzepatide"], "The paywall names the peptides the free plan pauses")
            paywallDraft.remindersRequested = false
            expect(paywallDraft.firstWeekSummary == "Your first week: 2 peptides.", "No reminder times when reminders are off")
            expect(SetupDraft().firstWeekSummary == "Your first week: no peptides yet." && SetupDraft().pausedOnFreePlan.isEmpty,
                   "An empty setup pauses nothing")
        }
        for retired in [SetupStep.source, .showcase, .weight, .target, .commitment, .obstacles, .trust, .shelf, .plan,
                        .motivation, .focus, .horizon, .frequency, .doseTime] {
            expect(SetupDraft.retiredSteps.contains(retired), "\(retired.rawValue) is retired")
            let json = #"{"step":"\#(retired.rawValue)","confirmedAdult":true,"compounds":["BPC-157"],"frequency":"daily","doseHour":7,"doseMinute":30}"#
            let decoded = try JSONDecoder().decode(SetupDraft.self, from: Data(json.utf8))
            expect(decoded.step == retired && decoded.isValid, "A draft saved on \(retired.rawValue) still decodes")
            let saved = JournalStore(directory: testRoot.appendingPathComponent("retired-\(retired.rawValue)"), arguments: [], clearCredentials: {})
            saved.setup = decoded
            let reopened = JournalStore(directory: saved.storageDirectory, arguments: [], clearCredentials: {})
            let resumeAt: SetupStep = retired == .source ? .compounds : .schedules
            expect(reopened.setup.step == resumeAt && reopened.setup.compounds == ["BPC-157"] && reopened.setup.frequency == .daily,
                   "A draft saved on \(retired.rawValue) resumes at \(resumeAt.rawValue) with its answers intact")
        }

        let protocolStore = resumedSetup
        protocolStore.referenceDate = now
        let firstPeptide = handover[0]
        var renamed = firstPeptide; renamed.name = handover[1].name.uppercased()
        expect(!protocolStore.savePeptide(renamed), "Two peptides cannot share a name")
        var edited = firstPeptide; edited.amount = 250; edited.unit = .mcg; edited.schedule.kind = .daily; edited.schedule.times = [DoseTime(hour: 20, minute: 0), DoseTime(hour: 8, minute: 0), DoseTime(hour: 8, minute: 0)]
        expect(protocolStore.savePeptide(edited) && protocolStore.peptide(firstPeptide.id)?.schedule.times == [DoseTime(hour: 8, minute: 0), DoseTime(hour: 20, minute: 0)], "Saving tidies duplicate and unordered times")
        var invalid = firstPeptide; invalid.amount = -1
        expect(!protocolStore.savePeptide(invalid) && protocolStore.peptide(firstPeptide.id)?.amount == 250, "An invalid edit leaves the protocol unchanged")
        let custom = TrackedPeptide(name: "  My blend ", schedule: .every(3, at: DoseTime(hour: 9, minute: 0)), startKey: "2026-11-01")
        expect(protocolStore.savePeptide(custom) && protocolStore.peptide(custom.id)?.name == "My blend", "Custom peptides can be added")
        let requestStore = JournalStore(directory: testRoot.appendingPathComponent("peptide-requests"), arguments: [], clearCredentials: {})
        expect(requestStore.requestPeptide("  Unknown blend  ") && requestStore.requestPeptide("unknown BLEND"), "Unknown requests are trimmed and deduplicated")
        expect(!requestStore.requestPeptide("BPC-157") && !requestStore.requestPeptide(" "), "Empty and catalogue searches cannot create requests")
        expect(requestStore.journal.requestedPeptides == ["Unknown blend"] && requestStore.journal.protocolPeptides.isEmpty, "A request does not create a tracked peptide")
        let reopenedRequests = JournalStore(directory: requestStore.storageDirectory, arguments: [], clearCredentials: {})
        expect(reopenedRequests.hasRequestedPeptide("Unknown blend"), "Requests persist when the store reopens")

        let todaySlots = protocolStore.slots(on: "2026-11-01")
        let morningSlot = todaySlots.first { $0.peptide.id == firstPeptide.id && $0.time == DoseTime(hour: 8, minute: 0) }!
        let takenBefore = protocolStore.lastTakenLogEvent
        expect(protocolStore.logDose(morningSlot, at: now), "A scheduled dose logs in one tap")
        expect(protocolStore.lastTakenLogEvent == takenBefore + 1, "Saving a taken dose increments lastTakenLogEvent")
        let logged = protocolStore.journal.protocolLogs.first!
        expect(logged.amount == 250 && logged.unit == .mcg && logged.status == .taken, "One-tap logs copy the protocol's own amount")
        expect(protocolStore.logDose(protocolStore.slots(on: "2026-11-01").first { $0.id == morningSlot.id }!, status: .skipped, at: now) && protocolStore.journal.protocolLogs.count == 1 && protocolStore.journal.protocolLogs[0].status == .skipped, "Changing an answer updates the same record")
        expect(protocolStore.lastTakenLogEvent == takenBefore + 1, "Saving a skipped dose does not increment lastTakenLogEvent")
        var duplicate = DoseLog(peptideID: firstPeptide.id, dayKey: "2026-11-01", scheduledTime: DoseTime(hour: 8, minute: 0), takenAt: now)
        expect(!protocolStore.saveDose(duplicate), "A slot cannot be answered twice")
        duplicate.scheduledTime = nil; duplicate.site = .thighLeft; duplicate.note = "  Felt fine  "
        expect(protocolStore.saveDose(duplicate) && protocolStore.journal.protocolLogs.count == 2 && protocolStore.journal.protocolLogs[1].note == "Felt fine", "Extra doses can be logged with a site and note")
        expect(!protocolStore.saveDose(DoseLog(peptideID: UUID(), dayKey: "2026-11-01", takenAt: now)), "Doses for unknown peptides are rejected")
        expect(protocolStore.setPaused(firstPeptide.id, true) && !protocolStore.slots(on: "2026-11-02").contains { $0.peptide.id == firstPeptide.id }, "Paused peptides leave the schedule")
        expect(protocolStore.journal.protocolLogs.count == 2, "Pausing keeps dose history")
        expect(protocolStore.removeDose(duplicate.id) && protocolStore.journal.protocolLogs.count == 1, "Doses can be deleted")
        expect(protocolStore.removePeptide(firstPeptide.id) && protocolStore.peptide(firstPeptide.id) == nil && protocolStore.journal.protocolLogs.isEmpty, "Removing a peptide removes its history")
        do {
            let local = JournalStore(directory: testRoot.appendingPathComponent("dose-reminder-walkthrough"), arguments: [], clearCredentials: {})
            let early = calendar.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 7, minute: 45))!
            let day = DayIdentity.key(for: early)!
            local.referenceDate = early
            let time = DoseTime(hour: 8, minute: 0)
            var item = TrackedPeptide(name: "Sample schedule", schedule: .daily(at: time), startKey: day)
            item.batchExpiryKey = "2026-11-20"
            var preferences = ReminderPreferences()
            preferences.enabled = true
            expect(local.savePeptide(item), "Save the scheduled peptide used in the notification walkthrough")
            let slot = local.slots(on: day)[0]
            func planned() -> [ReminderSchedule] {
                ReminderPlanner.schedules(for: preferences, sources: local.reminderSources, now: early, calendar: calendar)
            }
            let requestID = planned()[0].id
            let destination = ReminderDestination(identifier: requestID, deliveredAt: early, calendar: calendar)!
            expect(local.slot(for: destination)?.id == slot.id, "Tapping the reminder resolves the displayed dose")
            let otherJournal = JournalStore(directory: local.storageDirectory, accountID: "other", arguments: [])
            expect(otherJournal.savePeptide(item) && otherJournal.slot(for: destination) == nil, "Even a matching restored peptide UUID cannot open another account’s notification")
            expect(planned().first?.repeats == true, "A newly scheduled peptide receives its daily reminder")
            for status in [DoseLog.Status.taken, .skipped] {
                expect(local.logDose(slot, status: status, at: early), "Save an early answer")
                expect(planned().first?.dateComponents.day == 21, "The next reminder after an early answer is tomorrow")
                let answer = local.slots(on: day)[0].log!
                expect(local.slot(for: destination)?.log?.id == answer.id, "An already delivered reminder reopens the saved answer")
                expect(local.removeDose(answer.id) && planned().first?.repeats == true, "Undo re-arms today's original reminder")
            }
            expect(local.saveDose(DoseLog(peptideID: item.id, dayKey: day, takenAt: early)) && planned().first?.repeats == true, "An extra log leaves the scheduled reminder active")
            item.doseRemindersEnabled = false
            expect(local.savePeptide(item) && planned().isEmpty && local.slots(on: day).contains(where: { !$0.isExtra }), "Silencing one peptide preserves its tracking schedule")
            expect(local.journal.batchExpiryReminderSources.count == 1, "An independent batch reminder is kept")
            let restored = try JournalBackup.decode(JournalBackup.make(from: local.journal).encoded()).restoring(into: Journal())
            expect(restored.protocolPeptides.first?.doseRemindersEnabled == false, "A restored backup preserves the person's reminder choice")
        }

        let changes = JournalStore(directory: testRoot.appendingPathComponent("protocol-changes"), arguments: [], clearCredentials: {})
        changes.referenceDate = ISO8601DateFormatter().date(from: "2026-11-20T12:00:00Z")!
        let initial = TrackedPeptide(name: "Example", schedule: .on([2], at: morning), startKey: "2026-10-01")
        expect(changes.savePeptide(initial), "Record the original Monday routine")
        let logAt = ISO8601DateFormatter().date(from: "2026-11-02T10:00:00Z")!
        let beforeChange = changes.slots(on: "2026-11-02")[0]
        expect(changes.logDose(beforeChange, at: logAt), "The original Monday is logged")
        let originalAdherence = ProtocolSchedule.adherence(from: "2026-11-01", to: "2026-11-08", peptides: changes.journal.protocolPeptides, logs: changes.journal.protocolLogs, now: changes.referenceDate)
        var thursdays = initial
        thursdays.schedule = .on([5], at: evening)
        expect(changes.savePeptide(thursdays, effectiveFrom: "2026-11-09"), "Save the effective date of the revised schedule")
        expect(changes.slots(on: "2026-11-02").first?.isTaken == true && changes.slots(on: "2026-11-05").isEmpty, "Old Monday remains scheduled and the previous Thursday stays empty")
        expect(changes.slots(on: "2026-11-09").isEmpty && changes.slots(on: "2026-11-12").first?.time == evening, "The new Thursday plan starts on its effective date")
        let unchangedAdherence = ProtocolSchedule.adherence(from: "2026-11-01", to: "2026-11-08", peptides: changes.journal.protocolPeptides, logs: changes.journal.protocolLogs, now: changes.referenceDate)
        expect(originalAdherence == unchangedAdherence && originalAdherence.taken == 1, "Changing weekdays preserves historic adherence")
        expect(changes.setPaused(initial.id, true) && changes.slots(on: "2026-11-12").count == 1 && changes.slots(on: "2026-11-26").isEmpty, "Pausing today preserves prior Thursdays")
        var intervalItem = TrackedPeptide(name: "IntervalCheck", schedule: .every(3, at: morning), startKey: "2026-11-01")
        expect(changes.savePeptide(intervalItem), "Save interval peptide")
        intervalItem.schedule.times = [evening]
        expect(changes.savePeptide(intervalItem, effectiveFrom: "2026-11-05"), "Changing only dose time on an interval peptide succeeds")
        expect(changes.peptide(intervalItem.id)?.startKey == "2026-11-01", "Changing only dose time preserves interval startKey anchor")
        intervalItem.schedule = .every(4, at: evening)
        expect(changes.savePeptide(intervalItem, effectiveFrom: "2026-11-06"), "Changing interval cadence succeeds")
        expect(changes.peptide(intervalItem.id)?.startKey == "2026-11-06", "Changing intervalDays resets interval startKey to effective day")
        #if DEBUG
        let uiFixtureComplete = JournalStore(directory: testRoot.appendingPathComponent("ui-setup-complete"), arguments: ["--setup-complete"], clearCredentials: {})
        expect(uiFixtureComplete.journal.hasCompletedAppTutorial == true && uiFixtureComplete.journal.protocolPeptides.allSatisfy { $0.schedule.kind == .daily }, "--setup-complete skips first-run tutorial and sets daily schedules")
        let uiFixtureSample = JournalStore(directory: testRoot.appendingPathComponent("ui-sample-journey"), arguments: ["--sample-journey"], clearCredentials: {})
        expect(uiFixtureSample.journal.hasCompletedAppTutorial == true, "--sample-journey skips first-run tutorial")
        #endif
        let revisedBackup = try JournalBackup.decode(JournalBackup.make(from: changes.journal).encoded()).restoring(into: Journal())
        expect(revisedBackup.protocolPeptides == changes.journal.protocolPeptides, "Schedule revisions survive backup and restore")
        let reloaded = JournalStore(directory: setupRoot, arguments: [], clearCredentials: {})
        expect(reloaded.journal.protocolPeptides == protocolStore.journal.protocolPeptides, "Protocol changes persist across launches")

        resumedSetup.resetOnboarding()
        expect(resumedSetup.setup == SetupDraft(), "Restarting setup clears every answer")
        try checkInsights(in: testRoot.appendingPathComponent("insights"), expect: expect)
        let accountChecks = try await AccountSyncTests.run(in: testRoot.appendingPathComponent("account-switching"))
        print("PASS: \(accountChecks) account isolation and backup checks")
        print("PASS: \(checks) meaningful Along domain checks")
    }
}
