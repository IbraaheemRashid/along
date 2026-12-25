import AppIntents

/// "What's my next dose in Along?"
struct NextDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "Next dose"
    static let description = IntentDescription("Says which dose is next on your plan, and when.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(SpokenPlan.next(AlongWidgetStore.load(), at: .now))")
    }
}

/// "Log my dose in Along." Also what the Action button or an automation can run.
struct LogDueDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log dose"
    static let description = IntentDescription("Logs a dose that’s due now, with the amount on your plan. When several are due, it asks which.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Dose", description: "A peptide on your plan. Leave it empty to log what’s due.") var name: String?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = AlongWidgetStore.load()
        var doses = SpokenPlan.due(in: snapshot, at: .now)
        if let name {
            doses = doses.filter { $0.name?.localizedCaseInsensitiveCompare(name) == .orderedSame }
        }
        guard !doses.isEmpty else { return .result(dialog: "\(SpokenPlan.nothingDue(snapshot, at: .now))") }
        if doses.count > 1 {
            let choices = SpokenPlan.choices(doses)
            guard !choices.isEmpty else { return .result(dialog: "More than one dose is due. Open Along to choose.") }
            let label = try await $name.requestDisambiguation(among: choices.map(\.label), dialog: "Which dose?")
            doses = choices.first { $0.label == label }?.doses ?? []
        }
        var saved: [AlongWidgetDose] = []
        for dose in doses {
            guard let destination = ReminderDestination(identifier: dose.id, deliveredAt: .now),
                  await ReminderInbox.shared.log?(destination) == true else { continue }
            saved.append(dose)
        }
        return .result(dialog: "\(SpokenPlan.logged(saved, asked: doses.count))")
    }
}

struct AlongShortcuts: AppShortcutsProvider {
    static let shortcutTileColor = ShortcutTileColor.blue

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogDueDoseIntent(), phrases: [
            "Log my dose in \(.applicationName)",
            "Log a dose in \(.applicationName)",
            "I took my dose in \(.applicationName)",
        ], shortTitle: "Log dose", systemImageName: "checkmark.circle.fill")
        AppShortcut(intent: NextDoseIntent(), phrases: [
            "What's my next dose in \(.applicationName)",
            "When is my next dose in \(.applicationName)",
            "Check my next dose in \(.applicationName)",
        ], shortTitle: "Next dose", systemImageName: "calendar")
    }
}
