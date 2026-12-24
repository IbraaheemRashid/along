import Foundation

/// What the widget is told, and what it and Siri say at a given moment. Nothing
/// here touches WidgetKit, App Intents or shared storage.
@main struct WidgetTests {
    static func main() throws {
        var checks = 0
        func expect(_ condition: Bool, _ name: String) { precondition(condition, name); checks += 1 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let zone = calendar.timeZone
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 11) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }
        let now = at(4, 9, 30) // Wednesday
        let morning = DoseTime(hour: 8, minute: 0), evening = DoseTime(hour: 20, minute: 0)

        var daily = TrackedPeptide(name: "BPC-157", schedule: .daily(at: morning), startKey: "2026-11-01")
        daily.schedule.times = [morning, evening]
        daily.amount = 250
        daily.unit = .mcg
        let weekly = TrackedPeptide(name: "Tirzepatide", schedule: DoseSchedule(kind: .weekdays, weekdays: [6], times: [morning]), startKey: "2026-11-01")
        var journal = Journal()
        journal.peptides = [daily, weekly]
        journal.doseLogs = [
            DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: morning, takenAt: at(4, 8, 4), amount: 300, unit: .mcg),
            DoseLog(peptideID: daily.id, dayKey: "2026-11-04", takenAt: at(4, 9)),
        ]
        func snapshot(isPrivate: Bool = false, at date: Date = now) -> AlongWidgetSnapshot {
            AlongWidgetSnapshot(journal: journal, profile: "device", isPrivate: isPrivate, now: date, timeZone: zone)
        }

        // Today
        let open = snapshot()
        let current = open.moment(at: now, calendar: calendar)
        expect(open.days.count == AlongWidgetSnapshot.horizon && open.days[0].key == "2026-11-04", "Two weeks travel with the widget, starting today")
        expect(current.phase == .due && current.recorded == 1 && current.today.count == 2, "An extra dose never counts towards the plan")
        expect(current.today[0].amount == "300 mcg" && current.today[1].amount == "250 mcg", "A recorded dose shows what was taken, a planned one what is planned")
        expect(current.next?.at == at(4, 20) && current.nextDay == nil, "The next dose is the first one today without a record")
        expect(open.moment(at: at(4, 23), calendar: calendar).next?.at == at(4, 20), "A dose whose time has passed can still be logged")

        // The dose can be found again from the widget
        let routed = ReminderDestination(identifier: current.next!.id, deliveredAt: at(9, 9), calendar: calendar)
        expect(routed == ReminderDestination(profile: "device", peptideID: daily.id, minutes: 1200, dayKey: "2026-11-04"), "A widget button names one exact dose, whenever it is tapped")

        // Midnight, without opening the app
        let next = open.moment(at: at(5, 0, 1), calendar: calendar)
        expect(next.phase == .due && next.recorded == 0 && next.today.count == 2 && next.next?.at == at(5, 8), "A new day starts empty without opening the app")
        expect(open.moment(at: at(18, 9), calendar: calendar).phase == .unknown, "Past two weeks the widget asks for a visit instead of guessing")
        expect(open.moment(at: at(3, 9), calendar: calendar).phase == .unknown, "A clock set back never shows another day's plan as today's")
        let friday = open.moment(at: at(6, 7), calendar: calendar)
        expect(friday.today.map(\.name) == ["BPC-157", "Tirzepatide", "BPC-157"], "Doses are listed in time order")

        // Finished, resting and empty
        journal.doseLogs?.append(DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: evening, status: .skipped, takenAt: at(4, 9, 10)))
        let done = snapshot().moment(at: now, calendar: calendar)
        expect(done.phase == .done && done.nextDay == "Tomorrow" && done.today[1].isSkipped, "A skipped dose is an answer, and tomorrow is next")
        journal.peptides = [weekly]
        journal.doseLogs = []
        let rest = snapshot().moment(at: now, calendar: calendar)
        expect(rest.phase == .rest && rest.nextDay == "Friday" && rest.fraction == nil, "A day off points to the next planned day")
        expect(rest.upcoming.count == 2 && rest.upcoming[1].day != "Friday" && rest.upcoming[1].day.contains("13"), "Next week's dose shows its date, not a second Friday")
        var resting = weekly
        resting.isPaused = true
        journal.peptides = [resting]
        expect(snapshot().moment(at: now, calendar: calendar).phase == .noPlan, "A paused peptide plans nothing")
        expect(AlongWidgetSnapshot(days: []).moment(at: now, calendar: calendar).phase == .unknown, "Nothing saved is unknown, not a day off")

        // Privacy
        journal.peptides = [daily, weekly]
        let quiet = snapshot(isPrivate: true)
        let stored = String(decoding: try JSONEncoder().encode(quiet), as: UTF8.self)
        expect(!stored.contains("BPC") && !stored.contains("Tirzepatide") && !stored.contains("mcg") && !stored.contains("tint"), "A private widget is never given a name, an amount or a colour")
        expect(quiet.moment(at: now, calendar: calendar).today.count == 2, "A private widget still knows the times")
        expect(try JSONDecoder().decode(AlongWidgetSnapshot.self, from: JSONEncoder().encode(snapshot())) == snapshot(), "The plan survives storage")
        journal.hasSampleData = true
        expect(snapshot().isSample && AlongWidgetSnapshot.example(now: now, calendar: calendar).isSample, "Sample entries are always marked")

        // Clock changes and redraws
        let changes = open.changes(after: now, calendar: calendar)
        expect(changes.first == now && changes.dropFirst().allSatisfy { calendar.component(.hour, from: $0) == 0 } && changes == changes.sorted(), "It redraws itself at each midnight")
        journal.hasSampleData = false
        journal.peptides = [TrackedPeptide(name: "BPC-157", schedule: .daily(at: morning), startKey: "2026-03-01")]
        let spring = snapshot(at: at(28, 9, month: 3))
        expect(spring.days[1].doses[0].at == at(29, 8, month: 3), "8:00 stays 8:00 when the clocks change")

        // Siri
        func time(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)) }
        func says(_ plan: AlongWidgetSnapshot?, _ date: Date) -> String { SpokenPlan.next(plan, at: date, calendar: calendar) }
        func due(_ plan: AlongWidgetSnapshot?, _ date: Date) -> [AlongWidgetDose] { SpokenPlan.due(in: plan, at: date, calendar: calendar) }
        journal.peptides = [daily, weekly]
        journal.doseLogs = [DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: morning, takenAt: at(4, 8, 4))]
        let plan = snapshot(), hidden = snapshot(isPrivate: true)
        expect(says(plan, now) == "Next is BPC-157, 250 mcg at \(time(at(4, 20))).", "It says what's next, with the person's own amount")
        expect(says(plan, at(4, 21)) == "BPC-157, 250 mcg, planned for \(time(at(4, 20))), isn’t logged yet.", "A dose whose time has passed is open, never missed")
        expect(due(plan, at(4, 12)).isEmpty && SpokenPlan.nothingDue(plan, at: at(4, 12), calendar: calendar).hasPrefix("Nothing is due yet. Next is BPC-157"), "“Log my dose” at noon never logs tonight's early")
        expect(due(plan, at(4, 19, 15)).map(\.at) == [at(4, 20)] && due(plan, at(4, 23)).count == 1, "It can be logged from an hour before, or late")
        let both = due(plan, at(6, 7, 30))
        expect(says(plan, at(6, 7, 30)) == "Next are BPC-157 and Tirzepatide at \(time(at(6, 8))).", "Doses at the same time are read together")
        let choices = SpokenPlan.choices(both, calendar: calendar)
        expect(choices.map(\.label) == ["BPC-157", "Tirzepatide", "All of them"] && choices.last?.doses == both, "Several due at once: it asks, and offers all of them")
        expect(SpokenPlan.choices(due(plan, at(6, 20)).filter { $0.name == "BPC-157" }, calendar: calendar).map(\.label)
               == ["BPC-157 at \(time(at(6, 8)))", "BPC-157 at \(time(at(6, 20)))", "All of them"], "The same peptide twice is told apart by time")
        expect(says(hidden, now) == "Your next dose is at \(time(at(4, 20)))." && SpokenPlan.choices(due(hidden, at(6, 7, 30)), calendar: calendar).isEmpty,
               "Hidden names are never spoken, and two it can't tell apart are left to the app")
        expect(SpokenPlan.logged([both[0]], asked: 1) == "Logged BPC-157, 250 mcg." && SpokenPlan.logged(due(hidden, at(6, 7, 30)), asked: 2) == "Logged 2 doses.", "It repeats back what was saved")
        expect(SpokenPlan.logged([], asked: 1).contains("wasn’t logged") && SpokenPlan.logged([both[0]], asked: 2).contains("The rest weren’t"), "It never claims a dose that wasn't saved")
        journal.doseLogs?.append(DoseLog(peptideID: daily.id, dayKey: "2026-11-04", scheduledTime: evening, takenAt: at(4, 9)))
        expect(says(snapshot(), now) == "Everything for today is logged. Next is BPC-157, 250 mcg, tomorrow at \(time(at(5, 8))).", "A finished day points to tomorrow")
        journal.peptides = [weekly]
        expect(says(snapshot(), now) == "Nothing is planned today. Next is Tirzepatide, Friday at \(time(at(6, 8))).", "A day off points to the next planned day")
        journal.hasSampleData = true
        expect(due(snapshot(), at(6, 9)).isEmpty && says(snapshot(), now).contains("sample") && !says(snapshot(), now).contains("Tirzepatide"), "Sample entries are never read out or logged")
        expect(says(nil, now).contains("Open Along") && says(plan, at(30, 9)).contains("Open Along"), "With nothing current saved, it asks for a visit instead of guessing")
        print("PASS: \(checks) widget and Siri checks")
    }
}
