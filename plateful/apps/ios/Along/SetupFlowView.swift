import SwiftUI

struct SetupFlowView: View {
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(ReminderStore.self) private var reminders
    @Environment(AuthStore.self) private var auth
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var forward = true
    @State private var showBackup = false
    @State private var showLocalData = false
    @State private var showSignIn = false
    @State private var restoreAfterSignIn = false
    @State private var requestingReminders = false
    @State private var reminderError: String?
    @State private var completingPurchase = false
    @State private var previousPlan: SetupDraft?
    @State private var accountEmail = ""
    @State private var accountPassword = ""
    // Never write the picker value to the resumable setup draft.
    @State private var birthday: Date?
    @State private var ageToConfirm: Int?
    @FocusState private var fieldFocused: Bool

    private var draft: SetupDraft { store.setup }
    private var step: SetupStep { draft.step }

    var body: some View {
        VStack(spacing: 0) {
            // Above the page, whose fade would otherwise cut off the back button's shadow.
            header.zIndex(1)
            ZStack {
                screen(step)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("setup.screen.\(step.rawValue)")
                    .id(step)
                    .transition(reduceMotion
                        ? .opacity
                        : .asymmetric(insertion: .offset(x: forward ? 12 : -12, y: 8).combined(with: .opacity),
                                      removal: .offset(x: forward ? -8 : 8).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            // Scrolled content fades out under the header, as it does above the footer.
            .overlay(alignment: .top) {
                if step.showsBack {
                    LinearGradient(colors: [Daybook.paper, Daybook.paper.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14).allowsHitTesting(false)
                }
            }
        }
        .background(Daybook.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        // Keyboard must not resize the setup chrome — that layout thrash was crashing email fields.
        .ignoresSafeArea(.keyboard)
        .alongKeyboardDismiss([.compounds, .shelf, .plan, .account].contains(step))
        .tint(Daybook.cobalt)
        .sheet(isPresented: $showBackup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        .sheet(isPresented: $showLocalData) { LocalDataView() }
        .sheet(isPresented: Binding(get: { ageToConfirm != nil }, set: { if !$0 { ageToConfirm = nil } })) {
            if let years = ageToConfirm {
                SetupAgeConfirmation(years: years, cancel: { ageToConfirm = nil }) {
                    ageToConfirm = nil
                    guard step == .birthday, let birthday,
                          store.setup.confirmAge(years, birthday: birthday) else { return }
                    advance()
                }
            }
        }
        .sheet(isPresented: $showSignIn, onDismiss: {
            guard restoreAfterSignIn else { return }
            restoreAfterSignIn = false
            showBackup = true
        }) {
            let source = store
            let submitted = draft
            SetupSignInSheet(restoreBackup: {
                restoreAfterSignIn = true
                showSignIn = false
            }, onSignedIn: {
                guard submitted.step == .account, let id = auth.user?.id else { return }
                Task { await finishAccountSignIn(id: id, submitted: submitted, source: source) }
            })
        }
        .onChange(of: billing.isEntitled) { _, entitled in
            if entitled && step == .paywall {
                Task { await completePaidSetup() }
            }
        }
        .onChange(of: auth.user?.id) { _, id in
            if id != nil, step == .account, let email = auth.user?.email, !email.isEmpty {
                accountEmail = email
                store.setup.accountEmail = email
            }
        }
        .onChange(of: accountEmail) { _, value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if SetupDraft.validEmail(trimmed) {
                store.setup.accountEmail = trimmed
                if accountPassword.count >= 6 {
                    auth.stageOnboardingCredentials(email: trimmed, password: accountPassword)
                } else if !auth.emailDraft.isEmpty || auth.passwordDraft.count >= 6 {
                    auth.emailDraft = trimmed
                }
            }
        }
        .onChange(of: accountPassword) { _, value in
            let trimmed = accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            if SetupDraft.validEmail(trimmed), value.count >= 6 {
                auth.stageOnboardingCredentials(email: trimmed, password: value)
            }
        }
        .onAppear {
            if accountEmail.isEmpty { accountEmail = draft.accountEmail }
            if accountPassword.isEmpty, auth.passwordDraft.count >= 6 {
                accountPassword = auth.passwordDraft
            }
        }
    }

    // MARK: Chrome

    @ViewBuilder private var header: some View {
        if step.showsBack || step.showsProgress {
            HStack(spacing: 16) {
                if step.showsBack { SetupBackButton(action: back).disabled(requestingReminders) } else { Color.clear.frame(width: 44, height: 44) }
                if step.showsProgress { SetupProgressBar(progress: draft.progress) } else { Spacer() }
            }
            .padding(.horizontal, SetupSpacing.margin).padding(.top, 6).padding(.bottom, 4)
            .frame(maxWidth: SetupSpacing.maxWidth).frame(maxWidth: .infinity)
        }
    }

    private struct FooterAction {
        var title: String
        var symbol: String? = nil
        var enabled = true
        var action: () -> Void
    }

    @ViewBuilder private var footer: some View {
        if step != .building && step != .ready {
            let primary = primaryAction
            VStack(spacing: 8) {
                // The full terms on the page say this too, so the largest sizes keep the room.
                if step == .paywall && !billing.isEntitled && !typeSize.isAccessibilitySize {
                    MembershipChargeLine(plan: draft.plan)
                }
                if step == .doseTime && !draft.canContinue(at: .doseTime) {
                    Text(draft.frequency == .weekly ? "Choose 1 day for a weekly schedule" : "Choose at least 2 days")
                        .font(.caption)
                        .foregroundStyle(Daybook.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("setup.dose-time.hint")
                }
                if step != .welcome { footerAccessory }
                SetupPrimaryButton(title: primary.title, symbol: primary.symbol, enabled: primary.enabled,
                                   identifier: step == .paywall ? "setup.subscribe" : "setup.continue", action: primary.action)
                if step == .welcome && !typeSize.isAccessibilitySize { footerAccessory }
            }
            .padding(.horizontal, SetupSpacing.margin).padding(.top, 14).padding(.bottom, 8)
            .frame(maxWidth: SetupSpacing.maxWidth).frame(maxWidth: .infinity)
            .paperFooter()
        }
    }

    private var primaryAction: FooterAction {
        switch step {
        case .welcome:
            return FooterAction(title: "Build my tracking plan") { startSetup(quick: false) }
        case .birthday:
            let age = birthday.flatMap { SetupDraft.adultAge(for: $0) }
            return FooterAction(title: "Continue", enabled: age != nil) { ageToConfirm = age }
        case .source: return FooterAction(title: draft.heardFrom == nil ? "Skip" : "Continue", action: advance)
        case .obstacles: return FooterAction(title: draft.obstacles.isEmpty ? "Skip" : "Continue", action: advance)
        case .focus: return FooterAction(title: draft.focus == nil ? "Skip" : "Continue", action: advance)
        case .horizon: return FooterAction(title: draft.horizon == nil ? "Skip" : "Continue", action: advance)
        case .compounds: return FooterAction(title: draft.compounds.isEmpty ? "Add a peptide later" : "Continue", action: advance)
        case .shelf: return FooterAction(title: draft.setupVials.values.contains(where: \.hasLabel) ? "Continue" : "Skip for now",
                                         enabled: draft.canContinue(at: .shelf), action: advance)
        case .reminders: return FooterAction(title: requestingReminders ? "Please wait…" : "Turn on reminders", symbol: "bell.fill", enabled: !requestingReminders, action: { saveReminderChoice(enabled: true) })
        case .referral:
            return FooterAction(title: draft.referralCode.isEmpty ? "Skip" : "Continue", enabled: draft.canContinue(at: .referral), action: advance)
        case .ready: return FooterAction(title: "See my schedule", action: advance)
        case .plan:
            let nextIsAccount = draft.step(after: .plan) == .account && auth.isConfigured
            return FooterAction(title: nextIsAccount ? "Continue to account" : "Continue", enabled: draft.canContinue(at: .plan), action: advance)
        case .account: return accountAction
        case .paywall: return paywallAction
        default: return FooterAction(title: "Continue", enabled: draft.canContinue(at: step), action: advance)
        }
    }

    private var accountAction: FooterAction {
        if !auth.isConfigured { return FooterAction(title: "Continue on this iPhone", action: advance) }
        if auth.isSignedIn {
            return FooterAction(title: "Continue") {
                commitAccountEmail()
                advance()
            }
        }
        let emailOK = SetupDraft.validEmail(accountEmail)
        let passwordOK = accountPassword.count >= 6
        return FooterAction(title: "Continue", enabled: emailOK && passwordOK) {
            commitAccountEmail()
            auth.stageOnboardingCredentials(email: accountEmail, password: accountPassword)
            advance()
        }
    }

    private func commitAccountEmail() {
        let trimmed = accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        store.setup.accountEmail = trimmed
    }

    @ViewBuilder private var signInLink: some View {
        if auth.isConfigured {
            accountSignInButton
        } else {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 24))
            layout {
                Button("Sign in") {}
                    .disabled(true)
                    .foregroundStyle(Daybook.muted)
                    .accessibilityIdentifier("setup.sign-in")
                Button("Restore backup") { showBackup = true }
                    .fontWeight(.semibold)
                    .foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("setup.restore-backup")
            }
            .font(.subheadline)
        }
    }

    private var accountSignInButton: some View {
        Button { showSignIn = true } label: {
            Text("\(Text("Already have an account? ").foregroundStyle(Daybook.muted))\(Text("Sign in").fontWeight(.semibold).foregroundStyle(Daybook.cobalt))")
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("setup.sign-in")
        .disabled(auth.isBusy)
    }

    @ViewBuilder private var footerAccessory: some View {
        switch step {
        case .welcome:
            VStack(spacing: 0) {
                SetupTextButton(title: "Quick setup", identifier: "setup.quick") { startSetup(quick: true) }
                if auth.isSignedIn {
                    SignedInSetupActions()
                } else {
                    signInLink
                }
                if store.hasPersonalRecords {
                    SetupTextButton(title: "Your data & reminders", identifier: "setup.local-data") { showLocalData = true }
                }
                Text("Membership required. See the price before you pay.")
                    .font(.caption).foregroundStyle(Daybook.muted)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        case .account where !auth.isSignedIn:
            signInLink
        case .target:
            SetupTextButton(title: "Track without a target", identifier: "setup.target.skip") {
                goForward(keepTarget: false)
            }
        case .reminders:
            SetupTextButton(title: "Not now", identifier: "setup.reminders.skip") {
                saveReminderChoice(enabled: false)
            }.disabled(requestingReminders)
        default:
            EmptyView()
        }
    }

    // MARK: Navigation

    private func startSetup(quick: Bool) {
        if quick { store.setup.clearGuidedAnswers() }
        store.setup.quickSetup = quick
        advance()
    }

    private func advance() { goForward(keepTarget: true) }

    private func goForward(keepTarget: Bool) {
        guard draft.canContinue(at: step) || (step == .account && (!auth.isConfigured || auth.isSignedIn)) else { return }
        hideKeyboard()
        var next = store.setup
        if step == .weight { next.prepareTarget() }
        if step == .target {
            next.hasChosenTarget = keepTarget
            if !keepTarget { next.prepareTarget() }
        }
        guard let destination = next.step(after: step) else { return }
        let finishedEditing = previousPlan != nil && (step == .doseTime || (step == .frequency && (next.frequency == .later || !next.asksForSchedule)))
        next.step = finishedEditing ? .plan : destination
        if finishedEditing { previousPlan = nil }
        forward = true
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.24)) { store.setup = next }
        reminderError = nil
        _ = store.saveSetup()
    }

    private func back() {
        guard !requestingReminders else { return }
        hideKeyboard()
        guard let previous = draft.step(before: step) else { return }
        forward = false
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.24)) {
            if step == .frequency, let original = previousPlan {
                store.setup = original
                previousPlan = nil
            } else {
                store.setup.step = previous
            }
        }
    }

    private func saveReminderChoice(enabled: Bool) {
        guard !requestingReminders, step == .reminders else { return }
        if !enabled && draft.remindersRequested != true {
            store.setup.remindersRequested = false
            advance()
            return
        }
        reminderError = nil
        requestingReminders = true
        Task {
            var preferences = reminders.preferences
            preferences.enabled = enabled
            // Sources are empty until setup finishes; sync runs after the protocol is created.
            let saved = await reminders.save(preferences, sources: [])
            requestingReminders = false
            guard step == .reminders else { return }
            if saved {
                store.setup.remindersRequested = enabled
                advance()
            } else {
                reminderError = reminders.message ?? "Your reminder choice couldn’t be saved. Try again or continue without reminders."
            }
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func binding<Value>(_ path: WritableKeyPath<SetupDraft, Value>) -> Binding<Value> {
        Binding(get: { store.setup[keyPath: path] }, set: { store.setup[keyPath: path] = $0 })
    }

    // MARK: Screens

    @ViewBuilder private func screen(_ step: SetupStep) -> some View {
        switch step {
        case .welcome: SetupWelcomePage { footerAccessory }
        case .birthday: SetupBirthdayPage(birthday: $birthday)
        case .experience: SetupExperiencePage()
        case .goals: SetupGoalsPage()
        case .focus: SetupFocusPage()
        case .obstacles: SetupObstaclesPage()
        case .showcase: SetupShowcasePage()
        case .horizon: SetupHorizonPage()
        case .weight: SetupWeightPage()
        case .target: SetupTargetPage()
        case .commitment: goalScreen
        case .compounds: SetupCompoundsPage()
        case .shelf: SetupShelfPage()
        case .frequency: SetupFrequencyPage()
        case .doseTime: SetupDoseTimePage()
        case .trust: trustScreen
        case .reminders: SetupRemindersPage(error: reminderError)
        case .plan: planScreen
        case .account: accountScreen
        case .paywall: paywallScreen
        // Retired pages. A draft saved on one of them moves straight on.
        case .source, .motivation, .glpSurvey, .firstPage, .letter, .pinMap, .referral, .ready, .building:
            Color.clear.task { advance() }
        }
    }

    private var goalScreen: some View {
        SetupSummaryPage(
            symbol: "flag.fill", rim: "Your goal",
            title: Text("Your weight goal\n\(Text(draft.formattedWeight(draft.targetKg)).foregroundStyle(Daybook.cobalt))"),
            subtitle: "Track changes at your own pace.",
            identifier: "setup.goal-calendar"
        ) {
            SetupSummaryRow("scalemass.fill", "Your starting point",
                            "Your first entry in Progress will be \(draft.formattedWeight(draft.weightKg)).", first: true)
            if let focus = draft.focus {
                SetupSummaryRow(focus.symbol, "What matters to you", focus.title)
            } else {
                SetupSummaryRow("chart.xyaxis.line", "Your weight trend", "Add weigh-ins in Progress to see how it changes over time.")
            }
        }
    }

    private var trustScreen: some View {
        SetupSummaryPage(
            symbol: "lock.fill", rim: "Private by default",
            title: Text("Your record\nstays yours"),
            subtitle: "You choose what to record and share.",
            identifier: "setup.privacy",
            showsUsageChoice: true
        ) {
            SetupSummaryRow("iphone", "Saved on this iPhone", "Your journal stays here unless you choose to back it up or share it.", first: true)
            SetupSummaryRow("stethoscope", "Your care stays yours", "Along keeps a record. You and your clinician make the decisions.")
        }
    }

    private var planScreen: some View {
        SetupPlanView(draft: draft, includeReflection: binding(\.includeReflection), editSchedule: {
            previousPlan = draft
            forward = false
            store.setup.step = .frequency
        }) {
            if draft.quickSetup {
                VStack(alignment: .leading, spacing: 4) {
                    UsageAnalyticsToggle()
                    DisclosureGroup { referralField.padding(.bottom, 16) } label: {
                        Text("Have a referral code?").font(.body.weight(.medium)).frame(minHeight: 52)
                    }
                    .tint(Daybook.muted)
                }
                .foregroundStyle(Daybook.ink)
                .padding(.horizontal, 16).daybookCard().padding(.top, SetupSpacing.section)
            }
        }
        .keyboardRoom()
    }

    private var referralField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Referral code", text: Binding(get: { draft.referralCode }, set: { store.setup.referralCode = String($0.uppercased().prefix(SetupDraft.referralLimit)) }))
                .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($fieldFocused)
                .submitLabel(.done).onSubmit { fieldFocused = false }
                .padding(.horizontal, 16).frame(minHeight: 56)
                .background(Daybook.well, in: RoundedRectangle(cornerRadius: DaybookChrome.search, style: .continuous))
                .accessibilityIdentifier("setup.referral")
            if !draft.canContinue(at: .plan) {
                Text("Use letters, numbers, - or _ only.").font(.footnote).foregroundStyle(Daybook.caution).frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Account and membership

    @ViewBuilder private var accountScreen: some View {
        if auth.isConfigured {
            SetupAccountPage(email: $accountEmail, password: $accountPassword) {
                let action = accountAction
                if action.enabled { action.action() }
            } continueWithApple: {
                hideKeyboard()
                Task { await continueWithProvider(auth.signInWithApple) }
            } continueWithGoogle: {
                hideKeyboard()
                Task { await continueWithProvider(auth.signInWithGoogle) }
            }
        } else {
            SetupSummaryPage(
                symbol: "iphone", rim: "On this iPhone",
                title: Text("Keep your journal\non this iPhone"),
                subtitle: "This build saves your journal locally.",
                identifier: "setup.local-journal"
            ) {
                SetupSummaryRow("checkmark", "No account needed", "You can continue without creating one.", first: true)
                SetupSummaryRow("arrow.up.doc.fill", "Have a backup?", "Choose Restore backup to open your saved journal.")
            }
        }
    }

    private var paywallScreen: some View {
        SetupPaywallPage(notice: billingNotice) { paywallFinePrint }
            .task(id: step) {
                guard step == .paywall else { return }
                // Membership already confirmed: open Along without another tap.
                if billing.isEntitled {
                    await completePaidSetup()
                    return
                }
                analytics.track(.paywallViewed)
                guard billing.usesSuperwallDashboard else { return }
                _ = await billing.presentOnboardingPaywall()
                if billing.isEntitled { await completePaidSetup() }
            }
    }

    private var billingNotice: String? {
        if let notice = billing.notice { return notice }
        if case .failed = billing.catalogState { return "We couldn’t load App Store plans. Check your connection and try again." }
        #if DEBUG
        if billing.configuration.value?.superwallPublicKey == BillingConfiguration.localStoreKitKey {
            return "Local StoreKit prices. Simulator purchases unlock the app for this device only."
        }
        if !billing.isConfigured { return "Example prices for development. Purchases aren’t available in this build, so no payment will be taken." }
        #endif
        if !billing.isConfigured { return "Purchases aren’t available in this build. No payment will be taken." }
        if billing.catalogState == .loading { return "Loading App Store plans…" }
        return nil
    }

    private var paywallAction: FooterAction {
        if billing.isEntitled {
            return FooterAction(title: "Open Along") {
                Task { await completePaidSetup() }
            }
        }
        if billing.isBusy || auth.isBusy { return FooterAction(title: "Please wait…", enabled: false) {} }
        if case .failed = billing.catalogState {
            return FooterAction(title: "Reload plans", symbol: "arrow.clockwise") { Task { await billing.loadProducts() } }
        }
        if billing.catalogState == .loading { return FooterAction(title: "Loading plans…", enabled: false) {} }
        let title: String
        if let product = billing.product(for: draft.plan.billingPlan) {
            title = "Subscribe for \(product.priceWithPeriod)"
        } else if billing.isConfigured {
            title = "Subscribe to Along"
        } else {
            title = "Purchases unavailable"
        }
        return FooterAction(title: title, symbol: "lock.open", enabled: billing.canPurchase) {
            Task {
                _ = await billing.purchase(plan: draft.plan.billingPlan)
                if billing.isEntitled { await completePaidSetup() }
            }
        }
    }

    private func continueWithProvider(_ signIn: () async -> String?) async {
        let source = store
        let submitted = source.setup
        guard let id = await signIn() else { return }
        await finishAccountSignIn(id: id, submitted: submitted, source: source)
    }

    private func finishAccountSignIn(id: String, submitted: SetupDraft, source: JournalStore) async {
        guard let user = auth.user, user.id == id else { return }
        let destination: JournalStore
        if let profiles = auth.journals {
            guard let selected = await profiles.continueSetup(submitted, from: source, userID: user.id) else { return }
            destination = selected
        } else { destination = source }
        guard !destination.journal.hasOnboarded, destination.setup.step == .account else { return }
        if let email = user.email { destination.setup.accountEmail = email }
        destination.setup.step = .paywall
    }

    private func completePaidSetup() async {
        guard !completingPurchase else { return }
        completingPurchase = true
        defer { completingPurchase = false }
        persistAccountCredentials()
        let source = store
        let submitted = source.setup
        var destination = source

        // Best-effort account link after purchase — never bounce back to Account
        // or strand someone on the paywall once membership is confirmed.
        if auth.user?.id == nil && auth.isConfigured {
            _ = await auth.ensureSignedInAfterPurchase(email: submitted.accountEmail)
        }
        if let profiles = auth.journals, let userID = auth.user?.id,
           let selected = await profiles.continueSetup(submitted, from: source, userID: userID) {
            destination = selected
        }

        guard !destination.journal.hasOnboarded else { return }
        destination.setup.step = .paywall
        if destination.finishSetup() {
            if destination.journal.isDesignPreview != true, !destination.journal.hasSampleData {
                analytics.track(.setupCompleted)
            }
        }
    }

    #if DEBUG
    private func completeSkippedPaywall() async {
        // Development records always stay local.
        _ = store.finishSetupPreview()
    }
    #endif

    /// Keep AuthStore as the source of truth so a view rebuild can’t lose the password.
    private func persistAccountCredentials() {
        commitAccountEmail()
        let email = store.setup.accountEmail
        let password = accountPassword.count >= 6 ? accountPassword : auth.passwordDraft
        if SetupDraft.validEmail(email), password.count >= 6 {
            auth.stageOnboardingCredentials(email: email, password: password)
        }
        _ = store.saveSetup()
    }

    private var paywallFinePrint: some View {
        VStack(spacing: 6) {
            MembershipDisclosure(plan: draft.plan)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { paywallLinks }
                VStack(spacing: 0) { paywallLinks }
            }
            .font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted).tint(Daybook.muted).frame(minHeight: 44)
            #if DEBUG
            Button("Open design preview") { Task { await completeSkippedPaywall() } }
                .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                .frame(minHeight: 44)
                .disabled(auth.isBusy)
                .accessibilityIdentifier("setup.skip-paywall")
            #endif
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var paywallLinks: some View {
        MembershipLegalLinks(compact: true)
        Button("Restore") {
            Task {
                await billing.restore()
                if billing.isEntitled { await completePaidSetup() }
            }
        }
            .disabled(billing.isBusy || auth.isBusy).frame(minHeight: 44).accessibilityIdentifier("setup.restore")
        Button("Your data") { showLocalData = true }.frame(minHeight: 44).accessibilityIdentifier("setup.local-data")
    }
}

// MARK: - Page layouts

/// Title at the top, answers centred in the remaining space. Scrolls only when
/// the content is taller than the screen, e.g. at the largest text sizes.
struct SetupQuestionPage<Content: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        SetupScrollPage {
            SetupHeading(title: title, subtitle: subtitle)
            VStack(spacing: SetupSpacing.row) { content }
                .padding(.top, SetupSpacing.section)
        }
    }
}

/// Forms and illustrated pages share the same content column as the header and footer.
struct SetupScrollPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, SetupSpacing.margin)
                .padding(.top, SetupSpacing.top)
                .padding(.bottom, 32)
                .frame(maxWidth: SetupSpacing.maxWidth).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct SignedInSetupActions: View {
    @Environment(AuthStore.self) private var auth
    @Environment(CloudSync.self) private var sync

    var body: some View {
        if let message = sync.message {
            Text(message).font(.footnote).foregroundStyle(Daybook.muted)
            if sync.conflict == nil {
                Button("Retry account backup") { Task { await sync.prepare() } }
            }
        }
        Button("Sign out") { auth.signOut() }
            .frame(minHeight: 44)
    }
}
