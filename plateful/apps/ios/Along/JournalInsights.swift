import Foundation

/// One optional check-in per civil date. Unrated fields and symptom-free days
/// have distinct representations so a missed day never becomes a zero.
struct FeelingEntry: Identifiable, Codable, Equatable {
    enum Measure: String, CaseIterable, Identifiable {
        case mood = "Mood", energy = "Energy", sleep = "Sleep quality", recovery = "Recovery", appetite = "Appetite"
        var id: String { rawValue }
        var scale: [String] {
            switch self {
            case .sleep, .recovery: ["Poor", "Fair", "Okay", "Good", "Great"]
            default: ["Very low", "Low", "Moderate", "High", "Very high"]
            }
        }
    }
    static let common = ["Nausea", "Headache", "Fatigue", "Bloating", "Constipation", "Diarrhoea", "Dizziness"]
    static let severity = ["Mild", "Moderate", "Severe"]
    var dayKey: String
    var ratings: [String: Int] = [:]
    var symptoms: [String: Int] = [:]
    var symptomFree = false
    var note = ""
    var id: String { dayKey }
    var summary: String {
        var parts = Measure.allCases.compactMap { measure -> String? in
            guard let rating = ratings[measure.rawValue], (1...5).contains(rating) else { return nil }
            return "\(measure.rawValue) \(rating)/5"
        }
        if symptomFree { parts.append("No symptoms") }
        for key in symptoms.keys.sorted() {
            if let value = symptoms[key], (1...3).contains(value) {
                parts.append("\(key) · \(Self.severity[value - 1])")
            }
        }
        if !note.isEmpty { parts.append(note) }
        return parts.joined(separator: " · ")
    }

    func isValid(now: Date = .now) -> Bool {
        Vault.pastKey(dayKey, now: now)
            && (!ratings.isEmpty || symptomFree || !symptoms.isEmpty)
            && ratings.allSatisfy { Measure(rawValue: $0.key) != nil && (1...5).contains($0.value) }
            && symptoms.count <= 20 && (!symptomFree || symptoms.isEmpty)
            && Set(symptoms.keys.map { $0.lowercased() }).count == symptoms.count
            && symptoms.allSatisfy { JournalValidation.text($0.key, limit: 40, required: true) && (1...3).contains($0.value) }
            && JournalValidation.text(note, limit: 300)
    }
}

/// A change of personal tracking goal never edits protocol schedules or setup.
struct WeightPlan: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case target = "New goal", range = "Maintain", journal = "Just track"
    }
    var id = UUID()
    var startKey: String
    var kind: Kind
    var baseline: Double?
    var target: Double?
    var lower: Double?
    var upper: Double?

    func isValid(now: Date = .now) -> Bool {
        guard Vault.pastKey(startKey, now: now) else { return false }
        switch kind {
        case .target:
            guard let baseline, let target, lower == nil, upper == nil else { return false }
            return JournalValidation.weight(baseline) && SetupDraft.weightRange.contains(target)
                && abs(target - baseline) >= 0.5
        case .range:
            guard let lower, let upper, baseline == nil, target == nil else { return false }
            return SetupDraft.weightRange.contains(lower) && SetupDraft.weightRange.contains(upper) && lower < upper
        case .journal: return lower == nil && upper == nil && baseline == nil && target == nil
        }
    }
}

extension Journal {
    var activePlan: WeightPlan? { showWeight && !hasSampleData ? weightPlans?.last : nil }
    var orderedFeelings: [FeelingEntry] { (feelings ?? []).sorted { $0.dayKey > $1.dayKey } }

    func readings(since key: String, through end: String? = nil) -> [WeightEntry] {
        weights.filter {
            guard !$0.isSample, let day = $0.dateKey ?? DayIdentity.key(for: $0.date) else { return false }
            return day >= key && (end == nil || day <= end!)
        }.sorted { $0.displayDate < $1.displayDate }
    }
}

/// Health imports keep the latest measurement per day. Existing journal days
/// always win, including a record added while the preview was on screen.
enum WeightImport {
    static func candidates(_ samples: [WeightEntry], journal: Journal, now: Date = .now) -> [WeightEntry] {
        let taken = Set(journal.weights.compactMap { $0.dateKey ?? DayIdentity.key(for: $0.date) })
        var usedIDs = Set(journal.weights.map(\.id))
        var days = [String: WeightEntry]()
        for var item in samples {
            guard !item.isSample, !usedIDs.contains(item.id), item.date <= now, JournalValidation.weight(item.kilograms),
                  let key = DayIdentity.key(for: item.date), !taken.contains(key),
                  (days[key]?.date ?? .distantPast) < item.date else { continue }
            usedIDs.insert(item.id)
            item.dateKey = key
            days[key] = item
        }
        return days.values.sorted { $0.date > $1.date }
    }
}
