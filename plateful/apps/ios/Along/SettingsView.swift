import HealthKit
import SwiftUI

/// Apple Health-style monogram button that opens the Profile & Settings sheet from Today.
struct ProfileAvatarButton: View {
    var name: String?
    var email: String?
    var action: () -> Void

    private var initial: String? {
        let source = [name, email]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        guard let first = source?.first(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return String(first).uppercased()
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Daybook.sage)
                    .overlay(Circle().strokeBorder(Daybook.cobalt.opacity(0.18), lineWidth: 0.8))
                if let initial {
                    Text(initial)
                        .font(.system(.callout, weight: .bold))
                        .foregroundStyle(Daybook.cobalt)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                }
            }
            .frame(width: 38, height: 38)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel("Profile and settings")
        .accessibilityIdentifier("today.settings")
    }
}

struct SettingsView: View {
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(BillingStore.self) private var billing
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var cloudSync
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showTerms = false
    @State private var showBackup = false
    @State private var showPaywall = false
    @State private var showSignIn = false
    @State private var showHelp = false
    @State private var restoreAfterSignIn = false
    @State private var confirmDelete = false
    @State private var deleteFailed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    profileSummaryCard
                    account
                    preferences
                    membership
                    data
                    support
                    legal
                    dangerZone
                    disclaimer
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
        }
        .sheet(isPresented: $showTerms) { MembershipTermsView() }
        .sheet(isPresented: $showBackup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        .sheet(isPresented: $showPaywall) { MembershipView(canClose: true) }
        .sheet(isPresented: $showHelp) { AskAlongView().alongSheet() }
        .sheet(isPresented: $showSignIn, onDismiss: {
            if restoreAfterSignIn { restoreAfterSignIn = false; showBackup = true }
        }) {
            SetupSignInSheet(restoreBackup: { restoreAfterSignIn = true; showSignIn = false })
        }
        .sensoryFeedback(.warning, trigger: confirmDelete) { _, isPresented in isPresented }
        .confirmationDialog("Delete your Along data from this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) { deleteLocalData() }
        } message: {
            Text("This deletes your protocol, dose history, notes, Vault vials and BAC water, weight records and setup from this iPhone. Export a backup first if you want to keep them. \(auth.user == nil ? "" : "Your account backup isn’t deleted. ")Your App Store subscription is unchanged.")
        }
        .alert("Your Along data was not deleted", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Reminders could not be removed. Your protocol has been kept. Please try deleting again.")
        }
    }

    private var profileSummaryCard: some View {
        let displayName = auth.user?.displayName
            ?? (store.journal.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : store.journal.name)
            ?? auth.user?.email
            ?? "Your Along"
        let activePeptides = store.journal.protocolPeptides.filter { !$0.isPaused }.count
        let takenCount = store.journal.protocolLogs.filter { $0.status == .taken }.count
        let initials = String(displayName.prefix(1)).uppercased()
        let subtitle: String = {
            if let email = auth.user?.email, email != displayName {
                return email
            }
            return "\(activePeptides) active · \(takenCount) logged"
        }()

        return AppCard(padding: 16) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Daybook.sage)
                    Text(initials.isEmpty ? "A" : initials)
                        .font(.system(.title3, weight: .bold))
                        .foregroundStyle(Daybook.cobalt)
                }
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName)
                        .font(.system(.headline, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Daybook.muted)
                        .monospacedDigit()
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                if billing.isEntitled {
                    Text("Member")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Daybook.sage, in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile.summary")
    }

    private var account: some View {
        SettingsGroup(title: "Account") {
            if let user = auth.user {
                NavigationLink {
                    AccountDetailView()
                } label: {
                    SettingsRowLabel(
                        title: user.email ?? user.displayName ?? "Signed in",
                        detail: cloudSync.conflict != nil ? "Choose which copy to keep" : cloudSyncDetail(cloudSync, auth),
                        symbol: "person.crop.circle.fill"
                    )
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("settings.account")
            } else {
                SettingsRow(
                    title: "Sign in",
                    detail: auth.isConfigured ? "Cloud backup and restore" : "Unavailable in this build",
                    symbol: "person.crop.circle",
                    showsChevron: auth.isConfigured
                ) {
                    showSignIn = true
                }
                .disabled(!auth.isConfigured)
                .accessibilityIdentifier("settings.sign-in")
            }
        }
    }

    private var preferences: some View {
        SettingsGroup(title: "Preferences") {
            NavigationLink {
                ReminderSettingsView(isPage: true)
            } label: {
                SettingsRowLabel(title: "Reminders", detail: reminders.statusText, symbol: "bell")
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("settings.reminders")

            SettingsDivider()

            let unitLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            unitLayout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weight unit")
                        .font(.system(.body, weight: .medium))
                        .foregroundStyle(SetupTheme.ink)
                    Text(store.journal.weightUnit == .kg ? "Kilograms" : "Pounds")
                        .font(.caption)
                        .foregroundStyle(SetupTheme.muted)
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
                set: { shown in store.updateJournal { $0.setWeightHidden(!shown) } }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weight in Progress")
                        .font(.system(.body, weight: .medium))
                        .foregroundStyle(SetupTheme.ink)
                    Text(store.journal.showWeight ? "Shown on Progress" : "Hidden · records kept")
                        .font(.caption)
                        .foregroundStyle(SetupTheme.muted)
                }
            }
            .tint(Daybook.cobalt)
            .frame(minHeight: 52)
            .accessibilityIdentifier("settings.hideWeight")

            SettingsDivider()

            NavigationLink { AppleWeightImportView() } label: {
                SettingsRowLabel(title: "Apple Health", detail: appleHealthDetail, symbol: "heart")
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("settings.appleHealth")
        }
    }

    private var membership: some View {
        SettingsGroup(title: "Along Plus") {
            SettingsRow(
                title: billing.isEntitled ? "Along Plus" : "Free plan",
                detail: billing.isEntitled ? "Active on this Apple ID" : "Free for one peptide · Plus adds the rest",
                symbol: "creditcard"
            ) { showPaywall = true }
                .accessibilityIdentifier("settings.membership")
            SettingsDivider()
            SettingsRow(
                title: billing.isBusy ? "Restoring…" : "Restore purchases",
                detail: billing.notice ?? "For this Apple ID",
                symbol: "arrow.clockwise",
                showsChevron: false
            ) {
                Task { await billing.restore() }
            }
            .disabled(billing.isBusy)
            .accessibilityIdentifier("settings.restore")
        }
    }

    private var data: some View {
        SettingsGroup(title: "Data") {
            NavigationLink {
                JournalBackupView(journal: { store.journal }, replace: store.restoreJournal, isPushed: true)
            } label: {
                SettingsRowLabel(title: "Backup & restore", detail: "JSON for moving phones", symbol: "externaldrive")
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("settings.backup")
            SettingsDivider()
            ShareLink(item: store.exportText, preview: SharePreview("Along export")) {
                SettingsRowLabel(title: "Export history", detail: "Plain-text summary", symbol: "square.and.arrow.up")
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("settings.export")
        }
    }

    private var support: some View {
        SettingsGroup(title: "Support") {
            SettingsRow(title: "Ask Along", detail: "Help with your records", symbol: "questionmark.bubble") {
                showHelp = true
            }
            .accessibilityIdentifier("settings.help")
            SettingsDivider()
            NavigationLink {
                PrivacyView(isPushed: true)
            } label: {
                SettingsRowLabel(title: "Privacy & your data", detail: "What Along stores", symbol: "lock")
            }
            .buttonStyle(SetupPressStyle())
            SettingsDivider()
            SettingsInfoRow(
                title: "Version",
                detail: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—",
                symbol: "info.circle"
            )
        }
    }

    private var legal: some View {
        SettingsGroup(title: "Legal") {
            if let legal = AppLegalLinks.load() ?? billing.configuration.value.map({
                AppLegalLinks(termsURL: $0.termsURL, privacyURL: $0.privacyURL, eulaURL: $0.eulaURL)
            }) {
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
                SettingsRow(title: "Terms of use", symbol: "doc.text") { showTerms = true }
                SettingsDivider()
                NavigationLink {
                    PrivacyView(isPushed: true)
                } label: {
                    SettingsRowLabel(title: "Privacy policy", symbol: "hand.raised")
                }
                .buttonStyle(SetupPressStyle())
            }
        }
    }

    private var dangerZone: some View {
        SettingsGroup {
            SettingsRow(
                title: store.accountID == nil ? "Delete data on this iPhone" : "Delete this account’s local data",
                detail: "Removes data on this iPhone",
                symbol: "trash",
                destructive: true
            ) {
                confirmDelete = true
            }
            .accessibilityIdentifier("settings.delete")
        }
    }

    private var disclaimer: some View {
        Text("Along tracks peptide protocols for adults. It never recommends peptides, doses or schedules, and it is not medical advice.")
            .font(.caption)
            .foregroundStyle(SetupTheme.muted)
            .padding(.horizontal, 4)
    }

    private var appleHealthDetail: String {
        if store.journal.hasSampleData || store.journal.isDesignPreview == true {
            return "Unavailable in preview"
        }
        if !HKHealthStore.isHealthDataAvailable() {
            return "Unavailable on this device"
        }
        return "Import weigh-ins"
    }

    private func deleteLocalData() {
        Task {
            if reminders.deliveryEnabled, !(await reminders.reset()) {
                deleteFailed = true
                return
            }
            store.clearJournal()
            AlongWidgetStore.clear()
        }
    }
}

@MainActor private func cloudSyncDetail(_ cloudSync: CloudSync, _ auth: AuthStore) -> String {
    if cloudSync.isSyncing { return "Syncing…" }
    if let message = cloudSync.message ?? auth.message { return message }
    if let synced = cloudSync.lastSyncedAt {
        return "Last synced \(synced.formatted(date: .abbreviated, time: .shortened))"
    }
    return auth.isConfigured ? "Cloud backup on" : "Saved on this iPhone"
}

/// Sync, sign out and deletion for the signed-in account.
private struct AccountDetailView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var cloudSync

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SettingsGroup(title: "Backup") {
                    SettingsInfoRow(
                        title: auth.user?.email ?? auth.user?.displayName ?? "Signed in",
                        detail: cloudSyncDetail(cloudSync, auth),
                        symbol: "person.crop.circle.fill"
                    )
                    if cloudSync.conflict != nil {
                        SettingsDivider()
                        AccountBackupChoice()
                    } else if cloudSync.message != nil {
                        SettingsDivider()
                        SettingsRow(title: "Retry backup", symbol: "arrow.clockwise") { Task { await cloudSync.prepare() } }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SettingsGroup(title: "Account") {
                        SettingsRow(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right", showsChevron: false) {
                            auth.signOut()
                        }
                        SettingsDivider()
                        AccountDeletionControl()
                    }
                    Text("Signing out doesn’t delete anything. Records saved on this iPhone stay here, and this account’s history reopens when you sign in again.")
                        .font(.caption)
                        .foregroundStyle(SetupTheme.muted)
                        .padding(.horizontal, 4)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AccountBackupChoice: View {
    @Environment(CloudSync.self) private var sync
    @State private var choose = false

    var body: some View {
        SettingsRow(
            title: "Choose which copy to keep",
            detail: "Two versions exist — pick one",
            symbol: "arrow.triangle.2.circlepath"
        ) { choose = true }
            .confirmationDialog("Which copy should Along keep?", isPresented: $choose) {
                Button("Use account backup", role: .destructive) { sync.resolveConflict(useAccount: true) }
                Button("Use this iPhone’s copy", role: .destructive) { sync.resolveConflict(useAccount: false) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The version you choose will replace the other copy. You can export this iPhone’s copy from Backup & restore first.")
            }
    }
}

private struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title, !title.isEmpty {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(SetupTheme.muted)
                    .padding(.leading, 4)
            }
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
                    Text("Help improve Along by sharing actions such as finishing setup and saving a first log. Your records and account details are excluded.")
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
    /// True when pushed inside another navigation stack; otherwise it is a sheet.
    var isPushed = false

    var body: some View {
        if isPushed {
            content
        } else {
            NavigationStack {
                content
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                privacyBlock(
                    title: "On this iPhone",
                    body: "Along stores your protocol, injection sites, check-ins, notes, Vault records, weight plans and setup answers in the app’s private storage."
                )
                privacyBlock(
                    title: "Apple Health",
                    body: "With permission, Along reads weight when you request an import. Only the weigh-ins you confirm join your history and can appear in exports and account backups. Along never writes to Apple Health."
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
                    body: "Ask Along answers questions using your on-device log. When optional online topic classification is enabled, only the wording of your question is sent to route the topic — never your history records or notes."
                )
                privacyBlock(
                    title: "Crash reports",
                    body: "When enabled in release builds, optional Firebase Crashlytics diagnostics help us diagnose crashes. It is never used for analytics or advertising, and your records are excluded."
                )
                privacyBlock(
                    title: "Exports",
                    body: "Shared backups, PDF reports and CSV files are unencrypted. Deleting local data clears this iPhone only."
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
    @State private var confirmFinalDelete = false
    private var pending: Bool { auth.journals?.deletionPending == true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(pending
                         ? "Your deletion request is saved. Confirm your identity to finish removing this account."
                         : "This permanently removes your Along account, cloud backup and this account’s data on this iPhone. You can export a copy before continuing.")
                    Text("Manage any active subscription separately in your Apple Account.")
                    if let email = auth.user?.email { Text(email).font(.headline) }
                    if auth.user?.provider == "password" {
                        SecureField("Account password", text: $password).textContentType(.password)
                            .accessibilityIdentifier("account.delete.password")
                    }
                    if auth.isBusy { ProgressView("Deleting account…") }
                    else {
                        Button(pending ? "Finish deleting account" : "Permanently delete account", role: .destructive) {
                            confirmFinalDelete = true
                        }
                        .disabled(auth.user?.provider == "password" && password.isEmpty)
                        .accessibilityIdentifier("account.delete.confirm")
                        .confirmationDialog("Permanently delete this account?", isPresented: $confirmFinalDelete, titleVisibility: .visible) {
                            Button("Delete account", role: .destructive) {
                                let entered = password
                                password = ""
                                Task { await auth.deleteAccount(password: entered, reminders: reminders) }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("This removes your account, its cloud backup and this account’s data on this iPhone. It can’t be undone.")
                        }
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
