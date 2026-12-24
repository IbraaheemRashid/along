import SwiftUI
import UserNotifications

/// Where a tapped reminder waits until the journal it belongs to is open.
@MainActor @Observable final class ReminderInbox {
    static let shared = ReminderInbox()
    var pending: ReminderDestination?
    /// Logs a dose straight from its notification. Set once the journals exist.
    @ObservationIgnored var log: ((ReminderDestination) async -> Bool)?
}

final class AlongNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private enum Action {
        static let log = "along.dose.log"
        static let snooze = "along.dose.snooze"
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // Both need the phone unlocked: the journal can't be read while it's locked.
        center.setNotificationCategories([UNNotificationCategory(
            identifier: ReminderPlanner.doseCategory,
            actions: [
                UNNotificationAction(identifier: Action.log, title: "Log dose", options: .authenticationRequired,
                                     icon: UNNotificationActionIcon(systemImageName: "checkmark.circle")),
                UNNotificationAction(identifier: Action.snooze, title: "Remind me in \(ReminderPlanner.snoozeMinutes) min", options: .authenticationRequired,
                                     icon: UNNotificationActionIcon(systemImageName: "clock")),
            ],
            intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: "Reminder")])
        AppLock.shared.start()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        guard let destination = ReminderDestination(identifier: request.identifier, deliveredAt: response.notification.date) else { return }
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier:
            await MainActor.run { ReminderInbox.shared.pending = destination }
        case Action.log:
            let log = await MainActor.run { ReminderInbox.shared.log }
            guard await log?(destination) != true else { return }
            // Never let someone believe a dose was recorded when it wasn't.
            await MainActor.run { ReminderInbox.shared.pending = destination }
            let copy = ReminderPlanner.notSaved(answering: request.content.title)
            await deliver(center, id: destination.snoozeIdentifier, from: request.content, after: 1) {
                $0.title = copy.title
                $0.body = copy.body
            }
        case Action.snooze:
            await deliver(center, id: destination.snoozeIdentifier, from: request.content, after: TimeInterval(ReminderPlanner.snoozeMinutes * 60))
        default:
            return
        }
    }

    private func deliver(_ center: UNUserNotificationCenter, id: String, from original: UNNotificationContent, after seconds: TimeInterval,
                         change: (UNMutableNotificationContent) -> Void = { _ in }) async {
        guard let content = original.mutableCopy() as? UNMutableNotificationContent else { return }
        change(content)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

extension AccountJournals {
    /// The account journal opens a moment after launch, so wait for the one that
    /// issued the reminder. Another journal never receives the dose.
    func logDose(from reminder: ReminderDestination, reminders: ReminderStore) async -> Bool {
        for _ in 0..<40 where active.reminderProfile != reminder.profile {
            try? await Task.sleep(for: .milliseconds(150))
        }
        let store = active
        store.referenceDate = .now
        guard store.reminderProfile == reminder.profile, !deletionPending, store.journal.hasOnboarded,
              let slot = store.slot(for: reminder) else { return false }
        if slot.log == nil {
            guard slot.canLogAsNow(), store.saveDose(store.quickEntry(for: slot).log) else { return false }
            if UIApplication.shared.applicationState == .active { store.showToast("\(slot.peptide.name) logged") }
        }
        AlongWidgetStore.save(AlongWidgetSnapshot(journal: store.journal, profile: store.reminderProfile,
                                                  isPrivate: AppLock.shared.isEnabled || reminders.preferences.isPrivate,
                                                  now: store.referenceDate), wait: true)
        await reminders.sync(sources: store.reminderSources, batchExpiries: store.journal.batchExpiryReminderSources)
        return true
    }
}
