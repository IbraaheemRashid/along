import Foundation

/// What Siri and Shortcuts say about the plan. It reads the widget's snapshot, so
/// a hidden name stays hidden and no journal has to be opened to answer.
enum SpokenPlan {
    /// By voice, a dose can be logged from an hour before its time. Any earlier,
    /// "my dose" more likely means one that already has a record.
    static let lead: TimeInterval = 3600

    struct Choice: Equatable {
        var label: String
        var doses: [AlongWidgetDose]
    }

    // MARK: What's next

    static func next(_ snapshot: AlongWidgetSnapshot?, at now: Date, calendar: Calendar = .current) -> String {
        guard let snapshot else { return "Open Along to see your plan." }
        guard !snapshot.isSample else { return "Along is showing sample entries, so there’s no plan of yours to read yet." }
        let moment = snapshot.moment(at: now, calendar: calendar)
        switch moment.phase {
        case .unknown: return "Open Along to bring your plan up to date."
        case .noPlan: return "There are no doses on your plan yet."
        case .due:
            let doses = moment.today.filter { !$0.isRecorded && $0.at == moment.next?.at }
            guard let at = doses.first?.at else { return "Open Along to see your plan." }
            let time = clock(at, calendar)
            if at < now {
                guard let names = names(doses) else { return "Your \(time) dose isn’t logged yet." }
                return "\(names), planned for \(time), \(doses.count == 1 ? "isn’t" : "aren’t") logged yet."
            }
            return names(doses).map { "Next \(doses.count == 1 ? "is" : "are") \($0) at \(time)." } ?? "Your next dose is at \(time)."
        case .done, .rest:
            let start = moment.phase == .done ? "Everything for today is logged." : "Nothing is planned today."
            guard let next = moment.next, let day = moment.nextDay else { return start }
            let doses = moment.upcoming.map(\.dose).filter { $0.at == next.at }
            let when = "\(day == "Tomorrow" ? "tomorrow" : day) at \(clock(next.at, calendar))"
            return start + (names(doses).map { " Next \(doses.count == 1 ? "is" : "are") \($0), \(when)." } ?? " Your next dose is \(when).")
        }
    }

    // MARK: Logging

    /// Doses that could sensibly be logged now, earliest first.
    static func due(in snapshot: AlongWidgetSnapshot?, at now: Date, calendar: Calendar = .current) -> [AlongWidgetDose] {
        guard let snapshot, !snapshot.isSample else { return [] }
        return snapshot.moment(at: now, calendar: calendar).today.filter { !$0.isRecorded && $0.at <= now.addingTimeInterval(lead) }
    }

    static func nothingDue(_ snapshot: AlongWidgetSnapshot?, at now: Date, calendar: Calendar = .current) -> String {
        let answer = next(snapshot, at: now, calendar: calendar)
        let waitsToday = snapshot.map { !$0.isSample && $0.moment(at: now, calendar: calendar).phase == .due } ?? false
        return waitsToday ? "Nothing is due yet. \(answer)" : answer
    }

    /// What to offer when several are due. Empty when they can't be told apart,
    /// which is only possible with names hidden.
    static func choices(_ due: [AlongWidgetDose], calendar: Calendar = .current) -> [Choice] {
        let labels = due.map { dose in
            guard let name = dose.name else { return "The \(clock(dose.at, calendar)) dose" }
            return due.filter { $0.name == name }.count > 1 ? "\(name) at \(clock(dose.at, calendar))" : name
        }
        guard Set(labels).count == labels.count else { return [] }
        return zip(labels, due).map { Choice(label: $0, doses: [$1]) } + [Choice(label: "All of them", doses: due)]
    }

    static func logged(_ saved: [AlongWidgetDose], asked: Int) -> String {
        guard !saved.isEmpty else { return "That wasn’t logged. Open Along to record it." }
        let answer = "Logged \(names(saved) ?? (saved.count == 1 ? "your dose" : "\(saved.count) doses"))."
        return saved.count == asked ? answer : "\(answer) The rest weren’t logged. Open Along to record them."
    }

    // MARK: Words

    /// Nil when any name is hidden. One dose is read with its amount.
    private static func names(_ doses: [AlongWidgetDose]) -> String? {
        let names = doses.compactMap(\.name)
        guard let first = names.first, names.count == doses.count else { return nil }
        return names.count == 1 ? [first, doses[0].amount].compactMap { $0 }.joined(separator: ", ") : names.formatted(.list(type: .and))
    }

    private static func clock(_ date: Date, _ calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: calendar.timeZone))
    }
}
