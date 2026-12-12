import SwiftUI

struct SettingsView: View {
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(BillingStore.self) private var billing
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var cloudSync
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showPrivacy = false
    @State private var showTerms = false
    @State private var showBackup = false
    @State private var showPaywall = false
    @State private var showPeptides = false
    @State private var showSignIn = false
    @State private var restoreAfterSignIn = false
    @State private var showReminders = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                DaybookTitle(title: "Settings", motif: .stamp, titleID: "settings.title")

                protocolSection
                    .tutorialTarget(.settings)
                preferences
                remindersSection
                data
                account
                membership
                about
                disclaimer
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .sheet(isPresented: $showPrivacy) { PrivacyView() }
        .sheet(isPresented: $showTerms) { MembershipTermsView() }
        .sheet(isPresented: $showBackup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        .sheet(isPresented: $showPaywall) { MembershipView(canClose: true) }
        .sheet(isPresented: $showPeptides) { ProtocolPeptidesView() }
        .sheet(isPresented: $showReminders) {
            NavigationStack {
                ScrollView { ReminderSettingsView().padding(20) }
                    .scrollIndicators(.hidden)
                    .appBackground()
                    .navigationTitle("Reminders")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showReminders = false }.accessibilityIdentifier("settings.reminders.close")
                    } }
            }
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSignIn, onDismiss: {
            if restoreAfterSignIn { restoreAfterSignIn = false; showBackup = true }
        }) {
            SetupSignInSheet(restoreBackup: { restoreAfterSignIn = true; showSignIn = false })
        }
        .sensoryFeedback(.warning, trigger: confirmDelete) { _, isPresented in isPresented }
        .confirmationDialog("Delete this journal from this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) { deleteLocalData() }
        } message: {
            Text("This clears your protocol, dose history, weight records and setup on this device. Export a backup first if you want to keep them. Your App Store subscription is unchanged.")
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
                    SettingsDivider()
                } else if cloudSync.message != nil {
                    SettingsRow(title: "Retry backup", symbol: "arrow.clockwise") { Task { await cloudSync.prepare() } }
                    SettingsDivider()
                }
                AccountDeletionControl()
                SettingsDivider()
                SettingsRow(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right", destructive: true, showsChevron: false) {
                    auth.signOut()
                }
            } else {
                SettingsRow(
                    title: "Sign in",
                    detail: auth.isConfigured ? "Sync your protocol across devices" : "Accounts aren’t configured in this build",
                    symbol: "person.crop.circle"
                ) { showSignIn = true }
                .accessibilityIdentifier("settings.sign-in")
            }
        }
    }

    private var cloudSyncDetail: String {
        if cloudSync.isSyncing { return "Syncing…" }
        if let message = cloudSync.message ?? auth.message { return message }
        if let synced = cloudSync.lastSyncedAt {
            return "Last synced \(synced.formatted(date: .abbreviated, time: .shortened))"
        }
        return auth.isConfigured ? "Cloud backup on" : "Saved on this iPhone"
    }

    private var membership: some View {
        SettingsGroup(title: "Membership") {
            SettingsRow(
                title: billing.isEntitled ? "Along Membership" : "Manage membership",
                detail: billing.isEntitled ? "Active on this Apple ID" : "Yearly or monthly · no free trial",
                symbol: "creditcard"
            ) { showPaywall = true }
            SettingsDivider()
            SettingsRow(
                title: billing.isBusy ? "Restoring…" : "Restore purchases",
                detail: billing.notice,
                symbol: "arrow.clockwise",
                showsChevron: false
            ) {
                Task { await billing.restore() }
            }
            .disabled(billing.isBusy)
            .accessibilityIdentifier("settings.restore")
        }
    }

    private var protocolSection: some View {
        SettingsGroup(title: "Protocol") {
            SettingsRow(
                title: "View protocol",
                detail: store.journal.protocolPeptides.isEmpty
                    ? "Add the schedules you follow"
                    : "\(store.journal.protocolPeptides.count) tracked",
                symbol: "list.bullet.rectangle.portrait"
            ) { showPeptides = true }
        }
    }

    private var preferences: some View {
        SettingsGroup(title: "Preferences") {
            let unitLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            unitLayout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weight unit").font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
                    Text(store.journal.weightUnit == .kg ? "Kilograms" : "Pounds")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                }
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 8)
                }
                SetupUnitToggle(
                    left: "kg",
                    right: "lb",
                    isRight: Binding(
                        get: { store.journal.weightUnit == .lb },
                        set: { value in store.updateJournal { $0.weightUnit = value ? .lb : .kg } }
                    )
                )
                .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 124)
            }
            .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .frame(minHeight: 52)
            .accessibilityIdentifier("settings.weightUnit")

            SettingsDivider()

            Toggle(isOn: Binding(
                get: { store.journal.showWeight },
                set: { value in store.updateJournal { $0.showWeight = value } }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show weight in Progress").font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
                    Text("Hiding weight keeps existing records.").font(.caption).foregroundStyle(SetupTheme.muted)
                }
            }
            .tint(Daybook.cobalt)
            .frame(minHeight: 52)
            .accessibilityIdentifier("settings.showWeight")
        }
    }

    private var remindersSection: some View {
        SettingsGroup(title: "Notifications") {
            SettingsRow(title: "Reminders", detail: reminders.statusText, symbol: "bell") { showReminders = true }
                .accessibilityIdentifier("settings.reminders")
        }
    }

    private var data: some View {
        SettingsGroup(title: "Your data") {
            SettingsRow(title: "Privacy & your data", symbol: "lock") { showPrivacy = true }
            SettingsDivider()
            if analytics.isEnabled {
                UsageAnalyticsToggle()
                SettingsDivider()
            }
            SettingsRow(title: "Backup & restore", symbol: "externaldrive") { showBackup = true }
            SettingsDivider()
            ShareLink(item: store.exportText, preview: SharePreview("Along export")) {
                SettingsRowLabel(title: "Export a readable copy", symbol: "square.and.arrow.up")
            }
            .buttonStyle(SetupPressStyle())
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
            if let legal = AppLegalLinks.load() ?? billing.configuration.value.map({
                AppLegalLinks(termsURL: $0.termsURL, privacyURL: $0.privacyURL, eulaURL: $0.eulaURL)
            }) {
                SettingsDivider()
                Link(destination: legal.termsURL) {
                    SettingsRowLabel(title: "Terms of Service", symbol: "doc.text")
                }
                .buttonStyle(SetupPressStyle())
                SettingsDivider()
                Link(destination: legal.privacyURL) {
                    SettingsRowLabel(title: "Privacy Policy", symbol: "hand.raised")
                }
                .buttonStyle(SetupPressStyle())
                SettingsDivider()
                Link(destination: legal.eulaURL) {
                    SettingsRowLabel(title: "EULA", symbol: "signature")
                }
                .buttonStyle(SetupPressStyle())
            } else {
                SettingsDivider()
                SettingsRow(title: "Terms of use", symbol: "doc.text") { showTerms = true }
                SettingsDivider()
                SettingsRow(title: "Privacy policy", symbol: "hand.raised") { showPrivacy = true }
            }
        }
    }

    private var disclaimer: some View {
        Text("Along is a peptide protocol tracker for adults. It never recommends peptides, doses or schedules, and it is not medical advice. Records stay on this iPhone, with optional cloud backup when you’re signed in.")
            .font(.caption)
            .foregroundStyle(SetupTheme.muted)
            .padding(.top, 4)
    }

    private func deleteLocalData() {
        Task {
            if reminders.deliveryEnabled, !(await reminders.reset()) {
                store.error = "Reminders could not be removed. Your protocol has been kept. Please try deleting again."
                return
            }
            store.clearJournal()
            AlongWidgetStore.clear()
        }
    }
}

struct AccountBackupChoice: View {
    @Environment(CloudSync.self) private var sync
    @State private var choose = false

    var body: some View {
        SettingsRow(
            title: "Choose which journal to keep",
            detail: "Two versions exist — pick one",
            symbol: "arrow.triangle.2.circlepath"
        ) { choose = true }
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
            .daybookCard()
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

struct UsageAnalyticsToggle: View {
    @Environment(AnalyticsClient.self) private var analytics

    var body: some View {
        if analytics.isEnabled {
            Toggle(isOn: Binding(get: { analytics.isOptedIn }, set: { analytics.setOptIn($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Share app usage").font(.body.weight(.medium))
                    Text("Help improve Along by sharing actions such as finishing setup and saving a first log. Your journal entries and account details are excluded.")
                        .font(.footnote).foregroundStyle(SetupTheme.muted)
                }
            }
            .tint(Daybook.cobalt)
            .frame(minHeight: 52)
            .padding(.vertical, 6)
            .accessibilityIdentifier("analytics.optIn")
        }
    }
}

struct PrivacyView: View {
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(BillingStore.self) private var billing
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    privacyBlock(
                        title: "On this iPhone",
                        body: "Peptides, dose logs, pin sites, notes, Vault records, optional weight and setup answers stay in the app’s private storage."
                    )
                    privacyBlock(
                        title: "Cloud backup",
                        body: "When you’re signed in, Along can sync a backup under your account for restore on another device."
                    )
                    privacyBlock(
                        title: "Subscriptions",
                        body: "Memberships are billed through Apple’s App Store and verified with Superwall to keep your access status up to date. Along never sees or stores payment details."
                    )
                    privacyBlock(
                        title: "Ask Along",
                        body: "Ask Along answers questions using your on-device log. When optional online topic classification is enabled, only the wording of your question is sent to route the topic — never your journal records or notes."
                    )
                    privacyBlock(
                        title: "Crash reports",
                        body: "When enabled in release builds, optional Firebase Crashlytics diagnostics help us diagnose crashes. It is never used for analytics or advertising, and your journal contents are excluded."
                    )
                    privacyBlock(
                        title: "Exports",
                        body: "Backups you share are unencrypted. Delete local data clears this iPhone only — not App Store billing."
                    )
                    if analytics.isEnabled {
                        UsageAnalyticsToggle()
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .daybookCard(radius: 18)
                    }
                    if let privacyURL = AppLegalLinks.load()?.privacyURL ?? billing.configuration.value?.privacyURL {
                        Link("Full privacy policy", destination: privacyURL)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                }
                .padding(22)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }

    private func privacyBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).foregroundStyle(SetupTheme.ink)
            Text(body).font(.subheadline).foregroundStyle(SetupTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(radius: 18)
    }
}

struct AccountDeletionControl: View {
    @State private var showing = false
    var body: some View {
        SettingsRow(
            title: "Delete account",
            symbol: "person.crop.circle.badge.xmark",
            destructive: true
        ) { showing = true }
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
