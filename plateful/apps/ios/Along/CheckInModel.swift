import Foundation

/// The weekly check-in rhythm. Pure functions over civil day keys so every
/// date in a test is pinned. A missed week is unknown: it is never counted,
/// scored or mentioned as a failure.
enum WeeklyCheckIn {
    /// Asked when the person skipped goals, so the check-in still has a question.
    static let fallbackMeasures: [FeelingEntry.Measure] = [.energy, .mood]

    /// Weeks run Monday to Sunday.
    static func weekStart(of dayKey: String) -> String? {
        guard let weekday = ProtocolSchedule.weekday(of: dayKey) else { return nil }
        return ProtocolSchedule.key(dayKey, adding: -((weekday + 5) % 7))
    }

    static func measures(for journal: Journal) -> [FeelingEntry.Measure] {
        let chosen = journal.setupProfile?.checkInMeasures ?? []
        return chosen.isEmpty ? fallbackMeasures : chosen
    }

    /// True when the entry rates at least one of the measures.
    static func answers(_ entry: FeelingEntry, _ measures: [FeelingEntry.Measure]) -> Bool {
        measures.contains { entry.ratings[$0.rawValue].map((1...5).contains) ?? false }
    }

    /// The card shows once a week until it's answered or dismissed, and is gone
    /// when the week ends: a new week simply brings a new card.
    static func isDue(feelings: [FeelingEntry], measures: [FeelingEntry.Measure], today: String, dismissedWeek: String?) -> Bool {
        guard !measures.isEmpty, let week = weekStart(of: today), dismissedWeek != week else { return false }
        return !feelings.contains { $0.dayKey >= week && $0.dayKey <= today && answers($0, measures) }
    }

    /// While nothing is marked as the baseline, the next check-in becomes it.
    static func isFirstCheckIn(_ feelings: [FeelingEntry]) -> Bool {
        !feelings.contains { $0.baseline == true }
    }
}

extension Journal {
    /// Saves one tap of the weekly check-in into today's entry. The first
    /// check-in ever saved becomes the baseline when setup's was skipped.
    /// Returns false, writing nothing, when the result would be invalid.
    mutating func recordCheckIn(_ measure: FeelingEntry.Measure, rating: Int, dayKey: String, now: Date = .now) -> Bool {
        var list = feelings ?? []
        let isFirst = WeeklyCheckIn.isFirstCheckIn(list)
        var entry = list.first { $0.dayKey == dayKey } ?? FeelingEntry(dayKey: dayKey)
        entry.ratings[measure.rawValue] = rating
        if isFirst { entry.baseline = true }
        guard entry.isValid(now: now) else { return false }
        if let index = list.firstIndex(where: { $0.dayKey == dayKey }) { list[index] = entry } else {
            guard list.count < JournalBackup.maximumRecords else { return false }
            list.append(entry)
        }
        feelings = list
        return true
    }
}

/// "After 4 weeks": the person's own check-ins before they started and over
/// the last four weeks. It describes numbers. It never says a change is better
/// or worse, never ties one to a peptide, and always carries the caveat.
struct FourWeekSummary: Equatable {
    static let window = 28
    /// The latest check-in must be at least this many days after the baseline.
    static let unlockDays = 21
    static let requiredCheckIns = 2
    static let caveatTail = "Many things affect how you feel, so this isn’t a measure of whether a peptide works."

    enum Status: Equatable {
        /// Nothing to compare against yet.
        case noBaseline
        case waiting(daysLeft: Int, checkInsLeft: Int)
        case ready(FourWeekSummary)
    }

    struct Line: Equatable {
        var measure: FeelingEntry.Measure
        var before: Int?
        var average: Double?
        var count: Int
        /// One value per week of the window, oldest first. Nil where there was no check-in.
        var weekly: [Double?]
    }

    struct Doses: Equatable {
        var name: String
        var taken: Int
        var scheduled: Int
    }

    var baselineKey: String
    var start: String
    var end: String
    var lines: [Line]
    var doses: [Doses]
    var checkInCount: Int

    var peptideNames: [String] { doses.map(\.name) }
    var overlaps: Bool { doses.count > 1 }

    static func status(feelings: [FeelingEntry], measures: [FeelingEntry.Measure], peptides: [TrackedPeptide],
                       logs: [DoseLog], today: String, now: Date, timeZone: TimeZone = .current,
                       includeSamples: Bool = false) -> Status {
        guard !measures.isEmpty,
              let baseline = feelings.filter({ $0.baseline == true && $0.dayKey <= today }).min(by: { $0.dayKey < $1.dayKey }),
              let elapsed = ProtocolSchedule.days(from: baseline.dayKey, to: today) else { return .noBaseline }
        let later = feelings.filter { $0.dayKey > baseline.dayKey && $0.dayKey <= today && WeeklyCheckIn.answers($0, measures) }
        let lateEnough = later.contains { (ProtocolSchedule.days(from: baseline.dayKey, to: $0.dayKey) ?? 0) >= unlockDays }
        guard later.count >= requiredCheckIns, lateEnough else {
            let checkInsLeft = max(requiredCheckIns - later.count, lateEnough ? 0 : 1)
            return .waiting(daysLeft: max(0, unlockDays - elapsed), checkInsLeft: checkInsLeft)
        }

        // The last four weeks, never reaching back past the baseline.
        guard var start = ProtocolSchedule.key(today, adding: -(window - 1)),
              let dayAfter = ProtocolSchedule.key(baseline.dayKey, adding: 1) else { return .noBaseline }
        if start < dayAfter { start = dayAfter }
        let recent = later.filter { $0.dayKey >= start }

        let lines = measures.map { measure -> Line in
            let values = recent.compactMap { $0.ratings[measure.rawValue] }.filter((1...5).contains)
            let weekly = (0..<4).map { week -> Double? in
                guard let from = ProtocolSchedule.key(today, adding: -(window - 1) + week * 7),
                      let to = ProtocolSchedule.key(from, adding: 6) else { return nil }
                let inWeek = recent.filter { $0.dayKey >= from && $0.dayKey <= to }
                    .compactMap { $0.ratings[measure.rawValue] }.filter((1...5).contains)
                return inWeek.isEmpty ? nil : Double(inWeek.reduce(0, +)) / Double(inWeek.count)
            }
            return Line(measure: measure,
                        before: baseline.ratings[measure.rawValue].flatMap { (1...5).contains($0) ? $0 : nil },
                        average: values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count),
                        count: values.count, weekly: weekly)
        }

        // Sample peptides only count in a clearly labelled example.
        let real = peptides.filter { includeSamples || !$0.isSample }
        let doses = real.compactMap { peptide -> Doses? in
            let own = logs.filter { $0.peptideID == peptide.id }
            let counts = ProtocolSchedule.adherence(from: start, to: today, peptides: [peptide], logs: own, now: now, timeZone: timeZone)
            let taken = own.filter { $0.status == .taken && $0.dayKey >= start && $0.dayKey <= today }.count
            guard counts.due > 0 || taken > 0 else { return nil }
            return Doses(name: peptide.name, taken: taken, scheduled: counts.due)
        }.sorted { $0.name < $1.name }

        return .ready(FourWeekSummary(baselineKey: baseline.dayKey, start: start, end: today, lines: lines,
                                      doses: doses, checkInCount: 1 + recent.count))
    }

    static func number(_ value: Double) -> String { String(format: "%.1f", value) }

    /// Plain description of one measure. Numbers and scale words only.
    static func sentence(for line: Line) -> String {
        let name = line.measure.phrase
        var text: String
        switch (line.before, line.average) {
        case let (before?, average?):
            text = "Your \(name) check-ins were \(before) (\(line.measure.scale[before - 1])) before you started and averaged \(number(average)) over the last 4 weeks."
        case let (nil, average?):
            text = "Your \(name) check-ins averaged \(number(average)) over the last 4 weeks. You didn’t rate \(name) before you started."
        case let (before?, nil):
            text = "Your \(name) was \(before) (\(line.measure.scale[before - 1])) before you started. There are no \(name) check-ins from the last 4 weeks."
        case (nil, nil):
            text = "No \(name) check-ins yet."
        }
        if line.measure.lowerMeansLess { text += " On this scale, a lower number means less \(name)." }
        return text
    }

    var caveat: String {
        "Based on \(checkInCount) of your check-ins. \(Self.caveatTail)"
    }

    var overlapNote: String? {
        guard overlaps else { return nil }
        let two = peptideNames.count == 2
        return "\(Self.list(peptideNames)) were \(two ? "both" : "all") part of these weeks, so these check-ins can’t show what \(two ? "either one" : "any one of them") did on its own."
    }

    static func doseLine(_ doses: Doses) -> String {
        doses.scheduled == 0
            ? "\(doses.name): \(doses.taken) logged, no schedule"
            : "\(doses.name): \(doses.taken) logged · \(doses.scheduled) scheduled"
    }

    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    static func countdown(daysLeft: Int, checkInsLeft: Int) -> String {
        if daysLeft > 0 {
            return "Your 4-week summary is ready in \(daysLeft) \(daysLeft == 1 ? "day" : "days"), after a few weekly check-ins."
        }
        return checkInsLeft == 1
            ? "One more weekly check-in and your 4-week summary is ready."
            : "\(checkInsLeft) more weekly check-ins and your 4-week summary is ready."
    }
}
