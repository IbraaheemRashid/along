import SwiftUI

/// Data ownership and reminder controls stay available without a membership.
struct LocalDataView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @State private var backup = false
    @State private var confirmDelete = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your protocol belongs to you.").font(.title.weight(.bold)).tracking(-0.5).foregroundStyle(Daybook.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("Keep a copy, manage reminders or clear this device. None of it needs a membership.")
                            .font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    SettingsGroup {
                        SettingsButton(title: "Backup & restore", symbol: "externaldrive.fill", first: true, identifier: "local.backup") { backup = true }
                        ShareLink(item: store.exportText, preview: SharePreview("Along journal", image: SharedFile.picture)) {
                            SettingsLine(title: "Export readable copy", symbol: "square.and.arrow.up.fill") { EmptyView() }
                        }
                        .buttonStyle(SettingsPressStyle())
                        SettingsLink(title: "Reminders", value: reminders.preferences.isEnabled ? "On" : "Off", symbol: "bell.fill",
                                     identifier: "local.reminders") { ReminderSettingsView() }
                        SettingsLink(title: "Privacy and your data", symbol: "hand.raised.fill", identifier: "local.privacy") { PrivacyView(isPushed: true) }
                    }
                    SettingsGroup {
                        SettingsButton(title: "Delete all local data", symbol: "trash.fill", first: true, destructive: true, chevron: false,
                                       identifier: "local.delete") { confirmDelete = true }
                            .confirmationDialog("Delete all local data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Delete all local data", role: .destructive) { Task { await delete() } }
                            } message: {
                                Text("This removes your protocol, dose history, notes, Vault vials and BAC water, weight records and setup from this device, along with its reminders. Save a backup first if you want to keep them. \(auth.isSignedIn ? "Your account and its cloud backup stay." : "This can’t be undone.")")
                            }
                        if auth.isSignedIn { AccountDeletionControl() }
                    }
                    if let message {
                        Text(message).font(.subheadline).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
                .frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Your data & reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $backup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        }
    }

    private func delete() async {
        if reminders.deliveryEnabled, !(await reminders.reset()) {
            message = "Reminders could not be removed. Your protocol has been kept. Please try again."
            return
        }
        if store.clearJournal() {
            AlongWidgetStore.clear()
            dismiss()
        } else {
            message = store.error
        }
    }
}
