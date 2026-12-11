import Foundation

/// Pure eligibility policy for Apple's ungated in-app review prompt (`requestReview`).
/// Never pre-filters sentiment or presents a custom enjoyment dialog.
struct ReviewPromptPolicy: Equatable {
    static let minimumTakenDoses = 3
    static let minimumDistinctDays = 2
    static let minimumCooldownDays = 120
    static let lastPromptDefaultsKey = "along.review.lastPromptDate"

    struct Context: Equatable {
        var isEntitled: Bool
        var isSampleOrPreview: Bool
        var takenDoses: Int
        var distinctDays: Int
        var hasError: Bool
        var lastPromptDate: Date?
        var now: Date = .now
    }

    static func shouldRequestReview(context: Context, calendar: Calendar = .current) -> Bool {
        guard context.isEntitled,
              !context.isSampleOrPreview,
              !context.hasError,
              context.takenDoses >= minimumTakenDoses,
              context.distinctDays >= minimumDistinctDays else {
            return false
        }
        if let lastPromptDate = context.lastPromptDate {
            let days = calendar.dateComponents([.day], from: lastPromptDate, to: context.now).day ?? 0
            guard days >= minimumCooldownDays else { return false }
        }
        return true
    }

    static func lastPromptDate(defaults: UserDefaults = .standard) -> Date? {
        defaults.object(forKey: lastPromptDefaultsKey) as? Date
    }

    static func recordPrompt(at date: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(date, forKey: lastPromptDefaultsKey)
    }

    /// Evaluates eligibility against persisted `UserDefaults` and records the prompt date
    /// when approved so consecutive dose logs cannot trigger duplicate requests.
    static func consumeIfEligible(
        isEntitled: Bool,
        isSampleOrPreview: Bool,
        takenDoses: Int,
        distinctDays: Int,
        hasError: Bool,
        now: Date = .now,
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current
    ) -> Bool {
        let context = Context(
            isEntitled: isEntitled,
            isSampleOrPreview: isSampleOrPreview,
            takenDoses: takenDoses,
            distinctDays: distinctDays,
            hasError: hasError,
            lastPromptDate: lastPromptDate(defaults: defaults),
            now: now
        )
        guard shouldRequestReview(context: context, calendar: calendar) else { return false }
        recordPrompt(at: now, defaults: defaults)
        return true
    }
}
