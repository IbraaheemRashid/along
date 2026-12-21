import Foundation

/// A medal belongs to the dated entries that earned it. Restoring the same journal
/// recreates the collection, and removing an accidental entry corrects it.
struct JournalMedal: Identifiable, Equatable {
    enum Series: String, CaseIterable {
        case goal = "Your weight goal"
        case wellbeing = "Check-ins"
        case days = "Journal days"
        case weeks = "Weeks remembered"
        case notes = "Reflections"
        case details = "Details"
    }

    let id: String
    let series: Series
    let title: String
    let symbol: String
    let criterion: String
    let target: Int
    let progress: Int
    let earnedKey: String?
    var earned: Bool { earnedKey != nil }
    var fraction: Double { Double(progress) / Double(target) }

    var progressText: String {
        switch series {
        case .goal: "Best recorded progress · \(progress)% of goal"
        case .wellbeing: "\(progress) of \(target) check-in days"
        case .days: "\(progress) of \(target) journal \(target == 1 ? "day" : "days")"
        case .weeks: "\(progress) of \(target) weeks"
        case .notes: "\(progress) of \(target) \(target == 1 ? "day" : "days") with notes"
        case .details: earned ? "Earned" : "Not yet earned"
        }
    }
}

struct JournalMedals: Equatable {
    let items: [JournalMedal]
    let isSample: Bool
    let weightGoal: WeightGoalProgress?

    var earned: [JournalMedal] { items.filter(\.earned) }
    var latest: JournalMedal? { earned.max { ($0.earnedKey ?? "") < ($1.earnedKey ?? "") } }
    var next: JournalMedal? {
        // Keep optional tools out of the main goal. Highlight a reflection goal
        // only once the person has started keeping notes.
        if let personal = items.first(where: { $0.series == .goal && !$0.earned }) { return personal }
        return items.filter { !$0.earned && $0.series != .details && ($0.series == .days || $0.progress > 0) }
            .max { $0.fraction < $1.fraction }
    }

    init(_ journal: Journal) {
        let sample = journal.hasSampleData
        isSample = sample
        var days = Set<String>()
        var notes = Set(journal.journalNotes.filter { $0.isSample == sample }.map(\.dateKey))
        var sites = [String]()
        var links = [String]()
        for log in journal.protocolLogs where log.isSample == sample {
            days.insert(log.dayKey)
            if !log.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { notes.insert(log.dayKey) }
            guard log.status == .taken else { continue }
            if log.site != nil || log.spot != nil { sites.append(log.dayKey) }
            if log.vialID != nil { links.append(log.dayKey) }
        }
        let feelings = sample ? [] : (journal.feelings ?? []).map(\.dayKey).sorted()
        let entries = days.union(notes).union(feelings).sorted()
        let reflections = notes.sorted()
        let stock = journal.vault.filter { $0.isSample == sample }.map(\.addedKey)
            + journal.bottles.filter { $0.isSample == sample }.map(\.addedKey)

        // Use the first entry in each ISO week, even across a year boundary.
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var weeks = [String]()
        var lastWeek: DateComponents?
        for key in entries {
            guard let date = DayIdentity.date(for: key, timeZone: calendar.timeZone) else { continue }
            let week = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            if week != lastWeek {
                weeks.append(key)
                lastWeek = week
                if weeks.count == 52 { break }
            }
        }

        var result = [JournalMedal]()
        func award(_ id: String, _ series: JournalMedal.Series, _ title: String, _ symbol: String,
                   _ criterion: String, _ target: Int, _ keys: [String]) {
            result.append(JournalMedal(id: id, series: series, title: title, symbol: symbol,
                                       criterion: criterion, target: target, progress: min(keys.count, target),
                                       earnedKey: keys.count >= target ? keys[target - 1] : nil))
        }
        let goal = WeightGoalProgress(journal)
        weightGoal = goal
        if let goal, !goal.maintaining {
            for (percent, name, icon) in [(25, "First quarter", "flag.fill"), (50, "Halfway", "mountain.2.fill"), (100, "Goal reached", "trophy.fill")] {
                let description = percent == 100 ? "A weigh-in reached the goal you set in your plan." : "A weigh-in covered \(percent)% of the distance from your starting weight to your goal."
                result.append(JournalMedal(id: "goal\(percent)", series: .goal, title: name, symbol: icon,
                                           criterion: description, target: percent, progress: min(goal.bestPercent, percent),
                                           earnedKey: goal.firstKey(at: percent)))
            }
        }
        for (count, title, symbol) in [(1, "First page", "book.fill"), (3, "Finding rhythm", "music.note"),
                                       (10, "Double digits", "10"), (30, "Chapter one", "30"),
                                       (60, "Page turner", "60"), (100, "Century", "100")] {
            let text = count == 1 ? "Save your first check-in, note or dose record." : "Keep a journal on \(count) different days."
            award("days\(count)", .days, title, symbol, text, count, entries)
        }
        for (count, title, symbol) in [(4, "Four weeks", "moon.stars.fill"), (12, "Season", "leaf.fill"), (52, "Full circle", "sun.max.fill")] {
            award("weeks\(count)", .weeks, title, symbol, "Save entries in \(count) different weeks. Each week starts on Monday.", count, weeks)
        }
        for (count, title, symbol) in [(1, "First thought", "pencil"), (5, "Storyteller", "text.book.closed.fill"), (20, "Author", "signature")] {
            let text = count == 1 ? "Write your first note." : "Write notes on \(count) different days."
            award("notes\(count)", .notes, title, symbol, text + " Notes in dose records count too.", count, reflections)
        }
        if !feelings.isEmpty {
            for (count, title, icon) in [(3, "Checking in", "heart.fill"), (10, "Taking stock", "sunrise.fill"), (30, "In tune", "waveform.path.ecg")] {
                award("feeling\(count)", .wellbeing, title, icon, "Record how you feel on \(count) different days.", count, feelings)
            }
        }
        award("site", .details, "On the map", "mappin.and.ellipse", "Save a site in a dose record.", 1, sites.min().map { [$0] } ?? [])
        award("vault", .details, "Keeper", "shippingbox.fill", "Record a vial or bottle in your Vault.", 1, stock.min().map { [$0] } ?? [])
        award("link", .details, "Connected", "link", "Link a saved vial to a dose record.", 1, links.min().map { [$0] } ?? [])
        items = result
    }
}

/// Only use an explicitly confirmed goal from guided setup. The live bar follows
/// the latest entry, while each medal remembers the first crossing in history.
struct WeightGoalProgress: Equatable {
    let start: Double
    let target: Double
    let maintaining: Bool
    private struct Point: Equatable {
        let key: String
        let fraction: Double
    }
    private let points: [Point]
    var current: Double { points.last?.fraction ?? 0 }
    var bestPercent: Int { Int(((points.map(\.fraction).max() ?? 0) * 100 + 1e-8).rounded(.down)) }

    func firstKey(at percent: Int) -> String? {
        points.first { $0.fraction * 100 + 1e-8 >= Double(percent) }?.key
    }

    init?(_ journal: Journal) {
        guard journal.showWeight, !journal.hasSampleData else { return nil }
        if let plan = journal.activePlan {
            guard plan.kind == .target, let baseline = plan.baseline, let goal = plan.target else { return nil }
            self.init(start: baseline, target: goal, readings: journal.readings(since: plan.startKey))
        } else {
            guard let plan = journal.setupProfile, plan.hasChosenTarget, plan.steps.contains(.target), plan.tracksWeightGoal,
                  SetupDraft.weightRange.contains(plan.weightKg), SetupDraft.weightRange.contains(plan.targetKg) else { return nil }
            self.init(start: plan.weightKg, target: plan.targetKg, readings: journal.weights.filter { $0.date >= journal.startDate })
        }
    }

    init(start: Double, target: Double, readings: [WeightEntry]) {
        self.start = start
        self.target = target
        maintaining = abs(((target - start) * 10).rounded()) < 5
        guard !maintaining else { points = []; return }
        points = readings.compactMap { entry -> Point? in
            guard !entry.isSample, JournalValidation.weight(entry.kilograms),
                  let key = entry.dateKey ?? DayIdentity.key(for: entry.date) else { return nil }
            let fraction = (entry.kilograms - start) / (target - start)
            return Point(key: key, fraction: min(1, max(0, fraction)))
        }.sorted { $0.key < $1.key }
    }
}
