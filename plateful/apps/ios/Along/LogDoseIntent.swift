import AppIntents

/// The widget's log button. It runs in the app, never in the widget: the journal
/// is encrypted while the phone is locked and only the app may open it.
struct LogDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a dose"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Dose") var dose: String

    init() {}
    init(dose: String) { self.dose = dose }

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        if let destination = ReminderDestination(identifier: dose, deliveredAt: .now),
           await ReminderInbox.shared.log?(destination) != true {
            // Shown the next time the app opens, so nobody believes it was saved.
            await MainActor.run { ReminderInbox.shared.pending = destination }
        }
        #endif
        return .result()
    }
}

#if !WIDGET_EXTENSION
/// Adopting this in the app alone is what makes iOS run the action there.
@available(iOS, deprecated: 26.0, message: "Newer systems read supportedModes.")
extension LogDoseIntent: ForegroundContinuableIntent {}
#endif

@available(iOS 26.0, *)
extension LogDoseIntent {
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
}
