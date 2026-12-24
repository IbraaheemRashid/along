import Foundation

@main struct ProtocolTests {
    static func main() async throws {
        let zone = TimeZone(secondsFromGMT: 0)!
        let now = ISO8601DateFormatter().date(from: "2026-11-04T12:00:00Z")! // Wednesday
        var checks = 0
        func expect(_ condition: Bool, _ name: String) { precondition(condition, name); checks += 1 }
        func rejects(_ name: String, _ action: () throws -> Void) {
            do { try action(); preconditionFailure("Expected rejection: \(name)") } catch { checks += 1 }
        }
        let morning = DoseTime(hour: 8, minute: 0), evening = DoseTime(hour: 20, minute: 30)

        var chatJournal = Journal()
        let chatItem = TrackedPeptide(name: "Example", schedule: .daily(at: morning), startKey: "2026-11-01")
        let otherItem = TrackedPeptide(name: "Example Plus", schedule: .daily(at: evening), startKey: "2026-11-01")
        chatJournal.peptides = [chatItem, otherItem]
        let firstChatDose = DoseLog(peptideID: chatItem.id, dayKey: "2026-11-04", takenAt: now.addingTimeInterval(-1000), site: .armLeft)
        let last = DoseLog(peptideID: otherItem.id, dayKey: "2026-11-04", takenAt: now)
        let skipped = DoseLog(peptideID: chatItem.id, dayKey: "2026-11-04", status: .skipped, takenAt: now.addingTimeInterval(-10))
        chatJournal.doseLogs = [firstChatDose, skipped, last]
        expect(AskTopic.guide("where was that?", after: .lastLogged) == .lastSite, "Chat keeps the previous dose topic")
        expect(AskTopic.guide("and for Example Plus?", after: .lastLogged) == .lastLogged, "Follow-up changes the peptide")
        expect(AskTopic.guide("how much should I inject?", after: nil) == .medical, "Dosing questions use the clinical boundary")
        expect(AskTopic.guide("What dosage of BPC-157?", after: nil) == .medical, "Dosage questions route to medical boundary")
        expect(AskTopic.guide("How much BAC water to add to a 5mg vial?", after: nil) == .medical, "Reconstitution math routes to medical before vaultHelp")
        expect(AskTopic.guide("What is the best site for my shot?", after: nil) == .medical, "Site recommendations route to medical before sitesHelp")
        expect(AskTopic.guide("I have redness and swelling", after: nil) == .medical, "Symptoms route to medical boundary")
        expect(AskTopic.guide("I missed a dose, can I double up?", after: nil) == .medical, "Missed-dose doubling routes to medical boundary")
        expect(AskTopic.guide("I’m gasping for air", after: .lastLogged) == .urgent, "Immediate breathing difficulty receives emergency guidance")
        expect(AskTopic.guide("I have chest pain and throat swelling", after: nil) == .urgent, "Chest pain and throat swelling receive emergency guidance")
        expect(AskTopic.guide("I think I have anaphylaxis", after: nil) == .urgent, "Anaphylaxis receives emergency guidance")
        expect(AskTopic.guide("capital of France?", after: nil) == .unknown, "Unrelated question stays unanswered")
        expect(AskTopic.mentionedPeptide(in: "last dose of example plus?", journal: chatJournal) == otherItem.id, "Matches full saved names")
        expect(AskTopic.lastLogged.reply(in: chatJournal, at: now).contains("was Example Plus"), "Latest taken log wins")
        expect(AskTopic.lastLogged.reply(in: chatJournal, at: now, peptideID: chatItem.id).contains("was Example,"), "Skip does not replace a taken entry")
        expect(AskTopic.lastSite.reply(in: chatJournal, at: now).contains("Arm, left"), "Last recorded site can precede the latest dose")
        expect(AskTopic.lastSite.reply(in: chatJournal, at: now, siteOfLastDose: true).contains("no site saved"), "A follow-up does not misattribute a site")
        expect(AskTopic.lastSite.reply(in: Journal(), at: now).contains("no recorded"), "Unknown site stays unknown")
        expect(AskTopic.todayLog.reply(in: chatJournal, at: now).contains("logged 2 doses and skipped 1"), "Chat reports saved counts")
        expect(AskTopic.nextScheduled.reply(in: Journal(), at: now).contains("no upcoming"), "Empty schedule stays empty")
        expect(AskTopic.inventory.reply(in: Journal(), at: now).contains("no vials"), "Empty Vault stays empty")
        for topic in AskTopic.allCases {
            expect(AskTopic.guide(topic.example, after: nil) == topic, "Each suggested question opens its own topic")
        }

        let clinicalReply = try await AskService.answer("What dose should I take?", previous: .lastLogged, online: false, accountID: nil)
        expect(clinicalReply.topic == .medical && clinicalReply.mode == .guide, "Sensitive question is handled locally before inference")
        expect(AskService.endpoint(from: [:]) == nil, "Missing Ask URL stays disabled")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "$(ALONG_ASK_URL)"]) == nil, "Unexpanded Ask URL macro stays disabled")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "https://example.com/ask"]) == nil, "Placeholder Ask URL stays disabled")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "http://api.along.app/ask"]) == nil, "Non-HTTPS Ask URL stays disabled")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "https://localhost/ask"]) == nil, "Localhost Ask URL stays disabled")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": " https://api.along.app/ask "])?.absoluteString == "https://api.along.app/ask", "Valid public HTTPS Ask URL resolves cleanly")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "https://api.along.app"])?.absoluteString == "https://api.along.app/ask", "Base HTTPS Worker URL appends /ask cleanly")
        expect(AskService.endpoint(from: ["ALONG_ASK_URL": "https://api.along.app/"])?.absoluteString == "https://api.along.app/ask", "Trailing-slash base Worker URL appends /ask cleanly")

        // Schedules
        expect(ProtocolSchedule.weekday(of: "2026-11-04") == 4, "Day keys resolve to the right weekday")
        func phrase(_ dayKey: String) -> String {
            let slot = DoseSlot(peptide: chatItem, dayKey: dayKey, time: morning, log: nil)
            return ProtocolSchedule.phrase((slot, morning.date(on: dayKey)!), today: "2026-11-04")
        }
        expect(phrase("2026-11-04").hasPrefix("Today at ") && phrase("2026-11-05").hasPrefix("Tomorrow at "), "Near doses are named, not dated")
        expect(phrase("2026-11-10").hasPrefix("Tuesday at ") && phrase("2026-11-11").contains("11"), "A weekday is only used while it can't be mistaken for today's")
        expect(ProtocolSchedule.days(from: "2026-10-30", to: "2026-11-04") == 5, "Day differences cross month boundaries")
        expect(ProtocolSchedule.key("2026-12-31", adding: 1) == "2027-01-01", "Day keys roll over the year")
        var daily = TrackedPeptide(name: "BPC-157", amount: 250, unit: .mcg, schedule: .daily(at: morning), startKey: "2026-11-01")
        daily.schedule.times = [evening, morning]
        expect(ProtocolSchedule.isDue(daily, on: "2026-11-04") && !ProtocolSchedule.isDue(daily, on: "2026-10-31"), "Daily peptides are due from their start date only")
        let weekly = TrackedPeptide(name: "Tirzepatide", amount: 2.5, unit: .mg, schedule: .on([4], at: morning), startKey: "2026-10-01")
        expect(ProtocolSchedule.isDue(weekly, on: "2026-11-04") && !ProtocolSchedule.isDue(weekly, on: "2026-11-05"), "Weekday schedules follow the chosen days")
        let interval = TrackedPeptide(name: "TB-500", schedule: .every(3, at: morning), startKey: "2026-11-01")
        expect(ProtocolSchedule.isDue(interval, on: "2026-11-04") && !ProtocolSchedule.isDue(interval, on: "2026-11-05") && ProtocolSchedule.isDue(interval, on: "2026-11-07"), "Interval schedules count from the start date")
        var planPreview = SetupDraft.example(at: .plan)
        planPreview.compounds = ["BPC-157"]
        planPreview.frequency = .varies
        planPreview.peptideSchedules = ["BPC-157": .every(3, at: morning)]
        let shown = planPreview.previewWeek(starting: "2026-12-30")
        expect(shown.count == 7 && shown.filter(\.scheduled).map(\.key) == ["2026-12-30", "2027-01-02", "2027-01-05"], "Setup preview starts on today's date and respects intervals across year boundaries")
        planPreview.frequency = .later
        expect(planPreview.previewWeek(starting: "2026-12-30").allSatisfy { !$0.scheduled }, "Deferring scheduling never previews a dose")
        let rest = PlannedBreak(startKey: "2026-11-03", endKey: "2026-11-05")
        let interrupted = interval.replacingBreak(nil, with: rest)!
        expect(!ProtocolSchedule.isDue(interrupted, on: "2026-11-04") && ProtocolSchedule.isDue(interrupted, on: "2026-11-07"), "Breaks do not shift interval schedules")
        let resting = daily.replacingBreak(nil, with: rest)!
        expect(["2026-11-03","2026-11-04","2026-11-05"].allSatisfy { !ProtocolSchedule.isDue(resting, on: $0) }, "A break includes its first and last day")
        let loggedOnBreak = DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: morning, takenAt: now)
        let remainingRecords = ProtocolSchedule.slots(on: loggedOnBreak.dayKey, peptides: [resting, weekly], logs: [loggedOnBreak])
        expect(remainingRecords.count == 2 && remainingRecords.contains { $0.log == loggedOnBreak } && remainingRecords.contains { $0.peptide.id == weekly.id && !$0.isExtra }, "One peptide's break keeps existing logs and other schedules")
        expect(ProtocolSchedule.adherence(from: rest.startKey, to: rest.endKey, peptides: [resting], logs: [loggedOnBreak], now: now, timeZone: zone).due == 0, "Breaks do not add scheduled obligations")
        expect(ProtocolSchedule.nextDose(after: now, peptides: [resting], logs: [], timeZone: zone)?.slot.dayKey == "2026-11-06", "Next due skips a planned break")
        let earlier = PlannedBreak(startKey: "2026-11-02", endKey: "2026-11-02")
        expect(resting.replacingBreak(nil, with: earlier)?.plannedBreaks == [earlier, rest], "Separate breaks are sorted")
        expect(resting.replacingBreak(nil, with: rest) == nil && resting.replacingBreak(earlier, with: nil) == nil, "Overlaps and stale edits are rejected")
        expect(resting.replacingBreak(rest, with: earlier)?.plannedBreaks == [earlier] && resting.replacingBreak(rest, with: nil) == daily, "Editing and removing a break leave the original plan intact")
        expect(!PlannedBreak(startKey: "2026-11-07", endKey: "2026-11-03").isValid && !PlannedBreak(startKey: "2026-02-31", endKey: "2026-03-01").isValid, "Inverted and impossible dates fail validation")
        var overlap = daily
        overlap.plannedBreaks = [rest, rest]
        expect(!overlap.isValid, "Overlapping breaks are rejected on restore")
        let roundTripBreak = try JSONDecoder().decode(TrackedPeptide.self, from: JSONEncoder().encode(resting))
        expect(roundTripBreak == resting && roundTripBreak.plannedBreak(on: "2026-11-04") == rest, "Breaks survive serialization")

        var paused = daily; paused.id = UUID(); paused.isPaused = true
        expect(!ProtocolSchedule.isDue(paused, on: "2026-11-04"), "Paused peptides are never due")

        expect(DoseSchedule.on([2, 4, 6], at: morning).isValid && !DoseSchedule.on([], at: morning).isValid, "Specific-day schedules need at least one day")
        expect(!DoseSchedule.every(1, at: morning).isValid && !DoseSchedule(kind: .daily, times: []).isValid, "Schedules need a time and a real interval")
        expect(!DoseSchedule(kind: .daily, times: [morning, morning]).isValid, "Duplicate dose times are rejected")
        expect(!DoseSchedule.daily(at: DoseTime(hour: 24, minute: 0)).isValid, "Impossible times are rejected")
        expect(DoseSchedule.on(Set(1...7), at: morning).summary == "Every day", "Seven chosen days read as every day")

        expect(TrackedPeptide(name: "Custom blend", startKey: "2026-11-01").isValid, "A dose amount is optional: the app never fills one in")
        expect(!TrackedPeptide(name: "  ", startKey: "2026-11-01").isValid, "Blank names are rejected")
        expect(!TrackedPeptide(name: "X", amount: -1, startKey: "2026-11-01").isValid && !TrackedPeptide(name: "X", amount: .nan, startKey: "2026-11-01").isValid, "Invalid amounts are rejected")
        expect(!TrackedPeptide(name: "X", startKey: "2026-13-01").isValid, "Invalid start dates are rejected")
        var withBatch = TrackedPeptide(name: "BPC-157", startKey: "2026-11-01")
        withBatch.batchExpiryKey = "2026-12-01"
        expect(withBatch.isValid && withBatch.batchExpiryOffset(from: "2026-11-04") == 27, "Batch expiry is tracked as a civil day offset")
        withBatch.batchExpiryKey = "2026-13-40"
        expect(!withBatch.isValid, "Invalid batch expiry keys are rejected")
        let ref = Peptide.reference(for: "Semaglutide")
        expect(ref.researchAttention >= 90 && Peptide.reference(for: "Unknown blend").practicalUse <= 40, "Reference bands cover known and custom peptides")
        expect(PeptideReference.disclaimer.lowercased().contains("not medical advice"), "Reference copy stays non-clinical")

        // Colours
        expect((8...10).contains(PeptideColor.allCases.count), "A small, distinct set of swatches")
        expect(Set(PeptideColor.allCases.map { "\($0.rgb)" }).count == PeptideColor.allCases.count, "Every swatch is a different colour")
        // Peptides saved before colours were editable keep their category's colour by name.
        let categoryColors: [(String, PeptideColor)] = [
            ("GLP-1", .blue), ("GLP-1 / GIP", .blue), ("Recovery", .green), ("Skin", .pink), ("GH secretagogue", .purple),
            ("Longevity", .orange), ("Metabolic", .orange), ("Cognitive", .indigo), ("Sleep", .indigo),
            ("Immune", .graphite), ("Custom", .graphite),
        ]
        for (category, color) in categoryColors {
            expect(PeptideColor.default(for: category) == color, "\(category) keeps its original colour")
        }
        expect(PeptideColor.default(for: "Unknown") == .graphite, "Uncategorised peptides default to graphite")
        expect(PeptideColor.distinct(for: "Recovery", among: []) == nil, "The first peptide in a category keeps the category's colour")
        let second = PeptideColor.distinct(for: "Recovery", among: [.green, .blue])
        expect(second != nil && second != .green && second != .blue, "A second one from the same category gets a free colour")
        expect(PeptideColor.distinct(for: "Recovery", among: PeptideColor.allCases) == nil, "With every colour in use the category's own returns")
        expect(Peptide.popular.count == 12 && Set(Peptide.popular.map(\.name)).count == 12, "Every shortcut in setup exists in the library")
        let legacyJSON = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"BPC-157","unit":"mcg","schedule":{"kind":"daily","weekdays":[],"intervalDays":2,"times":[{"hour":8,"minute":0}]},"startKey":"2026-11-01","isPaused":false,"note":"","isSample":false}"#
        let legacyPeptide = try JSONDecoder().decode(TrackedPeptide.self, from: Data(legacyJSON.utf8))
        expect(legacyPeptide.color == nil && legacyPeptide.displayColor == .green, "Peptides saved before colours keep their category colour")
        var tealPeptide = TrackedPeptide(name: "BPC-157", startKey: "2026-11-01"); tealPeptide.color = .teal
        let tealRoundTrip = try JSONDecoder().decode(TrackedPeptide.self, from: JSONEncoder().encode(tealPeptide))
        expect(tealRoundTrip.color == .teal && tealRoundTrip.displayColor == .teal && tealRoundTrip.isValid, "A chosen colour survives a round trip and wins over the default")

        var sample = SyringeSample()
        expect(sample.reading == .empty, "No initial sample amount")
        sample.amountText = "0,5"
        expect(sample.reading == .inRange(milligrams: 0.5, volume: 0.1, marks: 10), "A typed amount moves the sample plunger")
        sample.changeUnit(to: .mcg)
        expect(sample.amountText == "500" && sample.reading == .inRange(milligrams: 0.5, volume: 0.1, marks: 10), "Changing unit preserves quantity")
        for mark in 0...SyringeSample.capacity {
            sample.move(to: mark)
            let volume = Decimal(mark) / 100
            expect(sample.reading == .inRange(milligrams: volume * 5, volume: volume, marks: Decimal(mark)), "Every sample mark round-trips")
        }
        sample.changeUnit(to: .mg)
        sample.amountText = "0.525"
        expect(sample.reading == .inRange(milligrams: 0.525, volume: 0.105, marks: 10.5), "Typed amounts between marks remain exact")
        sample.amountText = "2.51"
        expect(sample.reading == .overCapacity, "Oversized entries are not drawn on the sample barrel")
        for invalid in ["-1", "1 mg", "1.0.2", "NaN", "1e2", "."] {
            sample.amountText = invalid
            expect(sample.reading == .invalid, "Invalid sample input clears the mark")
        }

        // Slots, adherence and next dose
        let peptides = [daily, weekly, interval, paused]
        var logs = [
            DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: morning, takenAt: now.addingTimeInterval(-4 * 3600), amount: 250, unit: .mcg, site: .abdomenLeft, spot: InjectionSpot(id: "abdomen.left.lower.2")),
            DoseLog(peptideID: weekly.id, dayKey: "2026-11-04", scheduledTime: morning, status: .skipped, takenAt: now.addingTimeInterval(-3 * 3600)),
            DoseLog(peptideID: interval.id, dayKey: "2026-11-04", takenAt: now.addingTimeInterval(-3600)),
        ]
        let today = ProtocolSchedule.slots(on: "2026-11-04", peptides: peptides, logs: logs)
        expect(today.count == 5, "Today lists every scheduled time plus extra doses")
        expect(today.filter(\.isExtra).count == 1 && today.first(where: \.isExtra)?.peptide.id == interval.id, "An unscheduled log appears as an extra dose")
        expect(today.first { $0.peptide.id == interval.id && !$0.isExtra }?.log == nil, "An extra dose does not answer a scheduled slot")
        expect(today.first?.time == morning && today.last?.time == evening, "Slots are ordered by time")
        expect(today.first { $0.peptide.id == daily.id && $0.time == morning }?.isTaken == true, "Logs match their scheduled slot")

        let week = ProtocolSchedule.adherence(from: "2026-11-01", to: "2026-11-04", peptides: peptides, logs: logs, now: now, timeZone: zone)
        // Daily: 3 days × 2 times + today's morning = 7; weekly: Wednesday morning = 1; interval: 1st and 4th = 2.
        expect(week.due == 10 && week.taken == 1 && week.skipped == 1 && week.unlogged == 8, "Adherence counts only slots whose time has passed")
        expect(ProtocolSchedule.adherence(from: "2026-11-05", to: "2026-11-01", peptides: peptides, logs: logs, now: now).due == 0, "An inverted range counts nothing")
        expect(Adherence().fraction == nil, "No due doses means no adherence score, not zero")

        let next = ProtocolSchedule.nextDose(after: now, peptides: peptides, logs: logs, timeZone: zone)
        expect(next?.slot.peptide.id == daily.id && next?.slot.time == evening, "The next dose is the first unanswered future slot")
        logs.append(DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: evening, takenAt: now))
        let tomorrow = ProtocolSchedule.nextDose(after: now, peptides: peptides, logs: logs, timeZone: zone)
        expect(tomorrow?.slot.dayKey == "2026-11-05" && tomorrow?.slot.time == morning, "An early log moves the next dose to tomorrow")
        expect(ProtocolSchedule.nextDose(after: now, peptides: [paused], logs: [], timeZone: zone) == nil, "A paused protocol has no next dose")
        let open = TrackedPeptide(name: "BPC-157", schedule: .daily(at: morning), startKey: "2026-11-01")
        func line(_ logs: [DoseLog]) -> String? { ProtocolSchedule.nextLine(for: open, logs: logs, now: now, timeZone: zone) }
        expect(line([]) == "Today at \(morning.text), not logged yet", "A dose still open today is never skipped over for tomorrow's")
        expect(line([DoseLog(peptideID: open.id, dayKey: "2026-11-04", scheduledTime: morning, status: .skipped, takenAt: now)])?.hasPrefix("Next: Tomorrow at ") == true, "Once today is answered, tomorrow is next")
        expect(ProtocolSchedule.nextLine(for: paused, logs: [], now: now, timeZone: zone) == nil, "A paused peptide has nothing next")

        // One tap on a reminder, a widget or by voice saves "taken now"
        do {
            func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
                DayIdentity.calendar(in: zone).date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
            }
            var slot = DoseSlot(peptide: open, dayKey: "2026-12-23", time: DoseTime(hour: 23, minute: 30), log: nil)
            expect(slot.canLogAsNow(at(23, 7, 0), timeZone: zone) && slot.canLogAsNow(at(23, 23, 59), timeZone: zone), "Any time on its own day can be logged as now")
            expect(slot.canLogAsNow(at(24, 0, 20), timeZone: zone) && !slot.canLogAsNow(at(24, 7, 0), timeZone: zone), "A late dose answered after midnight counts as now, but not the morning after")
            slot.time = DoseTime(hour: 8, minute: 0)
            expect(!slot.canLogAsNow(at(24, 0, 20), timeZone: zone), "Yesterday morning's dose needs its own time")
            slot.time = nil
            expect(!slot.canLogAsNow(at(24, 0, 20), timeZone: zone), "An extra dose from another day does too")
        }

        expect(ProtocolSchedule.lastSite(for: daily.id, logs: logs) == .abdomenLeft, "The last injection site is remembered")
        expect(ProtocolSchedule.suggestedSite(after: .abdomenLeft) == .abdomenRight && ProtocolSchedule.suggestedSite(after: .gluteRight) == .abdomenLeft, "Site rotation cycles through every site")
        expect(ProtocolSchedule.suggestedSite(after: nil) == .abdomenLeft, "The first site defaults to the start of the cycle")
        let heat = ProtocolSchedule.siteHeat(logs: logs, peptideID: daily.id)
        expect(heat.count(for: .abdomenLeft) == 1 && heat.intensity(for: .abdomenLeft) == 1, "Site heat reflects logged pin locations")
        expect(InjectionSite.gluteLeft.isBack && !InjectionSite.abdomenLeft.isBack, "Glute sites sit on the back face of the body map")

        // Exact spots from the 3D picker
        expect(InjectionSpot.all.count == 52, "The picker offers 16 abdomen spots and 36 sided spots")
        expect(Set(InjectionSpot.all.map(\.id)).count == InjectionSpot.all.count, "Spot ids are unique")
        expect(InjectionSpot.all.allSatisfy { InjectionSpot(id: $0.id) == $0 }, "Every spot id round-trips")
        for bad in ["", "abdomen.left.3", "abdomen.left.middle.1", "ventroglute.left.lower.1", "ventroglute.up.1", "ventroglute.left.4",
                    "ventroglute.left.0", "ventroglute.left.02", "elbow.left.1", "delt.left.1.extra"] {
            expect(InjectionSpot(id: bad) == nil, "Rejects spot id '\(bad)'")
        }
        let lowerLeft = InjectionSpot(id: "abdomen.left.lower.3")!
        expect(lowerLeft.title == "Abdomen · Lower left · Spot 3" && lowerLeft.shortTitle == "L abdomen, lower #3", "Abdomen spots name their quadrant")
        let vg = InjectionSpot(id: "ventroglute.right.2")!
        expect(vg.title == "Ventroglute · Right · Spot 2" && vg.shortTitle == "R ventroglute #2" && vg.areaID == "ventroglute.right", "Sided spots name their side")
        expect(lowerLeft.legacySite == .abdomenLeft && vg.legacySite == .gluteRight && InjectionSpot(id: "tricep.left.1")!.legacySite == .armLeft,
               "Spots map onto the original eight sites")
        expect(try JSONDecoder().decode(InjectionSpot.self, from: try JSONEncoder().encode(vg)) == vg, "Spots encode as their id")
        expect(ProtocolSchedule.lastSpot(for: daily.id, logs: logs)?.id == "abdomen.left.lower.2", "The last exact spot is remembered")
        let spotHeat = ProtocolSchedule.spotHeat(logs: logs, peptideID: daily.id)
        expect(spotHeat.count(for: InjectionSpot(id: "abdomen.left.lower.2")!) == 1 && spotHeat.count(for: lowerLeft) == 0, "Spot heat counts exact spots")
        expect(spotHeat.historyText(for: lowerLeft, now: now) == "Not in your recent logs", "Unused spots read as not recent, never as advice")

        // Health analytics (pure; no HealthKit)
        expect(HealthAnalytics.recoveryScore(sleep: 8, hrv: 80, resting: 50) == 100, "Ideal recovery inputs saturate at 100")
        expect(HealthAnalytics.activityScore(steps: 5_000, energy: 250, exercise: 15).map { abs($0 - 50) < 0.1 } == true, "Half-target activity lands near 50")
        let rising = HealthAnalytics.project([40, 50, 60, 70], startKey: "2026-11-04", days: 3)
        expect(rising.end.map { $0 > 70 } == true && rising.points.count == 3, "Projection continues an upward series")
        let preview = HealthAnalytics.previewSnapshot(todayKey: "2026-11-22", days: 14)
        expect(preview.days.count == 14 && preview.hasAnyMetric, "Preview Health snapshots fill wearable-style series")
        let insight = HealthAnalytics.insight(from: preview, goals: [.weightLoss], window: 14, todayKey: "2026-11-22")
        expect(insight.overallScore != nil && !insight.series.isEmpty, "Insights blend activity and recovery into chart series")
        expect(insight.headline.lowercased().contains("weight") || insight.detail.lowercased().contains("preview"), "Goal-aware copy stays non-clinical")

        expect(!DoseLog(peptideID: daily.id, dayKey: "2026-11-09", takenAt: now).isValid(now: now), "Future dose days are rejected")
        expect(!DoseLog(peptideID: daily.id, dayKey: "2026-10-20", takenAt: now).isValid(now: now), "Implausible dayKey far from takenAt is rejected")
        expect(!DoseLog(peptideID: daily.id, dayKey: "2026-11-04", takenAt: now, note: String(repeating: "a", count: 501)).isValid(now: now), "Oversized dose notes are rejected")

        // Persistence and backup
        var journal = Journal()
        journal.startDate = now.addingTimeInterval(-86400 * 10)
        journal.peptides = [daily, weekly, interval]
        journal.doseLogs = logs
        let stored = try JSONDecoder().decode(Journal.self, from: try JSONEncoder().encode(journal))
        expect(stored.peptides == journal.peptides && stored.doseLogs == journal.doseLogs, "Protocols survive the journal file round trip")
        let legacy = try JSONDecoder().decode(Journal.self, from: try JSONEncoder().encode(Journal()))
        expect(legacy.peptides == nil && legacy.doseLogs == nil, "Journals saved before the tracker still open")

        let archive = try JournalBackup.make(from: journal, now: now, timeZone: zone)
        let data = try archive.encoded(now: now)
        let restored = try JournalBackup.decode(data, now: now).restoring(into: Journal(), now: now)
        expect(restored.peptides == journal.peptides && restored.doseLogs == journal.doseLogs, "Backups preserve peptides and every dose")
        let archivedPeptides = ((try JSONSerialization.jsonObject(with: data) as! [String: Any])["content"] as! [String: Any])["peptides"] as! [[String: Any]]
        expect(archivedPeptides.allSatisfy { $0["color"] == nil } && restored.peptides?.allSatisfy { $0.color == nil } == true,
               "A backup without colours (as made before this change) imports and keeps following defaults")
        var coloured = journal; coloured.peptides?[1].color = .yellow
        let colouredRestored = try JournalBackup.decode(try JournalBackup.make(from: coloured, now: now, timeZone: zone).encoded(now: now), now: now)
            .restoring(into: Journal(), now: now)
        expect(colouredRestored.peptides?[1].color == .yellow && colouredRestored.peptides?[0].color == nil, "Backups preserve chosen colours")

        let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        func rejectContent(_ name: String, _ change: (inout [String: Any]) -> Void) {
            rejects(name) {
                var value = raw, body = value["content"] as! [String: Any]
                change(&body); value["content"] = body
                _ = try JournalBackup.decode(try JSONSerialization.data(withJSONObject: value), now: now)
            }
        }
        func editPeptide(_ change: @escaping (inout [String: Any]) -> Void) -> (inout [String: Any]) -> Void {
            { body in var list = body["peptides"] as! [[String: Any]]; change(&list[0]); body["peptides"] = list }
        }
        func editLog(_ change: @escaping (inout [String: Any]) -> Void) -> (inout [String: Any]) -> Void {
            { body in var list = body["doseLogs"] as! [[String: Any]]; change(&list[0]); body["doseLogs"] = list }
        }
        rejectContent("unknown peptide field", editPeptide { $0["recommendedDose"] = 5 })
        rejectContent("unknown schedule field", editPeptide { var s = $0["schedule"] as! [String: Any]; s["cycle"] = 8; $0["schedule"] = s })
        rejectContent("invalid schedule", editPeptide { var s = $0["schedule"] as! [String: Any]; s["times"] = []; $0["schedule"] = s })
        rejectContent("duplicate weekdays", editPeptide { var s = $0["schedule"] as! [String: Any]; s["weekdays"] = [2, 2]; $0["schedule"] = s })
        rejectContent("unknown dose unit", editPeptide { $0["unit"] = "drops" })
        rejectContent("negative amount", editPeptide { $0["amount"] = -2 })
        rejectContent("unknown peptide colour", editPeptide { $0["color"] = "chartreuse" })
        rejectContent("non-string peptide colour", editPeptide { $0["color"] = 3 })
        rejectContent("orphaned dose", editLog { $0["peptideID"] = UUID().uuidString })
        rejectContent("unknown injection site", editLog { $0["site"] = "elbow" })
        rejectContent("unknown injection spot", editLog { $0["spot"] = "abdomen.left.middle.1" })
        rejectContent("non-string injection spot", editLog { $0["spot"] = 4 })
        rejectContent("future dose", editLog { $0["dayKey"] = "2026-12-01" })
        rejectContent("duplicate dose ID") { body in
            var list = body["doseLogs"] as! [[String: Any]]
            list[1]["id"] = list[0]["id"]; body["doseLogs"] = list
        }
        rejectContent("a slot answered twice") { body in
            var list = body["doseLogs"] as! [[String: Any]]
            var copy = list[0]; copy["id"] = UUID().uuidString; list.append(copy); body["doseLogs"] = list
        }
        rejectContent("sample doses in a real archive") { body in
            var list = body["doseLogs"] as! [[String: Any]]
            list[0]["isSample"] = true; body["doseLogs"] = list
        }

        // Protocol-aware rolling adherence
        let utcCalendar = DayIdentity.calendar(in: zone)
        let weeklyGLP1 = TrackedPeptide(name: "Tirzepatide", amount: 2.5, unit: .mg, schedule: .on([4], at: morning), startKey: "2026-10-01")
        let weeklyDose = DoseLog(
            peptideID: weeklyGLP1.id,
            dayKey: "2026-11-04",
            scheduledTime: morning,
            takenAt: now,
            amount: 2.5,
            unit: .mg,
            site: .abdomenLeft
        )
        let weeklyDay1 = ProtocolAdherence(peptides: [weeklyGLP1], logs: [weeklyDose], todayKey: "2026-11-04", calendar: utcCalendar)
        expect(weeklyDay1.recordedThisWeek == 1 && weeklyDay1.scheduledThisWeek == 1 && weeklyDay1.totalDueThisWeek == 1, "Once-weekly GLP-1 records 1 of 1 on dose day")
        expect(weeklyDay1.isOnPlanThisWeek && weeklyDay1.weeksOnPlan == 1 && weeklyDay1.weeksRecorded == 1, "Once-weekly GLP-1 is on plan immediately after logging")

        let weeklyDay2 = ProtocolAdherence(peptides: [weeklyGLP1], logs: [weeklyDose], todayKey: "2026-11-05", calendar: utcCalendar)
        expect(weeklyDay2.recordedThisWeek == 1 && weeklyDay2.scheduledThisWeek == 1 && weeklyDay2.isOnPlanThisWeek, "Once-weekly GLP-1 stays on plan on day 2 and never resets on rest days")

        let weeklyDay7 = ProtocolAdherence(peptides: [weeklyGLP1], logs: [weeklyDose], todayKey: "2026-11-10", calendar: utcCalendar)
        expect(weeklyDay7.recordedThisWeek == 1 && weeklyDay7.scheduledThisWeek == 1 && weeklyDay7.isOnPlanThisWeek, "Once-weekly GLP-1 stays on plan throughout the entire 7-day cycle")

        let weeklyNextCycle = ProtocolAdherence(peptides: [weeklyGLP1], logs: [weeklyDose], todayKey: "2026-11-11", calendar: utcCalendar)
        expect(weeklyNextCycle.recordedThisWeek == 0 && weeklyNextCycle.scheduledThisWeek == 1 && !weeklyNextCycle.isOnPlanThisWeek, "Next week's due dose opens a fresh rolling window")
        expect(weeklyNextCycle.weeksOnPlan == 1 && weeklyNextCycle.weeksRecorded == 1 && weeklyNextCycle.totalTakenDoses == 1, "Prior on-plan week and cumulative counts never vanish")

        let sundayGLP1 = TrackedPeptide(name: "Semaglutide", amount: 1.0, unit: .mg, schedule: .on([1], at: morning), startKey: "2026-10-01")
        let sundayDose = DoseLog(peptideID: sundayGLP1.id, dayKey: "2026-11-01", scheduledTime: morning, takenAt: now.addingTimeInterval(-3 * 86400))
        let mondayCheck = ProtocolAdherence(peptides: [sundayGLP1], logs: [sundayDose], todayKey: "2026-11-02", calendar: utcCalendar)
        expect(mondayCheck.recordedThisWeek == 1 && mondayCheck.scheduledThisWeek == 1 && mondayCheck.isOnPlanThisWeek, "Sunday weekly shot stays on plan on Monday across calendar week boundary")

        let dailyBPC = TrackedPeptide(name: "BPC-157", amount: 250, unit: .mcg, schedule: .daily(at: morning), startKey: "2026-10-20")
        let sitesCycle: [InjectionSite] = [.abdomenLeft, .abdomenRight, .thighLeft, .thighRight, .abdomenLeft]
        var dailyLogs: [DoseLog] = []
        for offset in 0..<5 {
            let key = ProtocolSchedule.key("2026-11-04", adding: -offset)!
            dailyLogs.append(DoseLog(
                peptideID: dailyBPC.id,
                dayKey: key,
                scheduledTime: morning,
                takenAt: now.addingTimeInterval(Double(-offset) * 86400),
                amount: 250,
                unit: .mcg,
                site: sitesCycle[offset]
            ))
        }
        let dailyPartial = ProtocolAdherence(peptides: [dailyBPC], logs: dailyLogs, todayKey: "2026-11-04", calendar: utcCalendar)
        expect(dailyPartial.recordedThisWeek == 5 && dailyPartial.scheduledThisWeek == 7 && dailyPartial.totalDueThisWeek == 7, "Daily peptide tracks recordedThisWeek / scheduledThisWeek accurately")
        expect(!dailyPartial.isOnPlanThisWeek && dailyPartial.distinctLoggedDays == 5 && dailyPartial.distinctPinSites == 4, "Partial daily week is not yet on plan and tracks distinct pin sites")

        for offset in 5..<7 {
            let key = ProtocolSchedule.key("2026-11-04", adding: -offset)!
            dailyLogs.append(DoseLog(
                peptideID: dailyBPC.id,
                dayKey: key,
                scheduledTime: morning,
                takenAt: now.addingTimeInterval(Double(-offset) * 86400),
                amount: 250,
                unit: .mcg,
                site: .armLeft
            ))
        }
        let dailyFull = ProtocolAdherence(peptides: [dailyBPC], logs: dailyLogs, todayKey: "2026-11-04", calendar: utcCalendar)
        expect(dailyFull.recordedThisWeek == 7 && dailyFull.scheduledThisWeek == 7 && dailyFull.isOnPlanThisWeek && dailyFull.weeksOnPlan == 1, "Logging all 7 daily slots marks the week on plan")

        let unscheduledPeptide = TrackedPeptide(name: "Custom", schedule: .unscheduled, startKey: "2026-11-01")
        let unscheduledAdherence = ProtocolAdherence(peptides: [unscheduledPeptide, paused], logs: [], todayKey: "2026-11-04", calendar: utcCalendar)
        expect(unscheduledAdherence.scheduledThisWeek == 0 && !unscheduledAdherence.isOnPlanThisWeek, "Unscheduled and paused peptides have zero scheduled slots")

        // Weekly summary & clinician export
        let oldDose = DoseLog(
            peptideID: weeklyGLP1.id,
            dayKey: "2026-10-20",
            scheduledTime: morning,
            takenAt: now.addingTimeInterval(-15 * 86400),
            amount: 2.5,
            unit: .mg,
            site: .gluteRight,
            note: "Old note outside 7-day window"
        )
        let notedWeeklyDose = DoseLog(
            peptideID: weeklyGLP1.id,
            dayKey: "2026-11-04",
            scheduledTime: morning,
            takenAt: now,
            amount: 2.5,
            unit: .mg,
            site: .abdomenLeft,
            note: "Mild fatigue after evening walk"
        )
        let recentJournalNote = JournalNote(dateKey: "2026-11-03", text: "Slept deeply after dinner", peptideID: dailyBPC.id)
        let oldJournalNote = JournalNote(dateKey: "2026-10-15", text: "Should not appear in weekly summary", peptideID: nil)
        let summary = WeeklyProtocolSummary(
            peptides: [weeklyGLP1, dailyBPC],
            logs: [oldDose, notedWeeklyDose, dailyLogs[0], dailyLogs[1]],
            journalNotes: [oldJournalNote, recentJournalNote],
            todayKey: "2026-11-04"
        )
        expect(summary.takenCount == 3 && summary.noteCount == 2 && !summary.dateRangeLabel.isEmpty, "Weekly summary counts only the last 7 days of doses and notes")
        expect(summary.byPeptide.count == 2 && summary.byPeptide[0].name == "Tirzepatide" && summary.byPeptide[0].count == 1 && summary.byPeptide[0].latestAmount == "2.5 mg", "Weekly summary groups counts and latest amounts by peptide")
        expect(summary.byPeptide[1].name == "BPC-157" && summary.byPeptide[1].count == 2 && summary.byPeptide[1].latestAmount == "250 mcg", "Weekly summary captures multi-dose peptide totals")
        expect(summary.sitesUsed.contains("Abdomen, left") && !summary.sitesUsed.contains("Glute, right"), "Weekly summary lists only sites used within the 7-day window")

        let redactedExport = summary.exportText(includeNotes: false)
        expect(!redactedExport.contains("Mild fatigue after evening walk"), "Export with includeNotes: false redacts dose notes")
        expect(!redactedExport.contains("Slept deeply after dinner"), "Export with includeNotes: false redacts standalone notes")
        expect(!redactedExport.contains("Old note outside 7-day window"), "Export excludes notes outside the 7-day window")
        expect(redactedExport.contains("Tirzepatide") && redactedExport.contains("2.5 mg") && redactedExport.contains("Abdomen, left"), "Redacted export preserves factual dose and site records")
        expect(redactedExport.contains("Personal log exported from Along. For record-keeping only — not medical advice."), "Redacted export includes required non-medical footer")

        let fullExport = summary.exportText(includeNotes: true)
        expect(fullExport.contains("Mild fatigue after evening walk") && fullExport.contains("Slept deeply after dinner"), "Export with includeNotes: true includes recent personal notes")
        expect(!fullExport.contains("Should not appear in weekly summary"), "Export with includeNotes: true excludes notes older than 7 days")
        expect(fullExport.contains("Personal log exported from Along. For record-keeping only — not medical advice."), "Full export includes required non-medical footer")

        let sampleLog = DoseLog(peptideID: weeklyGLP1.id, dayKey: "2026-11-04", takenAt: now, isSample: true)
        let sampleSummary = WeeklyProtocolSummary(peptides: [weeklyGLP1], logs: [sampleLog], todayKey: "2026-11-04")
        expect(sampleSummary.containsSampleData && sampleSummary.exportText(includeNotes: false).lowercased().contains("sample"), "Sample data exports conspicuously disclose preview data")

        var unknown = notedWeeklyDose
        unknown.amount = nil
        unknown.vialID = UUID()
        var legacySkip = unknown
        legacySkip.id = UUID(); legacySkip.status = .skipped; legacySkip.amount = 91; legacySkip.site = .gluteRight
        let scoped = WeeklyProtocolSummary(peptides: [weeklyGLP1, dailyBPC], logs: [unknown, legacySkip, dailyLogs[0]],
                                           journalNotes: [recentJournalNote], todayKey: "2026-11-04", period: .month, peptideID: weeklyGLP1.id)
        let detailed = scoped.exportText(includeNotes: false, includeTimeline: true)
        expect(scoped.startKey == "2026-10-06" && scoped.takenCount == 1 && scoped.skippedCount == 1 && scoped.noteCount == 2, "Inclusive 30-day scope isolates the chosen peptide and notes")
        expect(scoped.byPeptide.first?.latestAmount == "" && !detailed.contains("mg") && !detailed.contains("Glute"), "No plan amount or legacy skipped details in history")
        expect(detailed.contains("Dose history") && detailed.contains("Skipped") && !detailed.contains("BPC-157") && !detailed.contains("fatigue") && !detailed.contains(unknown.vialID!.uuidString), "Timeline keeps notes and vial IDs private")
        expect(!scoped.exportText(includeNotes: true).contains("Dose history"), "History is opt-in separately from notes")
        let quarter = WeeklyProtocolSummary(peptides: [], logs: [], todayKey: "2026-11-04", period: .quarter)
        expect(quarter.startKey == "2026-08-07", "Inclusive 90-day history")
        let inventory = AskTopic.inventory.reply(in: Journal.sample(now: now), at: now)
        expect(inventory.contains("2 mixed, 5 unmixed") && inventory.contains("1 open, 2 unopened"), "Ask reports on-hand stock only")

        var book = Journal()
        expect(JournalMedals(book).items.count == 15 && JournalMedals(book).next?.id == "days1", "An empty journal starts on the first page")
        var skip = DoseLog(peptideID: daily.id, dayKey: "2025-12-31", status: .skipped, takenAt: now)
        skip.site = .armLeft
        book.doseLogs = [skip, skip]
        expect(JournalMedals(book).earned.map(\.id) == ["days1"], "A recorded skip counts once, ignoring legacy site details")
        book.notes = ["2026-08-12", "2025-12-31", "2026-01-01", "2026-01-01"].map { JournalNote(dateKey: $0, text: "Test") }
        let pages = JournalMedals(book)
        expect(pages.earned.map(\.id) == ["days1", "days3", "notes1"], "Duplicates and multiple entry types never multiply days")
        expect(pages.items.first { $0.id == "days3" }?.earnedKey == "2026-08-12", "A long break preserves credit and dates use chronological order")
        expect(pages.items.first { $0.id == "weeks4" }?.progress == 2, "ISO week spanning New Year counts once")
        expect(pages.next?.id == "notes5", "Next milestone tracks the closest goal")
        var samplePage = firstChatDose
        samplePage.isSample = true
        book.doseLogs = [samplePage]
        book.notes = nil
        expect(JournalMedals(book).earned.isEmpty, "Fictional records give no personal credit")
        book.hasSampleData = true
        book.notes = [JournalNote(dateKey: "2026-01-01", text: "Private")]
        expect(JournalMedals(book).earned.map(\.id) == ["days1", "site"], "Sample medals only reflect sample records")
        book = Journal()
        book.notes = (0..<100).map { JournalNote(dateKey: ProtocolSchedule.key("2026-11-04", adding: -7 * $0)!, text: "Weekly reflection") }
        let fullBook = JournalMedals(book)
        expect(fullBook.earned.count == 12 && fullBook.next == nil, "All journal milestones are attainable with notes alone")
        expect(fullBook.earned.allSatisfy { $0.progress == $0.target && $0.fraction == 1 }, "Completed medal progress is capped")

        var goalBook = Journal()
        goalBook.startDate = now.addingTimeInterval(-10 * 86_400)
        goalBook.setupProfile = SetupDraft.example(at: .paywall)
        goalBook.showWeight = true
        func reading(_ kg: Double, _ daysAgo: Int, sample: Bool = false) -> WeightEntry {
            let date = now.addingTimeInterval(-Double(daysAgo) * 86_400)
            return WeightEntry(date: date, kilograms: kg, isSample: sample, dateKey: DayIdentity.key(for: date, timeZone: zone))
        }
        goalBook.weights = [reading(80, 11), reading(80, 7, sample: true), reading(84.2, 4), reading(86.3, 1), reading(88.4, 9)]
        var goals = JournalMedals(goalBook)
        expect(goals.weightGoal?.bestPercent == 50 && goals.earned.map(\.id) == ["goal25", "goal50"], "Only real readings since the plan count for its milestones")
        expect(abs((goals.weightGoal?.current ?? 0) - 0.25) < 0.0001 && goals.next?.id == "goal100", "The latest reading and historical milestones are separate")
        expect(goals.earned.last?.earnedKey == "2026-10-31", "Goal credit uses first crossing by recorded day")
        goalBook.weights += [reading(80, 2), reading(79, 0)]
        goals = JournalMedals(goalBook)
        expect(goals.weightGoal?.current == 1 && goals.earned.count == 3 && goals.earned.last?.earnedKey == "2026-11-02", "Passing a personal goal gives no extra credit")
        goalBook.setupProfile?.targetKg = 88.4
        expect(JournalMedals(goalBook).weightGoal?.maintaining == true && JournalMedals(goalBook).earned.isEmpty, "Maintenance has no directional targets")
        goalBook.setupProfile?.targetKg = 90
        goalBook.weights = [reading(89.2, 0)]
        expect(JournalMedals(goalBook).weightGoal?.bestPercent == 50, "A higher personal goal uses its own direction")
        goalBook.setupProfile?.quickSetup = true
        expect(JournalMedals(goalBook).weightGoal == nil, "Quick setup never promotes a draft target")
        goalBook.setupProfile?.quickSetup = false
        goalBook.setupProfile?.hasChosenTarget = false
        expect(JournalMedals(goalBook).weightGoal == nil, "No invented default weight goal")
        goalBook.setupProfile?.hasChosenTarget = true
        goalBook.showWeight = false
        expect(JournalMedals(goalBook).weightGoal == nil && JournalMedals(goalBook).earned.isEmpty, "Hiding weight also hides its medals")

        print("PASS: \(checks) protocol checks")
    }
}
