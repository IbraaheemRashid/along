import SwiftUI

struct SettingsView: View {
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(BillingStore.self) private var billing
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var cloudSync
    @State private var showPrivacy = false
    @State private var showBackup = false
    @State private var showPaywall = false
    @State private var showPeptides = false
    @State private var showSignIn = false
    @State private var confirmDelete = false

    private var tracksWeight: Bool {
        store.journal.showWeight || store.journal.setupProfile?.tracksWeightGoal == true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Settings")
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(SetupTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 8)

                account
                protocolSection
                remindersSection
                if tracksWeight { preferences }
                data
                about
                Text("Along tracks your protocol. It never recommends peptides, doses or sites.")
                    .font(.caption)
                    .foregroundStyle(SetupTheme.muted)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .sheet(isPresented: $showPrivacy) { PrivacyView() }
        .sheet(isPresented: $showBackup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        .sheet(isPresented: $showPaywall) { MembershipView(canClose: true) }
        .sheet(isPresented: $showPeptides) { ProtocolPeptidesView() }
        .sheet(isPresented: $showSignIn) {
            SetupSignInSheet(restoreBackup: { showSignIn = false; showBackup = true })
        }
        .confirmationDialog("Delete this journal from this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) { deleteLocalData() }
        } message: {
            Text("Clears protocol and history on this device. Export a backup first if you want to keep it. App Store subscriptions stay unchanged.")
        }
    }

    private var account: some View {
        SettingsGroup(title: "Account") {
            if let user = auth.user {
                SettingsInfoRow(
                    title: user.email ?? user.displayName ?? "Signed in",
                    detail: cloudSyncDetail,
                    symbol: "person.crop.circle.fill"
                )
                SettingsDivider()
                if cloudSync.conflict != nil {
                    AccountBackupChoice()
                } else if cloudSync.message != nil {
                    SettingsRow(title: "Retry backup", symbol: "arrow.clockwise") { Task { await cloudSync.prepare() } }
                }
                AccountDeletionControl()
                SettingsDivider()
                SettingsRow(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right", destructive: true, showsChevron: false) {
                    auth.signOut()
                }
            } else {
                SettingsRow(
                    title: "Sign in",
                    detail: "Sync across devices",
                    symbol: "person.crop.circle"
                ) { showSignIn = true }
            }
            SettingsDivider()
            SettingsRow(
                title: "Membership",
                detail: billing.isEntitled ? "Active" : (store.journal.isDesignPreview == true ? "Preview unlock" : "Manage plan"),
                symbol: "creditcard"
            ) { showPaywall = true }
        }
    }

    private var cloudSyncDetail: String {
        if cloudSync.isSyncing { return "Syncing…" }
        if let message = cloudSync.message ?? auth.message { return message }
        if let synced = cloudSync.lastSyncedAt {
            return "Synced \(synced.formatted(date: .abbreviated, time: .shortened))"
        }
        return auth.isConfigured ? "Cloud backup on" : "Saved on this iPhone"
    }

    private var protocolSection: some View {
        SettingsGroup(title: "Protocol") {
            SettingsRow(
                title: "Your peptides",
                detail: store.journal.protocolPeptides.isEmpty
                    ? "Add schedules"
                    : "\(store.journal.protocolPeptides.count) tracked",
                symbol: "list.bullet.rectangle.portrait"
            ) { showPeptides = true }
        }
    }

    private var preferences: some View {
        SettingsGroup(title: "Weight") {
            HStack {
                Text("Unit").font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
                Spacer()
                SetupUnitToggle(
                    left: "kg",
                    right: "lb",
                    isRight: Binding(
                        get: { store.journal.weightUnit == .lb },
                        set: { value in store.updateJournal { $0.weightUnit = value ? .lb : .kg } }
                    )
                )
                .frame(width: 140)
            }
            .frame(minHeight: 52)
            .accessibilityIdentifier("settings.weightUnit")

            SettingsDivider()

            Toggle(isOn: Binding(
                get: { store.journal.showWeight },
                set: { value in store.updateJournal { $0.showWeight = value } }
            )) {
                Text("Show in Progress").font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
            }
            .tint(SetupTheme.ink)
            .frame(minHeight: 52)
            .accessibilityIdentifier("settings.showWeight")
        }
    }

    private var remindersSection: some View {
        SettingsGroup(title: "Reminders") { ReminderSettingsView() }
    }

    private var data: some View {
        SettingsGroup(title: "Data") {
            SettingsRow(title: "Privacy", symbol: "lock") { showPrivacy = true }
            SettingsDivider()
            SettingsRow(title: "Backup & restore", symbol: "externaldrive") { showBackup = true }
            SettingsDivider()
            ShareLink(item: store.exportText, preview: SharePreview("Along export")) {
                SettingsRowLabel(title: "Export", symbol: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
            SettingsDivider()
            SettingsRow(title: store.accountID == nil ? "Delete on-device journal" : "Delete this account’s local data", symbol: "trash", destructive: true) {
                confirmDelete = true
            }
        }
    }

    private var about: some View {
        SettingsGroup(title: "About") {
            SettingsInfoRow(
                title: "Version",
                detail: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—",
                symbol: "info.circle"
            )
            if let config = billing.configuration.value {
                SettingsDivider()
                Link(destination: config.termsURL) {
                    SettingsRowLabel(title: "Terms", symbol: "doc.text")
                }
                SettingsDivider()
                Link(destination: config.privacyURL) {
                    SettingsRowLabel(title: "Privacy policy", symbol: "hand.raised")
                }
            } else {
                SettingsDivider()
                SettingsRow(title: "Terms", symbol: "doc.text") { showPrivacy = true }
                SettingsDivider()
                SettingsRow(title: "Privacy policy", symbol: "hand.raised") { showPrivacy = true }
            }
        }
    }

    private func deleteLocalData() {
        Task {
            if reminders.deliveryEnabled, !(await reminders.reset()) {
                store.error = "Reminders could not be removed. Your protocol has been kept. Please try deleting again."
                return
            }
            store.clearJournal()
        }
    }
}

struct AccountBackupChoice: View {
    @Environment(CloudSync.self) private var sync
    @State private var choose = false

    var body: some View {
        Button("Choose which journal to keep") { choose = true }
            .frame(maxWidth: .infinity, minHeight: 44)
            .confirmationDialog("Which journal should Along keep?", isPresented: $choose) {
                Button("Use account backup", role: .destructive) { sync.resolveConflict(useAccount: true) }
                Button("Use this iPhone’s journal", role: .destructive) { sync.resolveConflict(useAccount: false) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The version you choose will replace the other copy. You can export this iPhone’s journal from Backup & restore first.")
            }
    }
}

private struct SettingsGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SetupTheme.muted)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
        }
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(SetupTheme.border.opacity(0.85))
            .frame(height: 1)
            .padding(.leading, 44)
    }
}

private struct SettingsRow: View {
    var title: String
    var detail: String? = nil
    var symbol: String
    var destructive = false
    var showsChevron = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            SettingsRowLabel(title: title, detail: detail, symbol: symbol, destructive: destructive, showsChevron: showsChevron)
        }
        .buttonStyle(SetupPressStyle())
    }
}

private struct SettingsInfoRow: View {
    var title: String
    var detail: String? = nil
    var symbol: String
    var body: some View {
        SettingsRowLabel(title: title, detail: detail, symbol: symbol, showsChevron: false)
    }
}

private struct SettingsRowLabel: View {
    var title: String
    var detail: String? = nil
    var symbol: String
    var destructive = false
    var showsChevron = true
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(destructive ? Color.red : SetupTheme.ink)
                .frame(width: 32, height: 32)
                .background((destructive ? Color.red.opacity(0.1) : SetupTheme.tile), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.body, weight: .medium))
                    .foregroundStyle(destructive ? Color.red : SetupTheme.ink)
                    .multilineTextAlignment(.leading)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(SetupTheme.muted)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SetupTheme.muted)
            }
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

struct PrivacyView: View {
    @Environment(BillingStore.self) private var billing
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    privacyBlock(
                        title: "On this iPhone",
                        body: "Peptides, dose logs, notes, weight and setup answers stay in the app’s private storage."
                    )
                    privacyBlock(
                        title: "Cloud backup",
                        body: "When you’re signed in, Along can sync a backup under your account for restore on another device."
                    )
                    privacyBlock(
                        title: "Exports",
                        body: "Backups you share are unencrypted. Delete local data clears this iPhone only — not App Store billing."
                    )
                    if let config = billing.configuration.value {
                        Link("Full privacy policy", destination: config.privacyURL)
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(22)
            }
            .background(SetupTheme.tile)
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    private func privacyBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).foregroundStyle(SetupTheme.ink)
            Text(body).font(.subheadline).foregroundStyle(SetupTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct AccountDeletionControl: View {
    @State private var showing = false
    var body: some View {
        Button("Delete account", role: .destructive) { showing = true }
            .frame(minHeight: 44)
            .sheet(isPresented: $showing) { AccountDeletionView() }
    }
}

struct AccountDeletionView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    private var pending: Bool { auth.journals?.deletionPending == true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(pending
                         ? "Your deletion request is saved. Confirm your identity to finish removing this account."
                         : "This permanently removes your Along account, cloud backup and this account’s journal on this iPhone. You can export a copy before continuing.")
                    Text("Manage any active subscription separately in your Apple Account.")
                    if let email = auth.user?.email { Text(email).font(.headline) }
                    if auth.user?.provider == "password" {
                        SecureField("Account password", text: $password).textContentType(.password)
                            .accessibilityIdentifier("account.delete.password")
                    }
                    if auth.isBusy { ProgressView("Deleting account…") }
                    else {
                        Button(pending ? "Finish deleting account" : "Permanently delete account", role: .destructive) {
                            let entered = password
                            password = ""
                            Task { await auth.deleteAccount(password: entered, reminders: reminders) }
                        }
                        .disabled(auth.user?.provider == "password" && password.isEmpty)
                        .accessibilityIdentifier("account.delete.confirm")
                    }
                    if let message = auth.message { Text(message).font(.footnote) }
                }
            }
            .navigationTitle("Delete account")
            .toolbar {
                if !pending {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(auth.isBusy) }
                } else if !auth.isBusy {
                    ToolbarItem(placement: .cancellationAction) { Button("Sign out") { auth.signOut() } }
                }
            }
            .interactiveDismissDisabled(auth.isBusy)
        }
    }
}
