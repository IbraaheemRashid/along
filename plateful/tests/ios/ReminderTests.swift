import Foundation

@MainActor private final class FakeReminderClient: ReminderClient {
    var permission: ReminderPermission = .notDetermined
    var requestedPermission: ReminderPermission = .authorized
    var pending: Set<String> = []
    var delivered: [String: Date] = [:]
    var requestCount = 0
    var replaceCount = 0
    var removeCount = 0
    var failPermission = false
    var failAfterFirstSchedule = false
    var pretendSuccessWithoutScheduling = false
    var holdNextReplace = false
    var inFlightReplace: CheckedContinuation<Void, Never>?
    enum Failure: Error { case expected }
    func state() async -> ReminderSystemState { ReminderSystemState(permission: permission, pendingIDs: pending) }
    func requestPermission() async throws -> Bool {
        requestCount += 1
        if failPermission { throw Failure.expected }
        permission = requestedPermission
        return permission.canSchedule
    }
    func replace(with schedules: [ReminderSchedule]) async throws {
        replaceCount += 1
        if holdNextReplace {
            holdNextReplace = false
            await withCheckedContinuation { inFlightReplace = $0 }
        }
        pending = pending.filter { !ReminderStore.isPlannedReminder($0) }
        if pretendSuccessWithoutScheduling { return }
        for schedule in schedules {
            pending.insert(schedule.id)
            if failAfterFirstSchedule { throw Failure.expected }
        }
    }
    func remove(_ ids: Set<String>) async { pending.subtract(ids) }
    func clearDelivered(where isDone: (String, Date) -> Bool) async { delivered = delivered.filter { !isDone($0.key, $0.value) } }
    func removeAllAlongReminders() async {
        removeCount += 1
        pending = pending.filter { !ReminderStore.isAlongReminder($0) }
        delivered = [:]
    }
}

@main struct ReminderTests {
    @MainActor static func main() async throws {
        var checks = 0
        func expect(_ condition: Bool, _ name: String) { precondition(condition, name); checks += 1 }
        let suiteName = "along-reminder-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var preferences = ReminderPreferences()
        expect(!preferences.isEnabled && ReminderPlanner.schedules(for: preferences).isEmpty, "Reminders default off")
        let suggested = ReminderPreferences.suggestion(onboardingChoice: "Evening", reflectionDay: 4)
        expect(suggested.dailyHour == 19 && suggested.weeklyDay == 4 && !suggested.isEnabled, "Onboarding seeds time without granting consent")

        let daily = DoseReminderSource(id: "pep-a", name: "BPC-157", amountText: "250 mcg", cadence: .daily, times: [.init(hour: 8, minute: 0), .init(hour: 20, minute: 0)])
        let weekly = DoseReminderSource(id: "pep-b", name: "Tirzepatide", amountText: "2.5 mg", cadence: .weekdays([2, 4, 6]), times: [.init(hour: 8, minute: 0)])
        preferences.enabled = true
        let planned = ReminderPlanner.schedules(for: preferences, sources: [daily, weekly])
        expect(planned.count == 5, "Daily twice plus three weekday times")
        expect(planned.filter { $0.repeats }.count == 5, "Calendar-repeating schedules for daily and weekday cadences")
        expect(planned.allSatisfy { $0.id.hasPrefix(ReminderPlanner.idPrefix) }, "IDs stay in the Along dose namespace")
        expect(planned.allSatisfy { $0.dateComponents.timeZone == nil }, "Schedules do not pin a timezone")
        let copy = planned.map { $0.title + " " + $0.body }.joined(separator: " ").lowercased()
        expect(!["glp", "weight", "medication", "streak", "missed", "injection"].contains(where: copy.contains), "Lock-screen copy contains no guilt or clinical claims")
        expect(copy.contains("bpc-157") && copy.contains("250 mcg"), "Title names the peptide and amount the person set")

        let start = "2026-01-01"
        let interval = DoseReminderSource(id: "pep-c", name: "Custom", amountText: nil, cadence: .interval(days: 3, startKey: start), times: [.init(hour: 9, minute: 30)])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 12))!
        let oneshots = ReminderPlanner.schedules(for: preferences, sources: [interval], now: now, calendar: calendar)
        expect(oneshots.count == ReminderPlanner.intervalHorizon && oneshots.allSatisfy { !$0.repeats }, "Interval peptides pre-schedule upcoming one-shot reminders")
        expect(oneshots.first?.dateComponents.hour == 9 && oneshots.first?.dateComponents.minute == 30, "Interval reminders keep the chosen clock time")

        var holiday = daily
        holiday.excludedDays = ["2026-01-03"..."2026-01-05"]
        let selectedDays = ReminderPlanner.schedules(for: preferences, sources: [holiday], now: now, calendar: calendar)
        expect(selectedDays.count == ReminderPlanner.intervalHorizon && selectedDays.allSatisfy { !$0.repeats }, "A future break replaces daily repeating notifications with dated reminders")
        expect(selectedDays.first?.dateComponents.day == 2 && selectedDays.dropFirst().first?.dateComponents.day == 6, "Both boundary days are excluded and the preceding unanswered time is preserved")
        holiday.excludedDays = ["2025-12-18"..."2026-01-01"]
        expect(ReminderPlanner.schedules(for: preferences, sources: [holiday], now: now, calendar: calendar).allSatisfy(\.repeats), "Past breaks return to repeating alerts")
        var holidayWeek = weekly
        holidayWeek.excludedDays = ["2026-01-05"..."2026-01-05"]
        expect(ReminderPlanner.schedules(for: preferences, sources: [holidayWeek], now: now, calendar: calendar).first?.dateComponents.day == 7, "Specific weekdays resume on the next selected weekday")
        var holidayInterval = interval
        holidayInterval.excludedDays = ["2026-01-02"..."2026-01-05"]
        expect(ReminderPlanner.schedules(for: preferences, sources: [holidayInterval], now: now, calendar: calendar).first?.dateComponents.day == 7, "Interrupting an interval preserves its original anchor")
        holiday.excludedDays = ["2026-01-02"..."2028-12-31"]
        let resumed = ReminderPlanner.schedules(for: preferences, sources: [holiday], now: now, calendar: calendar)
        expect(resumed.count == ReminderPlanner.intervalHorizon && resumed.first?.dateComponents.year == 2029, "Long breaks cannot consume the reminder search budget")

        var answered = daily
        answered.answeredMinutes = ["2026-01-02": [1200]]
        let afterEarlyLog = ReminderPlanner.schedules(for: preferences, sources: [answered], now: now, calendar: calendar)
        expect(afterEarlyLog.first?.dateComponents.day == 3 && afterEarlyLog.first?.dateComponents.hour == 8, "An early answer suppresses only its occurrence")
        expect(afterEarlyLog.contains { $0.dateComponents.day == 3 && $0.dateComponents.hour == 20 }, "The same time tomorrow remains scheduled")
        answered.answeredMinutes = [:]
        expect(ReminderPlanner.schedules(for: preferences, sources: [answered], now: now, calendar: calendar).allSatisfy(\.repeats), "Undo restores the original recurring reminders")

        let id = UUID()
        let prefix = ReminderPlanner.idPrefix + "device_" + id.uuidString
        let routed = ReminderDestination(identifier: prefix + ".i2026-1-1.480", deliveredAt: now, calendar: calendar)
        expect(routed?.dayKey == "2026-01-01" && routed?.minutes == 480 && routed?.peptideID == id && routed?.profile == "device", "A dated tap carries its intended day and journal")
        expect(ReminderDestination(identifier: prefix + ".daily.480", deliveredAt: now, calendar: calendar)?.dayKey == "2026-01-02", "A recurring tap uses the delivery day")
        expect(ReminderDestination(identifier: ReminderPlanner.idPrefix + id.uuidString + ".daily.480", deliveredAt: now) == nil, "Legacy unowned notifications cannot cross journals")

        // One name per dose, shared by reminders, snoozes and the widget
        let dose = ReminderDestination(profile: "device", peptideID: id, minutes: 480, dayKey: "2026-01-05")
        let muchLater = calendar.date(byAdding: .day, value: 3, to: now)!
        expect(ReminderDestination(identifier: dose.identifier, deliveredAt: muchLater, calendar: calendar) == dose
               && ReminderDestination(identifier: dose.snoozeIdentifier, deliveredAt: muchLater, calendar: calendar) == dose,
               "A snoozed reminder still opens the dose it came from, days later")
        expect(ReminderStore.isAlongReminder(dose.snoozeIdentifier) && !ReminderStore.isPlannedReminder(dose.snoozeIdentifier), "A snooze is Along's, but never counted as a planned reminder")
        var waiting = DoseReminderSource(id: dose.sourceID, name: "BPC-157", amountText: "250 mcg", cadence: .daily, times: [.init(hour: 8, minute: 0)])
        waiting.openMinutes = ["2026-01-05": [480]]
        expect(dose.isWaiting(in: [waiting]) && !dose.isWaiting(in: []), "A snooze matters only while its peptide is on the plan")
        waiting.openMinutes = ["2026-01-05": [540]]
        expect(!dose.isWaiting(in: [waiting]), "A dose moved to another time no longer needs its old snooze")
        waiting.openMinutes = [:]
        expect(!dose.isWaiting(in: [waiting]), "Nor does an answered dose")

        // What stays on the Lock Screen
        do {
            let morning = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 8))!
            let other = ReminderDestination(profile: "device", peptideID: UUID(), minutes: 480, dayKey: "2026-01-05")
            var second = DoseReminderSource(id: other.sourceID, name: "Tirzepatide", amountText: nil, cadence: .daily, times: [.init(hour: 8, minute: 0)])
            second.openMinutes = ["2026-01-05": [480]]
            func isDone(_ name: String, after wait: TimeInterval = 300, _ sources: [DoseReminderSource]) -> Bool {
                ReminderDestination.isDone(name, deliveredAt: morning, sources: sources, now: morning.addingTimeInterval(wait), calendar: calendar)
            }
            expect(isDone(dose.identifier, [waiting, second]) && !isDone(other.identifier, [waiting, second]), "Logging one of two doses due together keeps the other's reminder")
            expect(isDone(ReminderPlanner.idPrefix + dose.sourceID + ".daily.480", [waiting]) && !isDone(ReminderPlanner.idPrefix + other.sourceID + ".daily.480", [second]),
                   "The same holds for a repeating reminder")
            expect(!isDone(other.snoozeIdentifier, [waiting, second]), "A delivered snooze also waits for its dose")
            expect(isDone(other.identifier, [waiting]) && isDone(other.identifier, after: 25 * 3600, [waiting, second]), "A removed peptide's reminder and yesterday's both clear")
            let vaultDate = ReminderPlanner.batchPrefix + "vault.2026-01-05.d0"
            expect(!isDone(vaultDate, []) && isDone(vaultDate, after: 24 * 3600, []), "Logging a dose leaves today's discard-date reminder")
        }

        // Hidden names
        var discreet = preferences
        discreet.isPrivate = true
        discreet.vaultDates = true
        let hiddenPlans = ReminderPlanner.schedules(for: discreet, sources: [daily, weekly], batchExpiries: [
            BatchExpiryReminderSource(id: "batch-b", name: "BPC-157", expiryKey: "2026-01-10"),
            BatchExpiryReminderSource(id: "vault.2026-01-10", name: "Vault", expiryKey: "2026-01-10", isVaultDate: true),
        ], now: now, calendar: calendar)
        let unsaved = ReminderPlanner.notSaved(answering: hiddenPlans[0].title)
        let hidden = (hiddenPlans.map { $0.title + " " + $0.body } + [unsaved.title + " " + unsaved.body]).map { $0.lowercased() }
        expect(hidden.count > 5 && !hidden.contains { text in ["bpc", "tirzepatide", "mcg", "mg", "dose", "vial", "batch", "vault", "discard", "peptide"].contains(where: text.contains) },
               "Hidden reminders never say what they are about, even when logging fails")
        expect(ReminderPlanner.notSaved(answering: "BPC-157").title == "That dose wasn’t logged", "A failed log is said plainly otherwise")
        expect(try JSONDecoder().decode(ReminderPreferences.self, from: JSONEncoder().encode(discreet)) == discreet, "Hiding names persists")

        var futureDaily = daily
        futureDaily.startKey = "2026-01-08"
        var futureWeekly = weekly
        futureWeekly.startKey = "2026-01-08"
        for (source, firstDay) in [(futureDaily, 8), (futureWeekly, 9)] {
            let upcoming = ReminderPlanner.schedules(for: preferences, sources: [source], now: now, calendar: calendar)
            expect(upcoming.count == ReminderPlanner.intervalHorizon && upcoming.allSatisfy { !$0.repeats },
                   "Future starts use dated notifications until the schedule becomes active")
            expect(upcoming.first?.dateComponents.day == firstDay, "The first reminder respects the start date and weekday")
        }
        let later = calendar.date(byAdding: .day, value: 900, to: now)!
        let laterPlans = ReminderPlanner.schedules(for: preferences, sources: [interval], now: later, calendar: calendar)
        expect(laterPlans.count == ReminderPlanner.intervalHorizon, "A long-running interval continues after 900 days")
        let firstLater = calendar.date(from: laterPlans[0].dateComponents)!
        let startDate = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        expect(firstLater > later && calendar.dateComponents([.day], from: startDate, to: firstLater).day!.isMultiple(of: 3),
               "The original interval anchor survives rolling the reminder window forward")

        let batch = BatchExpiryReminderSource(id: "batch-a", name: "BPC-157", expiryKey: "2026-01-10")
        let discard = BatchExpiryReminderSource(id: "vault.2026-01-10", name: "Private", expiryKey: batch.expiryKey, isVaultDate: true)
        expect(ReminderPlanner.schedules(for: preferences, batchExpiries: [discard], now: now, calendar: calendar).isEmpty, "Existing consent does not enable Vault alerts")
        var opted = preferences
        opted.vaultDates = true
        let alerts = ReminderPlanner.schedules(for: opted, batchExpiries: [discard], now: now, calendar: calendar)
        expect(alerts.count == 1 && alerts[0].dateComponents.day == 10 && alerts[0].dateComponents.hour == 9 && !alerts[0].repeats, "One alert on the exact discard date")
        expect(alerts[0].title == "Along" && !alerts[0].body.contains("Private"), "Discard notifications contain no supply identity")
        expect(ReminderPlanner.schedules(for: opted, batchExpiries: [discard], now: now.addingTimeInterval(20 * 86400), calendar: calendar).isEmpty, "Past discard dates never fire")
        expect(try JSONDecoder().decode(ReminderPreferences.self, from: JSONEncoder().encode(opted)) == opted, "Discard opt-in persists")
        let batchPlans = ReminderPlanner.schedules(for: preferences, batchExpiries: [batch], now: now, calendar: calendar)
        expect(batchPlans.count == 3 && batchPlans.allSatisfy { !$0.repeats }, "Batch expiry schedules lead days before the marked date")
        expect(batchPlans.allSatisfy { $0.id.hasPrefix(ReminderPlanner.batchPrefix) }, "Batch reminder IDs stay in their own namespace")
        expect(batchPlans.allSatisfy { $0.dateComponents.hour == ReminderPlanner.batchHour }, "Batch reminders fire at the fixed morning hour")
        let batchCopy = batchPlans.map { $0.title + " " + $0.body }.joined(separator: " ").lowercased()
        expect(batchCopy.contains("batch") && !batchCopy.contains("dose"), "Batch copy talks about the vial date, not dosing")

        // Cap under iOS's 64 pending-notification limit, prioritizing repeating schedules over one-shots.
        let many = (0..<40).map { DoseReminderSource(id: "p\($0)", name: "P\($0)", amountText: nil, cadence: .weekdays(Set(1...7)), times: [.init(hour: 8, minute: 0)]) }
        expect(ReminderPlanner.schedules(for: preferences, sources: many).count == ReminderPlanner.maximumSchedules, "Planner never exceeds the reserved notification budget")
        let fiveIntervals = (0..<5).map { DoseReminderSource(id: "int\($0)", name: "I\($0)", amountText: nil, cadence: .interval(days: 2, startKey: "2026-01-01"), times: [.init(hour: 8, minute: 0)]) }
        let weeklyRepeating = DoseReminderSource(id: "wk-keep", name: "Weekly", amountText: nil, cadence: .weekdays([7]), times: [.init(hour: 21, minute: 0)])
        let prioritized = ReminderPlanner.schedules(for: preferences, sources: fiveIntervals + [weeklyRepeating], now: now, calendar: calendar)
        expect(prioritized.count == ReminderPlanner.maximumSchedules && prioritized.contains { $0.id.contains("wk-keep") && $0.repeats }, "Repeating schedules survive capping ahead of one-shot interval notifications")

        var invalid = preferences; invalid.dailyMinute = 60
        expect(!invalid.isValid && ReminderPlanner.schedules(for: invalid, sources: [daily]).isEmpty, "Invalid persisted times never schedule")
        expect(try JSONDecoder().decode(ReminderPreferences.self, from: JSONEncoder().encode(preferences)) == preferences, "Valid preferences survive persistence")
        let legacy = try JSONDecoder().decode(ReminderPreferences.self, from: Data("{\"dailyEnabled\":true,\"dailyHour\":7,\"dailyMinute\":0,\"weeklyEnabled\":false,\"weeklyDay\":1,\"weeklyHour\":19,\"weeklyMinute\":0}".utf8))
        expect(legacy.enabled && legacy.dailyHour == 7, "Legacy daily toggle maps onto the dose reminder switch")

        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London")!
        let beforeDST = ISO8601DateFormatter().date(from: "2026-03-28T20:00:00Z")!
        let dailyOnly = ReminderPlanner.schedules(for: preferences, sources: [DoseReminderSource(id: "d", name: "X", amountText: nil, cadence: .daily, times: [.init(hour: 7, minute: 35)])])
        let next = london.nextDate(after: beforeDST, matching: dailyOnly[0].dateComponents, matchingPolicy: .nextTime)!
        expect(london.component(.hour, from: next) == 7 && london.component(.minute, from: next) == 35, "Local schedule preserves the chosen clock time after DST")
        let dstInterval = DoseReminderSource(id: "dst-int", name: "Interval", amountText: nil, cadence: .interval(days: 3, startKey: "2026-03-27"), times: [.init(hour: 9, minute: 0)])
        let dstPlans = ReminderPlanner.schedules(for: preferences, sources: [dstInterval], now: beforeDST, calendar: london)
        expect(dstPlans.first?.dateComponents.month == 3 && dstPlans.first?.dateComponents.day == 30 && dstPlans.first?.dateComponents.hour == 9, "Interval reminders preserve exact civil-day spacing across DST spring-forward")

        let fake = FakeReminderClient()
        let store = ReminderStore(defaults: defaults, client: fake, arguments: [])
        expect(fake.requestCount == 0 && fake.replaceCount == 0, "Construction never asks permission or schedules")
        await store.refresh()
        expect(fake.requestCount == 0 && fake.replaceCount == 0 && !store.isScheduled, "Refresh is read-only")
        expect(await store.save(preferences, sources: [daily, weekly]), "Explicit save can request permission and schedule")
        expect(fake.requestCount == 1 && store.isScheduled && store.preferences == preferences, "Only a verified scheduled request is shown as active")
        expect(fake.pending.count == 5, "Pending IDs match the planned dose reminders")
        let reloaded = ReminderStore(defaults: defaults, client: fake, arguments: [])
        expect(reloaded.preferences == preferences && reloaded.hasSavedPreferences, "Saved preferences survive restart")
        expect(await reloaded.sync(sources: [daily, weekly]) && reloaded.isScheduled && fake.requestCount == 1, "Sync reschedules without prompting again")
        let silentClient = FakeReminderClient()
        let silentStore = ReminderStore(defaults: defaults, client: silentClient, arguments: [])
        expect(!(await silentStore.sync(sources: [daily])) && silentClient.requestCount == 0, "Background sync never triggers an unsolicited permission prompt")
        let futureBatch = BatchExpiryReminderSource(id: "batch-only", name: "BPC-157", expiryKey: "2099-01-10")
        expect(await store.save(preferences, sources: [], batchExpiries: [futureBatch]) && store.isScheduled && !store.statusText.contains("Add a peptide"), "Batch-only reminders report as scheduled")
        expect(await store.save(preferences, sources: [daily, weekly]) && fake.requestCount == 1, "A second save with authorization does not ask again")

        let owned = ReminderDestination(profile: "device", peptideID: UUID(), minutes: 480, dayKey: "2099-01-05")
        var snoozed = DoseReminderSource(id: owned.sourceID, name: "BPC-157", amountText: nil, cadence: .daily, times: [.init(hour: 8, minute: 0)])
        snoozed.openMinutes = ["2099-01-05": [480]]
        fake.pending.insert(owned.snoozeIdentifier)
        _ = await store.sync(sources: [snoozed])
        expect(fake.pending.contains(owned.snoozeIdentifier) && store.isScheduled, "Replanning keeps a snooze that is still waiting")
        snoozed.openMinutes = [:]
        _ = await store.sync(sources: [snoozed])
        expect(!fake.pending.contains(owned.snoozeIdentifier) && store.isScheduled, "Logging the dose clears its snooze")
        expect(await store.save(preferences, sources: [daily, weekly]), "Back to the usual plan")

        fake.holdNextReplace = true
        let earlierProfile = Task { await store.sync(sources: [daily]) }
        while fake.inFlightReplace == nil { await Task.yield() }
        _ = await store.sync(sources: [])
        fake.inFlightReplace?.resume()
        _ = await earlierProfile.value
        for _ in 0..<1000 where !fake.pending.isEmpty { await Task.yield() }
        expect(fake.pending.isEmpty, "Sign-out clears the old profile’s notifications even during an earlier update")

        fake.failAfterFirstSchedule = true
        expect(!(await store.save(preferences, sources: [daily, weekly])), "Partial scheduling failures are reported")
        expect(fake.pending.isEmpty && !store.isScheduled && store.preferences == preferences && store.message != nil, "Partial schedules are removed and failed settings are not published")
        fake.failAfterFirstSchedule = false
        fake.pretendSuccessWithoutScheduling = true
        expect(!(await store.save(preferences, sources: [daily])) && !store.isScheduled, "Reported success without pending requests is not mistaken for delivery readiness")
        fake.pretendSuccessWithoutScheduling = false
        fake.permission = .denied
        let requestCount = fake.requestCount
        expect(!(await store.save(preferences, sources: [daily])) && fake.requestCount == requestCount, "Denied permission routes to Settings without repeated prompts")
        expect(await store.save(ReminderPreferences()) && fake.requestCount == requestCount, "Turning off never asks permission")
        expect(!store.preferences.isEnabled && fake.pending.isEmpty, "Off removes only Along reminders and updates preferences")
        var namesHidden = store.suggestedPreferences()
        namesHidden.isPrivate = true
        expect(await store.save(namesHidden) && store.preferences.isPrivate && !store.preferences.isEnabled && fake.requestCount == requestCount,
               "Names can be hidden from widgets and Siri with reminders off, without asking for notifications")
        expect(await store.save(ReminderPreferences()) && !store.preferences.isPrivate, "And shown again")
        fake.permission = .quiet
        expect(await store.save(preferences, sources: [daily]) && store.isScheduled && store.statusText.contains("quietly"), "Quiet authorization remains useful and is disclosed accurately")
        let clock = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let todayKey = String(format: "%04d-%02d-%02d", clock.year!, clock.month!, clock.day!)
        let pair = (0..<2).map { _ in ReminderDestination(profile: "device", peptideID: UUID(), minutes: 0, dayKey: todayKey) }
        var due = pair.map { DoseReminderSource(id: $0.sourceID, name: "X", amountText: nil, cadence: .daily, times: [.init(hour: 0, minute: 0)]) }
        due[1].openMinutes = [todayKey: [0]]
        fake.delivered = [pair[0].identifier: .now, pair[1].identifier: .now]
        expect(await store.sync(sources: due) && Set(fake.delivered.keys) == [pair[1].identifier], "Re-planning after a log clears that dose's notification and no other")
        fake.pending.insert("unrelated.notification")
        expect(await store.reset() && !store.hasSavedPreferences && fake.pending == ["unrelated.notification"], "Deletion clears reminder preferences and Along requests without touching unrelated notifications")

        for flag in ["--ui-testing", "--onboarding-step", "--review-onboarding", "--setup-step", "--setup-complete", "--sample-journey", "--reset-demo"] {
            let isolatedClient = FakeReminderClient()
            let disabled = ReminderStore(defaults: defaults, client: isolatedClient, arguments: [flag])
            await disabled.refresh()
            expect(!(await disabled.save(preferences, sources: [daily])) && !disabled.deliveryEnabled && isolatedClient.requestCount == 0 && isolatedClient.replaceCount == 0, "\(flag) is unable to deliver real notifications")
        }
        let explicitDisabled = ReminderStore(defaults: defaults, client: fake, deliveryEnabled: false, arguments: [])
        expect(!explicitDisabled.deliveryEnabled && !explicitDisabled.hasSavedPreferences, "Dev sandbox can explicitly disable delivery without reading real preferences")
        defaults.set(Data("broken".utf8), forKey: "along.reminders.preferences.v1")
        let corrupt = ReminderStore(defaults: defaults, client: fake, arguments: [])
        let corruptSaved = await corrupt.save(preferences, sources: [daily])
        expect(corrupt.message != nil && !corruptSaved, "Unreadable settings do not enable reminders")
        expect(await corrupt.save(ReminderPreferences()) && corrupt.message == "Dose reminders are off.", "Explicit off recovers unreadable reminder settings")
        print("PASS: \(checks) reminder checks; all system interactions mocked")
    }
}
