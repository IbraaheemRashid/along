import SwiftUI

/// Data ownership and reminder controls remain available outside paid access.
struct LocalDataView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @State private var backup = false
    @State private var privacy = false
    @State private var confirmDelete = false
    @State private var message: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your protocol belongs to you.")
                            .font(.system(size: 28, weight: .bold))
                            .tracking(-0.4)
                            .foregroundStyle(Daybook.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("You can keep a copy, manage reminders or clear this device without a membership.")
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("YOUR DATA")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Daybook.muted)
                            .padding(.leading, 4)
                        VStack(alignment: .leading, spacing: 0) {
                            ShareLink(item: store.exportText) {
                                localDataRowLabel(title: "Export readable copy", symbol: "square.and.arrow.up", showsChevron: false)
                            }
                            .buttonStyle(SetupPressStyle())
                            localDataDivider
                            localDataRow(title: "Backup & restore", symbol: "externaldrive") { backup = true }
                            localDataDivider
                            localDataRow(title: "Privacy & your data", symbol: "lock") { privacy = true }
                            if auth.isSignedIn {
                                localDataDivider
                                AccountDeletionControl()
                            }
                            localDataDivider
                            localDataRow(title: "Delete all local data", symbol: "trash", destructive: true, showsChevron: false) {
                                confirmDelete = true
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .daybookCard()
                    }

                    ReminderSettingsView()
                    if let message {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(22)
                .frame(maxWidth: 620)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Your data & reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $backup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
            .sheet(isPresented: $privacy) { PrivacyView() }
            .confirmationDialog("Delete all local data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete all local data", role: .destructive) {
                    Task {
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
            } message: { Text("This removes your protocol, dose history, notes, Vault vials and BAC water, weight records, and setup from this device, along with its reminders. Save a backup first if you want to keep them. It does not cancel a subscription or delete exported copies.") }
        }
    }

    private var localDataDivider: some View {
        Rectangle()
            .fill(Daybook.edge)
            .frame(height: 0.8)
            .padding(.leading, 44)
    }

    private func localDataRow(title: String, symbol: String, destructive: Bool = false, showsChevron: Bool = true, action: @escaping () -> Void) -> some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            localDataRowLabel(title: title, symbol: symbol, destructive: destructive, showsChevron: showsChevron)
        }
        .buttonStyle(SetupPressStyle())
    }

    private func localDataRowLabel(title: String, symbol: String, destructive: Bool = false, showsChevron: Bool = true) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(destructive ? Color.red : Daybook.ink)
                .frame(width: 32, height: 32)
                .background(destructive ? Color.red.opacity(0.1) : Daybook.sage, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.system(.body, weight: .medium))
                .foregroundStyle(destructive ? Color.red : Daybook.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
