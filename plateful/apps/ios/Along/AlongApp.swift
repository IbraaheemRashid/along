import SwiftUI
import UserNotifications
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

@MainActor @Observable final class ReminderInbox {
    static let shared = ReminderInbox()
    var pending: ReminderDestination?
}

final class AlongNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let destination = ReminderDestination(identifier: response.notification.request.identifier,
                                                    deliveredAt: response.notification.date) else { return }
        await MainActor.run { ReminderInbox.shared.pending = destination }
    }
}

@main struct AlongApp: App {
    @UIApplicationDelegateAdaptor(AlongNotificationDelegate.self) private var notificationDelegate
    @State private var journals: AccountJournals
    @State private var reminders: ReminderStore
    @State private var previewReminders: ReminderStore
    @State private var billing: BillingStore
    @State private var previewBilling: BillingStore
    @State private var attribution: AttributionStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var needsOpenEvent = true
    @State private var inactiveAnalytics = AnalyticsClient(info: [:])
    @State private var analytics: AnalyticsClient
    @State private var auth: AuthStore

    private struct ReminderSelection: Equatable {
        let profile: ObjectIdentifier
        let sources: [DoseReminderSource]
        let batches: [BatchExpiryReminderSource]
        let enabledForProfile: Bool
    }

    init() {
        // Firebase must configure before any Auth/Firestore-touching state inits.
        CrashReporting.start()
        FirebaseBootstrap.configureIfNeeded()
        let profiles = AccountJournals(device: JournalStore())
        let identity = AuthStore(journals: profiles)
        identity.start()
        _journals = State(initialValue: profiles)
        _auth = State(initialValue: identity)
        _reminders = State(initialValue: ReminderStore())
        _previewReminders = State(initialValue: ReminderStore(deliveryEnabled: false))
        let arguments = ProcessInfo.processInfo.arguments
        let reviewFlags = ["--ui-testing", "--test-journal", "--onboarding-step", "--review-onboarding", "--setup-step"]
        let isReview = !Set(arguments).isDisjoint(with: reviewFlags)
            || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        let metrics = isReview ? AnalyticsClient(info: [:]) : AnalyticsClient()
        _billing = State(initialValue: BillingStore(configuration: BillingConfiguration.forCurrentLaunch()) {
            guard !profiles.deletionPending, !profiles.chooseDeviceJournal,
                  profiles.active.journal.isDesignPreview != true, !profiles.active.journal.hasSampleData else { return }
            metrics.track(.purchaseCompleted)
        })
        _previewBilling = State(initialValue: BillingStore(configuration: .unconfigured(["Local billing preview"])))
        _attribution = State(initialValue: AttributionStore())
        _analytics = State(initialValue: metrics)
    }

    var body: some Scene {
        WindowGroup {
            let store = journals.active
            let ownsReminders = !journals.deletionPending && !journals.chooseDeviceJournal && store.journal.isDesignPreview != true && !store.journal.hasSampleData
            Group {
                if journals.deletionPending { AccountDeletionView() }
                else if journals.chooseDeviceJournal {
                    DeviceJournalChoice(openLocal: journals.openDeviceJournal)
                } else { RootView() }
            }
                .id(ObjectIdentifier(store))
                .environment(store)
                .environment(store.journal.isDesignPreview == true || store.journal.hasSampleData ? previewReminders : reminders)
                .environment(store.journal.isDesignPreview == true || store.journal.hasSampleData ? previewBilling : billing)
                .environment(attribution)
                .environment(ownsReminders ? analytics : inactiveAnalytics)
                .environment(auth)
                .environment(journals.sync)
                .tint(Theme.accent)
                .task(id: ReminderSelection(profile: ObjectIdentifier(store), sources: store.reminderSources,
                                            batches: store.journal.batchExpiryReminderSources, enabledForProfile: ownsReminders)) {
                    guard !Task.isCancelled, !journals.deletionPending else { return }
                    _ = await reminders.sync(sources: ownsReminders ? store.reminderSources : [],
                                             batchExpiries: ownsReminders ? store.journal.batchExpiryReminderSources : [])
                }
                .onChange(of: journals.deletionPending, initial: true) { _, pending in
                    if pending { AlongWidgetStore.clear() }
                }
                .onChange(of: journals.chooseDeviceJournal, initial: true) { _, choosing in
                    if choosing { AlongWidgetStore.clear() }
                }
                .onChange(of: auth.user?.id) { oldID, newID in
                    if oldID != nil && newID == nil { AlongWidgetStore.clear() }
                }
                .onOpenURL { url in
                    if url.scheme?.lowercased() == "along" {
                        let destination = url.host?.lowercased() ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
                        if destination.isEmpty || destination == "today" {
                            journals.active.selectedTab = 0
                            journals.active.homeTodayRequest += 1
                        }
                    }
                    #if canImport(GoogleSignIn)
                    _ = GIDSignIn.sharedInstance.handle(url)
                    #endif
                }
                .task { await attribution.start() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background { needsOpenEvent = true }
            guard phase == .active, needsOpenEvent else { return }
            needsOpenEvent = false
            let journal = journals.active.journal
            guard !journals.deletionPending, !journals.chooseDeviceJournal,
                  journal.isDesignPreview != true, !journal.hasSampleData else { return }
            analytics.opened()
        }
    }
}
private struct DeviceJournalChoice: View {
    var openLocal: () -> Void
    @State private var showSignIn = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose your data").setupTitleFont().foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                Text("Sign in for your account history, or open the separate Along data saved on this iPhone.")
                    .font(.body).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Sign in", identifier: "account.choose-sign-in") { showSignIn = true }
                Button("Open data on this iPhone", action: openLocal)
                    .font(.body).foregroundStyle(Daybook.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .appBackground()
        .sheet(isPresented: $showSignIn) { SetupSignInSheet(restoreBackup: nil) }
    }
}

struct RootView: View {
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(BillingStore.self) private var billing
    @Environment(AttributionStore.self) private var attribution
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var cloudSync
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var reminderSheet: DoseSheet.Mode?
    @State private var tutorialStep: AppTutorialStep?
    var showsDevTools = true
    var syncsWidget = true
    private var shouldSyncWidget: Bool { syncsWidget && showsDevTools }
    #if DEBUG
    @State private var showDevLab = false
    #endif
    private var colorScheme: ColorScheme? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing") && arguments.contains("--dark-review") { return .dark }
        #endif
        return nil
    }
    private var previewAccess: Bool {
        #if DEBUG
        store.journal.isDesignPreview == true
        #else
        false
        #endif
    }
    var body: some View {
        @Bindable var store = store
        Group {
            if (!billing.hasCheckedEntitlements && !previewAccess) || (cloudSync.isSyncing && !store.hasPersonalRecords) {
                ProgressView("Opening your space…").frame(maxWidth: .infinity, maxHeight: .infinity).pageBackground()
            } else if store.journal.hasOnboarded {
                VStack(spacing: 0) {
                    if previewAccess || store.journal.hasSampleData {
                        let tutorialDimmed = store.journal.hasCompletedAppTutorial != true && tutorialStep != nil
                        HStack(spacing: 8) {
                            if !typeSize.isAccessibilitySize {
                                Image(systemName: "book.closed.fill")
                                    .foregroundStyle(tutorialDimmed ? Daybook.muted : Daybook.cobalt)
                                    .accessibilityHidden(true)
                                Text("Along").font(.system(.subheadline, weight: .bold)).tracking(-0.2)
                                Spacer(minLength: 4)
                            }
                            Text(store.journal.hasSampleData ? "Sample data" : "Local preview")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(tutorialDimmed ? Daybook.muted : Daybook.cobalt)
                                .padding(.horizontal, 10).padding(.vertical, 3)
                                .background(tutorialDimmed ? Daybook.paper : Daybook.sage, in: Capsule())
                                .accessibilityIdentifier("journal.preview")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(tutorialDimmed ? Daybook.muted : Daybook.ink)
                        .padding(.horizontal, 20).padding(.vertical, 6)
                        .background(Daybook.paper)
                    }
                    TabView(selection: $store.selectedTab) {
                        HomeView().tabItem { Label("Today", systemImage: "house.fill") }.tag(0)
                        ProtocolPeptidesView(isTab: true)
                            .tabItem { Label("Protocol", systemImage: "list.bullet.rectangle.portrait") }.tag(1)
                        ProgressScreen().tabItem { Label("Progress", systemImage: "chart.bar.xaxis") }.tag(2)
                        VaultView().tabItem { Label("Vault", systemImage: "archivebox") }.tag(3)
                    }
                }
                // Overlay the whole shell (preview banner + tabs). ignoresSafeArea
                // so Along / Local preview above Vault and Today is dimmed too;
                // hole math uses the overlay’s own global frame so it stays aligned.
                .environment(\.appTutorialStep, tutorialStep)
                .overlay {
                    if store.journal.hasCompletedAppTutorial != true, let tutorialStep {
                        AppTutorialOverlay(step: tutorialStep, onNext: advanceTutorial, onSkip: finishTutorial)
                            .ignoresSafeArea()
                    }
                }
                .onAppear(perform: startTutorialIfNeeded)
                .onChange(of: store.journal.hasOnboarded) { _, onboarded in
                    if onboarded { startTutorialIfNeeded() }
                }
                .tint(Daybook.cobalt)
                .sheet(item: $reminderSheet) { DoseSheet(mode: $0) }
                .onChange(of: ReminderInbox.shared.pending, initial: true) { _, destination in
                    guard let destination else { return }
                    ReminderInbox.shared.pending = nil
                    guard let slot = store.slot(for: destination) else { return }
                    store.selectedTab = 0
                    reminderSheet = .slot(slot)
                }
            } else { SetupFlowView() }
        }
        .safeAreaInset(edge: .top) {
            if cloudSync.conflict != nil && !store.journal.hasOnboarded {
                AccountBackupChoice().padding(.horizontal)
            }
        }
        .preferredColorScheme(colorScheme)
        .task(id: ObjectIdentifier(billing)) { await billing.start() }
        .task(id: auth.user?.id) {
            guard !previewAccess, !store.journal.hasSampleData else { return }
            billing.syncIdentity(userID: auth.user?.id)
        }
        .task(id: store.journal.hasOnboarded) {
            if store.journal.hasOnboarded {
                _ = await attribution.capture(from: store.journal.setupProfile ?? store.setup)
                if !previewAccess, !store.journal.hasSampleData {
                    let attributes = await attribution.campaignAttributes()
                    billing.syncAttributes(attributes)
                }
            }
        }
        .task(id: ObjectIdentifier(cloudSync)) { await cloudSync.prepare() }
        .onChange(of: store.journal) { _, _ in cloudSync.changed() }
        .onChange(of: store.journal, initial: true) { _, journal in
            if shouldSyncWidget {
                AlongWidgetStore.sync(journal: journal, referenceDate: store.referenceDate, hasPlus: store.hasPlus)
            }
        }
        .onChange(of: store.referenceDate) { _, date in
            if shouldSyncWidget {
                AlongWidgetStore.sync(journal: store.journal, referenceDate: date, hasPlus: store.hasPlus)
            }
        }
        .onChange(of: store.setup) { _, _ in cloudSync.changed() }
        // Plus comes only from BillingStore's verified entitlement. Until billing has
        // checked, nothing is paused, so a slow launch never hides doses or reminders.
        .onChange(of: PlusMirror(entitled: billing.isEntitled, checked: billing.hasCheckedEntitlements, store: ObjectIdentifier(store)),
                  initial: true) { _, mirror in
            store.hasPlus = mirror.checked ? mirror.entitled : true
            if shouldSyncWidget {
                AlongWidgetStore.sync(journal: store.journal, referenceDate: store.referenceDate, hasPlus: store.hasPlus)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.referenceDate = .now
                if shouldSyncWidget {
                    AlongWidgetStore.sync(journal: store.journal, referenceDate: store.referenceDate, hasPlus: store.hasPlus)
                }
                Task {
                    await cloudSync.prepare()
                    await billing.refresh()
                    await reminders.refresh()
                    guard auth.journals == nil || auth.journals?.active === store else { return }
                    if reminders.preferences.isEnabled {
                        _ = await reminders.sync(sources: store.reminderSources,
                                                batchExpiries: store.journal.batchExpiryReminderSources)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in store.referenceDate = .now }
        #if DEBUG
        .overlay(alignment: .topTrailing) {
            if showsDevTools && !store.journal.hasOnboarded && store.setup.step == .welcome {
                Button { showDevLab = true } label: {
                    Image(systemName: "wrench.and.screwdriver").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SetupTheme.muted).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Dev Lab").accessibilityIdentifier("dev.open").padding(.trailing, 12)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if showsDevTools && store.journal.hasOnboarded {
                Button { showDevLab = true } label: {
                    Image(systemName: "wrench.and.screwdriver").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SetupTheme.muted).frame(width: 36, height: 36)
                        .background(.regularMaterial, in: Circle()).overlay(Circle().strokeBorder(SetupTheme.border))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Dev Lab").accessibilityIdentifier("dev.open")
                .padding(.leading, 6).padding(.bottom, 92)
            }
        }
        .sheet(isPresented: $showDevLab) { DevLabView() }
        #endif
        .overlay(alignment: .top) {
            if !store.newMedals.isEmpty {
                MedalCelebration(medals: store.newMedals)
                    .padding(.horizontal, 20).padding(.top, 8)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("journal.toast")
            } else if let toast = store.toast {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Daybook.sage)
                        .accessibilityHidden(true)
                    Text(toast)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Daybook.paper)
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(Daybook.ink, in: Capsule())
                .daybookLift()
                .padding(.horizontal, 20).padding(.top, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("journal.toast")
            }
        }.animation(reduceMotion ? .easeOut(duration: 0.2) : DaybookMotion.toast, value: store.toast)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : DaybookMotion.toast, value: store.newMedals)
            .alert("Something needs attention", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK") { store.error = nil }
                if !store.journal.hasOnboarded {
                    Button("Restart setup") { store.error = nil; store.resetOnboarding() }
                }
                Button("Close", role: .cancel) { store.error = nil }
            } message: { Text(store.error ?? "") }
    }

    private func startTutorialIfNeeded() {
        guard store.journal.hasOnboarded, store.journal.hasCompletedAppTutorial != true, tutorialStep == nil else { return }
        // Switch to the shelf tab before the overlay starts measuring that target.
        store.selectedTab = AppTutorialStep.shelf.tab
        store.tutorialSpots.removeAll()
        tutorialStep = .shelf
    }

    private func advanceTutorial() {
        guard let current = tutorialStep else { return }
        let all = AppTutorialStep.allCases
        guard let index = all.firstIndex(of: current), index + 1 < all.count else {
            finishTutorial()
            return
        }
        let next = all[index + 1]
        // Tab first so the next target can appear; hole stays nil until its frame resolves.
        store.selectedTab = next.tab
        if next == .week {
            store.progressSegmentRequest = "history"
        }
        store.tutorialSpots.removeValue(forKey: next.rawValue)
        tutorialStep = next
    }

    private func finishTutorial() {
        tutorialStep = nil
        store.tutorialSpots.removeAll()
        _ = store.completeAppTutorial()
    }

}

private struct PlusMirror: Equatable {
    var entitled: Bool
    var checked: Bool
    var store: ObjectIdentifier
}
