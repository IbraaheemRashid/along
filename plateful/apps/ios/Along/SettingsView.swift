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
                    .fill(Daybook.tint)
                    .overlay(Circle().strokeBorder(Daybook.cobalt.opacity(0.18), lineWidth: 0.8))
                if let initial {
                    Text(initial)
                        .font(.system(.callout, weight: .bold))
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: Sheet?
    @State private var restoreAfterSignIn = false
    @State private var confirmDelete = false
    @State private var deleteFailed = false
    private let lock = AppLock.shared

    private enum Sheet: String, Identifiable {
        case name, membership, signIn, backup, ask
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ProfileHero(name: displayName)
                    you
                    tracking
                    privacy
                    records
                    help
                    SettingsGroup {
                        SettingsButton(title: store.accountID == nil ? "Delete journal" : "Delete this account’s local data",
                                       detail: "Clears everything from this iPhone", symbol: "trash.fill", first: true, destructive: true,
                                       chevron: false, identifier: "settings.delete") { confirmDelete = true }
                            .confirmationDialog("Delete this journal from this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Delete everything", role: .destructive) { deleteLocalData() }
                            } message: {
                                Text("This deletes your protocol, dose history, notes, Vault vials and BAC water, weight records and setup from this iPhone. Save a backup first if you want to keep them. \(auth.isSignedIn ? "Your account and its cloud backup stay." : "This can’t be undone.")")
                            }
                    }
                    footer
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 36)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .overlay(alignment: .top) {
                // This sheet covers the app's own messages, such as the one after an import.
                if let toast = store.toast {
                    AlongToast(text: toast, identifier: "settings.toast")
                        .padding(.horizontal, 20).padding(.top, 8)
                        .allowsHitTesting(false)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.2) : DaybookMotion.toast, value: store.toast)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
        }
        .sheet(item: $sheet, onDismiss: {
            if restoreAfterSignIn { restoreAfterSignIn = false; sheet = .backup }
        }) { item in
            switch item {
            case .name: ProfileNameSheet()
            case .membership: MembershipView(canClose: true)
            case .signIn: SetupSignInSheet(restoreBackup: { restoreAfterSignIn = true; sheet = nil })
            case .backup: JournalBackupView(journal: { store.journal }, replace: store.restoreJournal)
            case .ask:
                AskAlongView { tab, segment in
                    // Closing Profile takes the chat with it.
                    if let segment { store.progressSegmentRequest = segment }
                    store.selectedTab = tab
                    dismiss()
                }
            }
        }
        .sensoryFeedback(.warning, trigger: confirmDelete) { _, isPresented in isPresented }
        .alert("Your journal was not deleted", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Reminders could not be removed. Your protocol has been kept. Please try deleting again.")
        }
    }

    private var journalName: String? {
        let name = store.journal.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
    private var displayName: String { journalName ?? auth.user?.displayName ?? "Your journal" }

    private var you: some View {
        SettingsGroup {
            SettingsButton(title: "Your name", value: journalName ?? auth.user?.displayName ?? "Add", symbol: "person.fill", first: true,
                           identifier: "settings.name") { sheet = .name }
            if let user = auth.user {
                SettingsLink(title: "Account", detail: cloudSync.conflict != nil ? "Choose which journal to keep" : cloudSyncDetail(cloudSync, auth),
                             symbol: "icloud.fill", identifier: "settings.account") { AccountDetailView() }
                    .accessibilityValue(user.email ?? "")
            } else {
                SettingsButton(title: "Sign in", detail: auth.isConfigured ? "Opens your account’s journal. This one stays on this iPhone." : "Unavailable in this build",
                               symbol: "icloud.fill", chevron: auth.isConfigured, identifier: "settings.sign-in") { sheet = .signIn }
                    .disabled(!auth.isConfigured)
            }
            SettingsButton(title: "Membership", value: billing.isEntitled ? "Active" : "See plans", symbol: "star.fill",
                           identifier: "settings.membership") { sheet = .membership }
        }
    }

    private var tracking: some View {
        SettingsGroup(title: "Tracking") {
            SettingsLink(title: "Reminders", value: reminders.preferences.isEnabled ? "On" : "Off", symbol: "bell.fill", first: true,
                         identifier: "settings.reminders") { ReminderSettingsView() }
            SettingsToggle(title: "Track weight", detail: !store.journal.showWeight && !store.journal.weights.isEmpty ? "Your weigh-ins are kept" : nil,
                           symbol: "scalemass.fill", identifier: "settings.hideWeight",
                           isOn: Binding(get: { store.journal.showWeight },
                                         set: { shown in withAnimation(DaybookMotion.out(0.24)) { _ = store.updateJournal { $0.setWeightHidden(!shown) } } }))
            if store.journal.showWeight {
                SettingsLine(title: "Weight unit", symbol: "ruler.fill") {
                    AppSegmentedPicker(options: [(WeightUnit.kg, "kg", "settings.unit.kg"), (.lb, "lb", "settings.unit.lb")],
                                       selection: Binding(get: { store.journal.weightUnit }, set: { unit in store.updateJournal { $0.weightUnit = unit } }))
                        .frame(maxWidth: 132)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("settings.weightUnit")
                SettingsLink(title: "Import from Apple Health", symbol: "heart.fill", identifier: "settings.appleHealth") { AppleWeightImportView() }
            }
        }
    }

    private var privacy: some View {
        SettingsGroup(title: "Privacy") {
            let method = lock.method
            SettingsToggle(title: method == .passcode || method == .unavailable ? "App Lock" : "Lock with \(method.title)",
                           detail: method == .unavailable ? "Set a passcode on this device first" : "Also hides names in widgets and Siri",
                           symbol: method.symbol, first: true, identifier: "settings.lock",
                           isOn: Binding(get: { lock.isEnabled }, set: { on in Task { await lock.setEnabled(on) } }))
                .disabled(lock.isChecking || (method == .unavailable && !lock.isEnabled))
            SettingsLink(title: "Privacy and your data", symbol: "hand.raised.fill", identifier: "settings.privacy") { PrivacyView(isPushed: true) }
        }
    }

    private var records: some View {
        SettingsGroup(title: "Your records") {
            SettingsLink(title: "Import from another app", detail: "Shotsy or any CSV", symbol: "square.and.arrow.down.fill", first: true,
                         identifier: "settings.import") { TrackerImportView() }
            SettingsLink(title: "Export a report", detail: "PDF or CSV", symbol: "square.and.arrow.up.fill",
                         identifier: "settings.export") { TrackerExportView() }
            SettingsLink(title: "Backup & restore", symbol: "externaldrive.fill", identifier: "settings.backup") {
                JournalBackupView(journal: { store.journal }, replace: store.restoreJournal, readableCopy: store.exportText, isPushed: true)
            }
        }
    }

    private var help: some View {
        SettingsGroup(title: "Help") {
            SettingsButton(title: "Ask Along", detail: "Your records and how things work", symbol: "bubble.left.and.text.bubble.right.fill", first: true,
                           identifier: "settings.help") { sheet = .ask }
            SettingsLink(title: "Terms and policies", symbol: "doc.text.fill", identifier: "settings.legal") { LegalView() }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Along is a tracker for adults. It never recommends peptides, doses or schedules, and it isn’t medical advice.")
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")").monospacedDigit()
        }
        .font(.footnote).foregroundStyle(Daybook.muted)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 6)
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

/// The journal's cover: whose it is, how long it has been kept and how much is in it.
private struct ProfileHero: View {
    @Environment(JournalStore.self) private var store
    var name: String

    private var active: Int { store.journal.protocolPeptides.filter { !$0.isPaused }.count }
    private var taken: Int { store.journal.protocolLogs.filter { $0.status == .taken }.count }
    private var since: String {
        let start = store.journal.startDate
        let first = store.journal.protocolLogs.map { $0.dayKey }.min().flatMap { DayIdentity.date(for: $0) } ?? start
        return "Since " + min(first, start).formatted(.dateTime.day().month(.abbreviated).year())
    }
    private var tracked: String { "\(active) \(active == 1 ? "peptide" : "peptides") tracked" }

    var body: some View {
        DetailHero(rgb: (red: 0.16, green: 0.33, blue: 0.95)) {
            Text(name).font(.title2.weight(.bold)).tracking(-0.4).lineLimit(2).minimumScaleFactor(0.75)
            Label(since, systemImage: "calendar").labelStyle(HeroLineStyle())
            Label(tracked, systemImage: "list.clipboard.fill").labelStyle(HeroLineStyle())
        } art: {
            CountStamp(count: taken, rim: taken == 1 ? "Dose logged" : "Doses logged")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name). \(tracked), \(taken) \(taken == 1 ? "dose" : "doses") logged.")
        .accessibilityIdentifier("profile.summary")
    }
}

private struct ProfileNameSheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var name = ""

    var body: some View {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Your name", closeID: "profile.name.cancel") { dismiss() }
            FormCard {
                FormTextLine(title: "Name", placeholder: auth.user?.displayName ?? "First name", text: $name, first: true,
                             capitals: .words, identifier: "profile.name.field")
                    .focused($focused)
            }
            .padding(.horizontal, 20).padding(.top, 14)
            Text("Shown on your profile and the reports you share.")
                .font(.footnote).foregroundStyle(Daybook.muted).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26).padding(.top, 10)
            Spacer(minLength: 0)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: "Save", enabled: clean != store.journal.name, identifier: "profile.name.save") {
                guard store.updateJournal({ $0.name = clean }) else { return }
                dismiss()
            }
            .alongActionBar()
        }
        .appBackground()
        .onAppear { name = store.journal.name; focused = true }
        .onChange(of: name) { _, typed in
            if typed.count > JournalValidation.nameLimit { name = String(typed.prefix(JournalValidation.nameLimit)) }
        }
        .alongSheet(detents: [.height(300), .large])
    }
}

/// Published terms and policies when this build has them, drafts otherwise.
private struct LegalView: View {
    @Environment(BillingStore.self) private var billing
    @State private var showTerms = false

    var body: some View {
        let links = AppLegalLinks.load() ?? billing.configuration.value.map {
            AppLegalLinks(termsURL: $0.termsURL, privacyURL: $0.privacyURL, eulaURL: $0.eulaURL)
        }
        ScrollView {
            SettingsGroup {
                if let links {
                    link("Terms of Service", symbol: "doc.text.fill", to: links.termsURL, first: true)
                    link("Privacy Policy", symbol: "hand.raised.fill", to: links.privacyURL)
                    link("License agreement (EULA)", symbol: "signature", to: links.eulaURL)
                } else {
                    SettingsButton(title: "Terms of use", symbol: "doc.text.fill", first: true, identifier: "legal.terms") { showTerms = true }
                    SettingsLink(title: "Privacy policy", symbol: "hand.raised.fill", identifier: "legal.privacy") { PrivacyView(isPushed: true) }
                }
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle("Terms and policies").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showTerms) { MembershipTermsView() }
    }

    private func link(_ title: String, symbol: String, to url: URL, first: Bool = false) -> some View {
        Link(destination: url) {
            SettingsLine(title: title, symbol: symbol, first: first, endSymbol: "arrow.up.right") { EmptyView() }
        }
        .buttonStyle(SettingsPressStyle())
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
            VStack(alignment: .leading, spacing: 24) {
                SettingsGroup(title: "Cloud backup") {
                    SettingsLine(title: auth.user?.email ?? auth.user?.displayName ?? "Signed in", detail: cloudSyncDetail(cloudSync, auth),
                                 symbol: "icloud.fill", first: true, isAddress: true) { EmptyView() }
                    if cloudSync.conflict != nil {
                        AccountBackupChoice()
                    } else if cloudSync.message != nil {
                        SettingsButton(title: "Try again", symbol: "arrow.clockwise", chevron: false, identifier: "account.retry") {
                            Task { await cloudSync.prepare() }
                        }
                    }
                }
                SettingsGroup(title: "Account", footer: "Signing out doesn’t delete anything. Records on this iPhone stay here, and this account’s journal reopens when you sign in again.") {
                    SettingsButton(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right", first: true, chevron: false,
                                   identifier: "account.sign-out") { auth.signOut() }
                    AccountDeletionControl()
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("Account").navigationBarTitleDisplayMode(.inline)
    }
}

struct AccountBackupChoice: View {
    @Environment(CloudSync.self) private var sync
    @State private var choose = false

    var body: some View {
        SettingsButton(title: "Choose which journal to keep", detail: "Your account and this iPhone have different versions",
                       symbol: "arrow.triangle.2.circlepath", identifier: "account.conflict") { choose = true }
            .confirmationDialog("Which journal should Along keep?", isPresented: $choose, titleVisibility: .visible) {
                Button("Use account backup", role: .destructive) { sync.resolveConflict(useAccount: true) }
                Button("Use this iPhone’s journal", role: .destructive) { sync.resolveConflict(useAccount: false) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The version you choose replaces the other copy. You can save this iPhone’s journal from Backup & restore first.")
            }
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
    /// True when pushed inside another navigation stack; otherwise it is a sheet.
    var isPushed = false

    var body: some View {
        if isPushed {
            content
        } else {
            NavigationStack {
                content
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your journal stays on this iPhone unless you sign in or share it.")
                        .font(.title2.weight(.bold)).tracking(-0.4).foregroundStyle(Daybook.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Here is exactly what goes where.").font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    topic("On this iPhone", symbol: "iphone", first: true,
                          "Your protocol, doses, injection sites, check-ins, notes, Vault records, weight plans and setup answers are kept in the app’s private storage.")
                    topic("Cloud backup", symbol: "icloud.fill", "Only when you’re signed in. Along syncs one backup under your account so you can restore it on another device.")
                    topic("Apple Health", symbol: "heart.fill", "Along reads weight only when you ask for an import, and only the weigh-ins you confirm join your journal. They can then appear in exports and account backups. Along never writes to Apple Health.")
                    topic("Ask Along", symbol: "bubble.left.fill", "Answers come from the log on your device. If you turn on online AI, only your question and the topic before it are sent, never your records or notes.")
                    topic("Membership", symbol: "star.fill", "Billed through Apple’s App Store and checked with Superwall to keep your access up to date. Along never sees or stores payment details.")
                    topic("Crash reports", symbol: "ladybug.fill", "Some release builds send crash diagnostics through Firebase Crashlytics. They never include your journal and are never used for analytics or advertising.")
                    topic("Files you share", symbol: "square.and.arrow.up.fill", "Backups, PDF reports and CSV files are not encrypted. Deleting local data clears this iPhone only, not copies you saved elsewhere.")
                }
                .padding(.horizontal, 16)
                .daybookCard()
                if analytics.isEnabled {
                    UsageAnalyticsToggle().padding(.horizontal, 16).padding(.vertical, 6).daybookCard()
                }
                if let privacyURL = AppLegalLinks.load()?.privacyURL ?? billing.configuration.value?.privacyURL {
                    Link(destination: privacyURL) {
                        Label("Read the full privacy policy", systemImage: "arrow.up.right").labelStyle(TightLabelStyle())
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt).frame(minHeight: 44)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func topic(_ title: String, symbol: String, first: Bool = false, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge) }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Daybook.ink)
                    Text(text).font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AccountDeletionControl: View {
    @State private var showing = false
    var body: some View {
        SettingsButton(title: "Delete account", symbol: "person.crop.circle.badge.xmark", destructive: true, chevron: false,
                       identifier: "account.delete") { showing = true }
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
    private var needsPassword: Bool { auth.user?.provider == "password" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(pending
                         ? "Your deletion request is saved. Confirm it’s you to finish removing this account."
                         : "This permanently removes your account, its cloud backup and this account’s journal on this iPhone.")
                        .font(.body).foregroundStyle(Daybook.ink)
                    FormCard {
                        if let email = auth.user?.email { FactLine(title: "Account", value: email, first: true, isAddress: true) }
                        FactLine(title: "Membership", value: "Cancel in your Apple Account", first: auth.user?.email == nil)
                    }
                    if !pending {
                        Text("An active membership isn’t cancelled by this. You can save a copy of your journal from Backup & restore before you continue.")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                    }
                    if needsPassword {
                        AlongFormField(text: $password, kind: .password, placeholder: "Account password", identifier: "account.delete.password")
                    }
                    if let message = auth.message { Text(message).font(.footnote).foregroundStyle(Daybook.ink) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(20)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { deleteButton.alongActionBar() }
            .appBackground()
            .navigationTitle("Delete account").navigationBarTitleDisplayMode(.inline)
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

    private var deleteButton: some View {
        Button(role: .destructive) {
            // Typing the password is already a deliberate step. Without one, ask again.
            if needsPassword { delete() } else { confirmFinalDelete = true }
        } label: {
            HStack(spacing: 8) {
                if auth.isBusy { ProgressView().tint(.white) }
                Text(auth.isBusy ? "Deleting account…" : pending ? "Finish deleting account" : "Permanently delete account")
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .font(.body.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(red: 0.78, green: 0.13, blue: 0.15), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .disabled(auth.isBusy || (needsPassword && password.isEmpty))
        .opacity(needsPassword && password.isEmpty ? 0.45 : 1)
        .accessibilityIdentifier("account.delete.confirm")
        .confirmationDialog("Permanently delete this account?", isPresented: $confirmFinalDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your account, its cloud backup and this account’s journal on this iPhone. It can’t be undone.")
        }
    }

    private func delete() {
        let entered = password
        password = ""
        Task { await auth.deleteAccount(password: entered, reminders: reminders) }
    }
}
