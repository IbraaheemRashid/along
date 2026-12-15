import AuthenticationServices
import SwiftUI

struct SetupFlowView: View {
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(ReminderStore.self) private var reminders
    @Environment(AuthStore.self) private var auth
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var forward = true
    @State private var editingLetter = false
    @State private var showBackup = false
    @State private var showLocalData = false
    @State private var showSignIn = false
    @State private var restoreAfterSignIn = false
    @State private var requestingReminders = false
    @State private var reminderError: String?
    @State private var completingPurchase = false
    @State private var previousPlan: SetupDraft?
    @State private var search = ""
    @State private var accountEmail = ""
    @State private var accountPassword = ""
    @State private var showPassword = false
    // Never write the picker value to the resumable setup draft.
    @State private var birthday: Date?
    @State private var ageToConfirm: Int?
    @State private var typingWeight: WeightTarget?
    /// Rebuilds the ruler after a stepper or typed change so it shows the new value.
    @State private var rulerRevision = 0
    @State private var shelfAmountText: [String: String] = [:]
    @FocusState private var fieldFocused: Bool

    private var draft: SetupDraft { store.setup }
    private var step: SetupStep { draft.step }

    var body: some View {
        VStack(spacing: 0) {
            header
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
        }
        .background(Daybook.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        // Keyboard must not resize the setup chrome — that layout thrash was crashing email fields.
        .ignoresSafeArea(.keyboard)
        .alongKeyboardDismiss()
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
        .sheet(item: $typingWeight) { target in
            SetupWeightEntrySheet(title: target.title, unit: draft.weightUnit,
                                  current: draft.weightUnit.display(draft[keyPath: target.path])) { value in
                setWeight(value, at: target.path)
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
                if step == .paywall && !billing.isEntitled {
                    Text("No free trial · Cancel anytime in App Store settings")
                        .font(.caption)
                        .foregroundStyle(Daybook.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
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
            .background(alignment: .top) {
                Daybook.paper.ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [Daybook.paper.opacity(0), Daybook.paper], startPoint: .top, endPoint: .bottom)
                            .frame(height: 24).offset(y: -24).allowsHitTesting(false)
                    }
            }
        }
    }

    private var primaryAction: FooterAction {
        switch step {
        case .welcome:
            return FooterAction(title: "Build my Daybook") { startSetup(quick: false) }
        case .birthday:
            let age = birthday.flatMap { SetupDraft.adultAge(for: $0) }
            return FooterAction(title: "Continue", enabled: age != nil) { ageToConfirm = age }
        case .source: return FooterAction(title: draft.heardFrom == nil ? "Skip" : "Continue", action: advance)
        case .obstacles: return FooterAction(title: draft.obstacles.isEmpty ? "Skip" : "Continue", action: advance)
        case .motivation: return FooterAction(title: draft.motivation == nil ? "Skip" : "Continue", action: advance)
        case .focus: return FooterAction(title: draft.focus == nil ? "Skip" : "Continue", action: advance)
        case .horizon: return FooterAction(title: draft.horizon == nil ? "Skip" : "Continue", action: advance)
        case .commitment where !draft.showsGoalCalendar: return FooterAction(title: "Add to my week") { store.setup.includeReflection = true; advance() }
        case .firstPage: return FooterAction(title: draft.firstPage == nil ? "Skip" : "Keep this entry", action: advance)
        case .letter: return FooterAction(title: draft.letter.isEmpty ? "Skip for now" : "Keep my note", action: advance)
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
                    .foregroundStyle(SetupTheme.muted)
                    .accessibilityIdentifier("setup.sign-in")
                Button("Restore backup") { showBackup = true }
                    .fontWeight(.semibold)
                    .foregroundStyle(SetupTheme.ink)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("setup.restore-backup")
            }
            .font(.subheadline)
        }
    }

    private var accountSignInButton: some View {
        Button { showSignIn = true } label: {
            Text("\(Text("Already have an account? ").foregroundStyle(SetupTheme.muted))\(Text("Sign in").fontWeight(.semibold).foregroundStyle(SetupTheme.ink))")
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
            Text("Shelf, schedule and history — membership required to continue.")
                .font(.caption)
                .foregroundStyle(SetupTheme.muted)
            SetupTextButton(title: "Quick setup", identifier: "setup.quick") { startSetup(quick: true) }
            if auth.isSignedIn {
                SignedInSetupActions()
            } else {
                signInLink
            }
            if store.hasPersonalRecords {
                SetupTextButton(title: "Your data & reminders", identifier: "setup.local-data") { showLocalData = true }
            }
        case .account where !auth.isSignedIn:
            signInLink
        case .target:
            SetupTextButton(title: "Track without a target", identifier: "setup.target.skip") {
                goForward(keepTarget: false)
            }
        case .commitment where !draft.showsGoalCalendar:
            SetupTextButton(title: "Not now", identifier: "setup.question.skip") {
                store.setup.includeReflection = false
                advance()
            }
        case .letter where !draft.letter.isEmpty:
            SetupTextButton(title: "Skip and discard", identifier: "setup.letter.skip") {
                store.setup.setLetter("")
                advance()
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
        fieldFocused = false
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
        fieldFocused = false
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

    private func binding<Value>(_ path: WritableKeyPath<SetupDraft, Value>) -> Binding<Value> {
        Binding(get: { store.setup[keyPath: path] }, set: { store.setup[keyPath: path] = $0 })
    }

    // MARK: Screens

    @ViewBuilder private func screen(_ step: SetupStep) -> some View {
        switch step {
        case .welcome: welcome
        case .experience: experienceScreen
        case .goals: goalsScreen
        case .source, .glpSurvey: Color.clear.task { advance() }
        case .motivation: motivationScreen
        case .focus: focusScreen
        case .horizon: horizonScreen
        case .firstPage: firstPageScreen
        case .letter: letterScreen
        case .showcase:
            SetupQuestionPage(title: "Know exactly what you took, and when",
                              subtitle: "Log a dose in one tap. See the time and amount in your weekly history.") {
                SetupWeekCard()
            }
        case .pinMap: Color.clear.task { advance() }
        case .birthday: birthdayScreen
        case .weight: weightScreen
        case .target: targetScreen
        case .commitment:
            if draft.showsGoalCalendar { goalCalendar }
            else if let focus = draft.focus { SetupMomentView(focus: focus, weight: draft.tracksWeightGoal) }
        case .compounds: compoundsScreen
        case .shelf: shelfScreen
        case .frequency: frequencyScreen
        case .doseTime: doseTimeScreen
        case .obstacles: obstaclesScreen
        case .trust: trustScreen
        case .reminders: remindersScreen
        case .referral: Color.clear.task { advance() }
        case .ready: Color.clear.task { advance() }
        case .building: Color.clear.task { advance() }
        case .plan: planScreen
        case .account:
            if auth.isConfigured { accountScreen }
            else {
                SetupSummaryPage(
                    symbol: "book.closed",
                    title: Text("Keep your journal\non this iPhone"),
                    subtitle: "This build saves your journal locally.",
                    identifier: "setup.local-journal"
                ) {
                    SetupSummaryRow("iphone", "On this iPhone", "You can continue without creating an account.")
                    Divider()
                    SetupSummaryRow("arrow.up.doc", "Have a backup?",
                                    "Choose Restore backup to open your saved journal.")
                }
            }
        case .paywall: paywallScreen
        }
    }

    private var accountScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: auth.isSignedIn ? "Your account" : billing.isEntitled ? "Connect your journal" : "Create your account",
                subtitle: auth.isSignedIn ? "Your journal is linked to this account." : billing.isEntitled ? "Your membership is active. Confirm your account to open your journal." : "Use your account to back up your journal and open it on another device."
            )
            VStack(spacing: 12) {
                if !auth.isSignedIn {
                    AlongFormField(text: $accountEmail, kind: .email, placeholder: "Email", identifier: "setup.account.email") {
                        fieldFocused = false
                    }
                    HStack(spacing: 4) {
                        SetupPasswordField(text: $accountPassword, revealed: showPassword, placeholder: "Password") {
                            let action = accountAction
                            if action.enabled { action.action() }
                        }
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .accessibilityIdentifier("setup.account.password")
                        Button { showPassword.toggle() } label: {
                            Label(showPassword ? "Hide password" : "Show password", systemImage: showPassword ? "eye.slash" : "eye")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(SetupTheme.muted)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("setup.account.password.reveal")
                    }
                    .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 4)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Text("At least 6 characters")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                if auth.isSignedIn {
                    Label(auth.user?.email ?? "Signed in", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(SetupTheme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                        .accessibilityIdentifier("setup.account.signed-in")
                }
            }
            .padding(.top, SetupSpacing.section)

            if !auth.isSignedIn {
                HStack(spacing: 12) {
                    Rectangle().fill(SetupTheme.border).frame(height: 1)
                    Text("or").font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted)
                    Rectangle().fill(SetupTheme.border).frame(height: 1)
                }
                .padding(.vertical, 8)

                AppleContinueButton(
                    style: colorScheme == .dark ? .white : .black,
                    isEnabled: !auth.isBusy,
                    identifier: "setup.account.apple"
                ) {
                    fieldFocused = false
                    Task { await continueWithProvider(auth.signInWithApple) }
                }
                .id(colorScheme)
                .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                .accessibilityIdentifier("setup.account.apple")
                accountProvider("Continue with Google", identifier: "google", filled: false) {
                    Text("G").font(.system(size: 19, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.92, green: 0.26, blue: 0.21), Color(red: 0.98, green: 0.74, blue: 0.02), Color(red: 0.2, green: 0.66, blue: 0.33)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } action: {
                    fieldFocused = false
                    Task { await continueWithProvider(auth.signInWithGoogle) }
                }

                if let notice = auth.message {
                    Text(notice).font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity).padding(.top, 4)
                        .accessibilityIdentifier("setup.account.notice")
                }
            }
        }
        .disabled(auth.isBusy)
        .onAppear {
            if accountEmail.isEmpty { accountEmail = draft.accountEmail }
        }
    }

    private func accountProvider<Icon: View>(_ title: String, identifier: String, filled: Bool, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon().frame(width: 22)
                Text(title).font(.system(.body, weight: .semibold))
            }
            .foregroundStyle(filled ? Daybook.onCobalt : SetupTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(filled ? Daybook.cobalt : SetupTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(filled ? Color.clear : SetupTheme.border, lineWidth: 1.5))
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("setup.account.\(identifier)")
    }

    @ViewBuilder private var welcome: some View {
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(spacing: 16) {
                    welcomeContent
                    footerAccessory
                }
                .padding(.bottom, 12)
            }
        } else {
            welcomeContent
        }
    }

    private var welcomeContent: some View {
        VStack(spacing: 22) {
            SetupPhoneDemo(reduceMotion: reduceMotion)
                .frame(height: typeSize.isAccessibilitySize ? 180 : nil)
                .frame(maxHeight: .infinity)
                .padding(.top, 12)
            Text("Which vial\ndid you use?")
                .setupTitleFont()
                .multilineTextAlignment(.center)
                .foregroundStyle(SetupTheme.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, SetupSpacing.margin).padding(.bottom, SetupSpacing.section)
        .frame(maxWidth: SetupSpacing.maxWidth)
    }

    private var experienceScreen: some View {
        SetupQuestionPage(title: "Where are you with peptides?", subtitle: "Choose the stage that fits you best.") {
            ForEach(PeptideExperience.allCases) { option in
                SetupOptionRow(title: option.title, detail: option.detail, icon: .symbol(option.symbol), selected: draft.experience == option,
                               identifier: "setup.experience.\(option.rawValue)") { store.setup.experience = option }
            }
        }
    }

    private var goalsScreen: some View {
        SetupQuestionPage(title: "What are your peptides for?", subtitle: "Choose all that apply.") {
            ForEach(SetupGoal.allCases) { goal in
                SetupOptionRow(title: goal.title, icon: .symbol(goal.symbol), selected: draft.goals.contains(goal), multiple: true,
                               identifier: "setup.goal.\(goal.rawValue)") {
                    if draft.goals.contains(goal) { store.setup.goals.remove(goal) } else { store.setup.goals.insert(goal) }
                }
            }
        }
    }

    private var motivationScreen: some View {
        SetupQuestionPage(title: "What brought you here today?", subtitle: "Choose one reason or skip this step.") {
            ForEach(SetupMotivation.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.title, icon: .symbol(option.symbol), selected: draft.motivation == option,
                               identifier: "setup.motivation.\(option.rawValue)") {
                    store.setup.motivation = draft.motivation == option ? nil : option
                }
            }
        }
    }

    private var focusScreen: some View {
        SetupQuestionPage(title: "What would progress feel like on an ordinary day?",
                          subtitle: draft.tracksWeightGoal ? "Pick one thing you’d like to notice beyond the scale." : "Pick a moment you’d like to make room for.") {
            ForEach(SetupFocus.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.title, icon: .symbol(option.symbol), selected: draft.focus == option,
                               identifier: "setup.focus.\(option.rawValue)") {
                    store.setup.focus = draft.focus == option ? nil : option
                    store.setup.includeReflection = false
                }
            }
        }
    }

    private var horizonScreen: some View {
        SetupQuestionPage(title: "Six months from now, what would you like to look back on?",
                          subtitle: "Pick what you’d most like your journal to capture.") {
            ForEach(SetupHorizon.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.title, icon: .symbol(option.symbol), selected: draft.horizon == option,
                               identifier: "setup.horizon.\(option.rawValue)") {
                    store.setup.horizon = draft.horizon == option ? nil : option
                }
            }
        }
    }

    private var firstPageScreen: some View {
        SetupQuestionPage(title: "How do you feel about starting?", subtitle: (draft.motivation?.introduction ?? "Choose a line for your first page.") + " Your entry will go into Progress → Notes.") {
            ForEach(FirstPage.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.text, icon: .symbol(option.symbol), selected: draft.firstPage == option,
                               identifier: "setup.firstPage.\(option.rawValue)") {
                    store.setup.firstPage = draft.firstPage == option ? nil : option
                }
            }
        }
    }

    private var letterScreen: some View {
        SetupScrollPage {
            SetupHeading(title: "A note to your future self", subtitle: "What would you want to hear on a hard day? Pick a line, write your own or skip.")
            VStack(spacing: SetupSpacing.row) {
                ForEach(Array(draft.letterIdeas.enumerated()), id: \.offset) { index, idea in
                    SetupOptionRow(title: idea, selected: draft.letter == idea,
                                   identifier: "setup.letter.\(index)") {
                        store.setup.setLetter(draft.letter == idea ? "" : idea)
                    }
                }
                if !draft.letter.isEmpty && !draft.letterIdeas.contains(draft.letter) {
                    SetupOptionRow(title: draft.letter, selected: true, identifier: "setup.letter.custom") { editingLetter = true }
                }
                Button { editingLetter = true } label: {
                    Label(draft.letter.isEmpty ? "Write my own" : "Edit my note", systemImage: "square.and.pencil")
                        .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("setup.letter.write")
                if !draft.letter.isEmpty {
                    Toggle("Show a link on medals I earn", isOn: binding(\.remindAtMilestones))
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        .accessibilityIdentifier("setup.letter.remind")
                        .transition(.opacity)
                }
                Text("Open it in Progress. Full backups include it. Shared reports don’t.")
                    .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Daybook.ink).padding(.top, SetupSpacing.section)
            .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: draft.letter.isEmpty)
        }
        .sheet(isPresented: $editingLetter) {
            FutureLetterEditor(text: draft.letter, remind: draft.remindAtMilestones, save: { text, remind in
                store.setup.setLetter(text)
                store.setup.remindAtMilestones = remind
                return store.saveSetup()
            })
        }
    }

    private var birthdayScreen: some View {
        SetupScrollPage {
            SetupHeading(title: "When’s your birthday?", subtitle: "Along is for adults 18 and older. We use your birthday to check your age, then discard it.")
            Text("Birthday").font(.subheadline).foregroundStyle(SetupTheme.muted)
                .padding(.top, SetupSpacing.section).padding(.bottom, 8)
            Text(birthday?.formatted(date: .long, time: .omitted) ?? "")
                .font(.body).foregroundStyle(SetupTheme.ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(SetupTheme.border))
                .accessibilityIdentifier("setup.birthday.value")
            let range = Self.birthRange
            DatePicker("Birthday", selection: Binding(get: { birthday ?? range.upperBound }, set: { birthday = $0 }),
                       in: range, displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                .accessibilityIdentifier("setup.birthday")
            if let birthday, SetupDraft.adultAge(for: birthday) == nil {
                Text("You need to be 18 or older to use Along.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(SetupTheme.ink)
                    .accessibilityIdentifier("setup.birthday.ineligible")
            }
        }
        .onAppear { if birthday == nil { birthday = draft.birthDate } }
        .onDisappear { birthday = nil }
    }

    private static var birthRange: ClosedRange<Date> {
        let calendar = Calendar.current
        let earliest = calendar.date(byAdding: .year, value: -110, to: .now) ?? .distantPast
        return earliest...Date.now
    }

    private var weightScreen: some View {
        SetupQuestionPage(title: "What’s your current weight?", subtitle: "We’ll save this as your first weigh-in.") {
            SetupUnitToggle(
                left: "kg",
                right: "lb",
                isRight: Binding(
                    get: { !store.setup.usesMetric },
                    set: { store.setup.usesMetric = !$0 }
                )
            )
            .frame(maxWidth: 240)
            .frame(maxWidth: .infinity)
            weightReadout(label: "Current weight", path: \.weightKg, title: "Current weight")
            weightRuler(\.weightKg, anchor: nil, label: "Current weight")
        }
    }

    private var targetScreen: some View {
        SetupQuestionPage(title: "What’s your goal weight?", subtitle: "You can change this at any time.") {
            weightReadout(label: draft.targetDirection, path: \.targetKg, title: "Goal weight")
            weightRuler(\.targetKg, anchor: draft.weightKg, label: "Goal weight")
        }
    }

    /// The number with half-unit steppers either side; tapping the number types it.
    private func weightReadout(label: String, path: WritableKeyPath<SetupDraft, Double>, title: String) -> some View {
        let shown = draft.weightUnit.display(draft[keyPath: path])
        let unit = draft.weightUnit.rawValue
        return HStack(spacing: 8) {
            weightStepper("Decrease by 0.5 \(unit)", symbol: "minus", identifier: "setup.weight.minus") {
                setWeight(shown - 0.5, at: path)
            }
            Button { typingWeight = WeightTarget(path: path, title: title) } label: {
                VStack(spacing: 4) {
                    Text(label).font(.subheadline).foregroundStyle(SetupTheme.muted)
                    Text(draft.formattedWeight(draft[keyPath: path])).font(.system(size: 44, weight: .bold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(SetupTheme.ink).contentTransition(.numericText())
                    Label("Tap to type", systemImage: "keyboard").font(.caption).foregroundStyle(Daybook.cobalt)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("setup.weight.type")
            weightStepper("Increase by 0.5 \(unit)", symbol: "plus", identifier: "setup.weight.plus") {
                setWeight(shown + 0.5, at: path)
            }
        }
        .padding(.top, 18)
    }

    private func weightStepper(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SetupTheme.ink)
                .frame(width: 44, height: 44)
                .background(SetupTheme.tile, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }

    /// `value` is in the person's display unit.
    private func setWeight(_ value: Double, at path: WritableKeyPath<SetupDraft, Double>) {
        let shown = (value * 10).rounded() / 10
        let kilograms = min(SetupDraft.weightRange.upperBound, max(SetupDraft.weightRange.lowerBound, draft.weightUnit.kilograms(shown)))
        store.setup[keyPath: path] = (kilograms * 100).rounded() / 100
        rulerRevision += 1
    }

    private func weightRuler(_ path: WritableKeyPath<SetupDraft, Double>, anchor: Double?, label: String) -> some View {
        let unit = draft.weightUnit
        let range = unit == .kg ? SetupDraft.weightRange : 66.0...550.0
        return SetupRuler(value: Binding(get: { unit.display(store.setup[keyPath: path]) }, set: { value in
            let kilograms = min(SetupDraft.weightRange.upperBound, max(SetupDraft.weightRange.lowerBound, unit.kilograms(value)))
            store.setup[keyPath: path] = (kilograms * 100).rounded() / 100
        }), range: range, step: unit == .kg ? 0.1 : 0.5, anchor: anchor.map(unit.display), accessibilityLabel: label, unit: unit.rawValue)
        .id("\(unit.rawValue).\(rulerRevision)")
        .padding(.horizontal, -SetupSpacing.margin)
        .accessibilityIdentifier("setup.ruler")
    }

    private var goalCalendar: some View {
        let target = Text(draft.formattedWeight(draft.targetKg)).foregroundStyle(SetupTheme.highlight)
        return SetupSummaryPage(
            symbol: "calendar.badge.checkmark",
            title: Text("Your weight goal\n\(target)"),
            subtitle: "Track changes at your own pace.",
            identifier: "setup.goal-calendar"
        ) {
            SetupSummaryRow("scalemass", "Your starting point",
                            "Your first entry in Progress will be \(draft.formattedWeight(draft.weightKg)).")
            Divider()
            if let focus = draft.focus {
                SetupSummaryRow(focus.symbol, "What matters to you", focus.title)
            } else {
                SetupSummaryRow("chart.xyaxis.line", "Your weight trend",
                                "Add weigh-ins in Progress to see how your weight changes over time.")
            }
        }
    }

    private var compoundsScreen: some View {
        SetupScrollPage {
            SetupHeading(title: "Which peptides do you want to track?", subtitle: "Choose from the list or search by name.")
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(SetupTheme.muted)
                TextField("Search peptides", text: $search).focused($fieldFocused)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                    .onSubmit { fieldFocused = false }
                    .accessibilityIdentifier("setup.compounds.search")
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Label("Clear search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(SetupTheme.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 50)
            .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, SetupSpacing.section)

            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let limitHint = draft.compounds.count >= SetupDraft.compoundLimit ? "\(SetupDraft.compoundLimit) maximum selected" : nil
            if query.isEmpty {
                chipSection("Commonly tracked", hint: limitHint) {
                    ForEach(Peptide.popular) { peptide in compoundChip(peptide.name) }
                }
                let custom = draft.compounds.filter { name in !Peptide.popular.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame } }
                if !custom.isEmpty {
                    chipSection("Also added") { ForEach(custom, id: \.self) { compoundChip($0) } }
                }
                Text("Search the full catalogue for anything else.")
                    .font(.caption).foregroundStyle(SetupTheme.muted).padding(.top, 12)
            } else {
                let matches = Peptide.matches(query)
                if matches.isEmpty {
                    if let limitHint { limitHintText(limitHint).padding(.top, 16) }
                    MissingPeptideActions(query: query, customIdentifier: "setup.compounds.add", addCustom: addSearchedCompound)
                } else {
                    chipSection("Results", hint: limitHint) {
                        ForEach(matches) { compoundChip($0.name, clearingSearch: true, matching: Peptide.matchedAlias(for: $0.name, query: query)) }
                        if !matches.contains(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) && SetupDraft.validCompound(query) {
                            SetupChip(title: "Add “\(query)” as custom", selected: false, identifier: "setup.compounds.add") { addSearchedCompound() }
                        }
                    }
                }
            }
            if !draft.compounds.isEmpty && limitHint == nil {
                Text("\(draft.compounds.count) selected").font(.footnote.weight(.medium)).foregroundStyle(SetupTheme.muted).padding(.top, 16)
            }
        }
    }

    private func compoundChip(_ name: String, clearingSearch: Bool = false, matching alias: String? = nil) -> some View {
        SetupChip(title: name, detail: alias.map { "Matches \($0)" }, selected: draft.contains(name), identifier: "setup.compound.\(name)") {
            let before = draft.compounds
            store.setup.toggleCompound(name)
            // At the limit nothing changes, so keep the search and its hint on screen.
            if clearingSearch && draft.compounds != before { search = ""; fieldFocused = false }
        }
    }

    private func addSearchedCompound() {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SetupDraft.validCompound(query) else { return }
        let canonical = Peptide.library.first { $0.name.caseInsensitiveCompare(query) == .orderedSame }?.name ?? query
        if !draft.contains(canonical) { store.setup.toggleCompound(canonical) }
        fieldFocused = false
        if draft.contains(canonical) { search = "" }
    }

    private func limitHintText(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.highlight)
            .accessibilityIdentifier("setup.compounds.limit")
    }

    private func chipSection<Content: View>(_ title: String, hint: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title.uppercased()).font(.caption.weight(.semibold)).tracking(0.8).foregroundStyle(SetupTheme.muted)
                Spacer(minLength: 0)
                if let hint { limitHintText(hint) }
            }
            SetupFlowLayout(spacing: 8) { content() }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22)
    }

    private var shelfScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: "What’s on the shelf?",
                subtitle: "Record the printed label and lot so two vials of the same peptide stay distinct. Skip any you haven’t received yet."
            )
            ForEach(draft.compounds, id: \.self) { name in
                shelfCard(name)
            }
            Text("Along never works out a dose from the label. Linking a dose later only records which vial it came from.")
                .font(.caption).foregroundStyle(SetupTheme.muted)
                .padding(.top, 8)
        }
    }

    private func shelfCard(_ name: String) -> some View {
        let vial = draft.setupVials[name] ?? SetupVial()
        return SetupCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(name).font(.headline)
                HStack(spacing: 10) {
                    TextField("Label amount", text: shelfAmountBinding(for: name))
                        .keyboardType(.decimalPad)
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("setup.shelf.amount.\(name)")
                    Menu {
                        ForEach(DoseUnit.allCases) { unit in
                            Button(unit.title) { updateSetupVial(name) { $0.labelUnit = unit } }
                        }
                    } label: {
                        Text(vial.labelUnit.title)
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("setup.shelf.unit.\(name)")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Lot or batch").font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                    TextField("Printed on the vial", text: Binding(
                        get: { draft.setupVials[name]?.lot ?? "" },
                        set: { value in updateSetupVial(name) { $0.lot = value } }
                    ))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityIdentifier("setup.shelf.lot.\(name)")
                }
                if vial.hasLabel {
                    Text(vial.lot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? "Saved as sealed stock. Add a lot so two vials of \(name) stay distinct."
                         : "Lot \(vial.lot.trimmingCharacters(in: .whitespacesAndNewlines)) · sealed until you mix it in Vault.")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                }
            }
        }
        .padding(.top, SetupSpacing.section)
        .accessibilityIdentifier("setup.shelf.card.\(name)")
    }

    private func shelfAmountBinding(for name: String) -> Binding<String> {
        Binding(
            get: {
                if let typed = shelfAmountText[name] { return typed }
                return draft.setupVials[name]?.labelAmount.map {
                    $0.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
                } ?? ""
            },
            set: { raw in
                shelfAmountText[name] = raw
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    updateSetupVial(name) { $0.labelAmount = nil }
                } else if let value = Vault.parse(trimmed) {
                    updateSetupVial(name) { $0.labelAmount = value }
                }
            }
        )
    }

    private func updateSetupVial(_ name: String, _ mutate: (inout SetupVial) -> Void) {
        var vial = store.setup.setupVials[name] ?? SetupVial()
        mutate(&vial)
        if vial == SetupVial() {
            store.setup.setupVials.removeValue(forKey: name)
        } else {
            store.setup.setupVials[name] = vial
        }
    }

    private var frequencyScreen: some View {
        SetupQuestionPage(
            title: draft.quickSetup
                ? "What’s your schedule?"
                : (draft.experience == .planning ? "How often will you dose?" : "How often do you dose?"),
            subtitle: draft.quickSetup
                ? draft.compounds.joined(separator: " · ")
                : "Choose the frequency in your own protocol, or set it later."
        ) {
            ForEach(DoseFrequency.allCases) { option in
                SetupOptionRow(title: option.title, detail: option.detail, icon: .symbol(option.symbol), selected: draft.frequency == option,
                               identifier: "setup.frequency.\(option.rawValue)") {
                    if draft.frequency != option { store.setup.sharedWeekdays = [] }
                    store.setup.frequency = option
                }
            }
        }
    }

    @ViewBuilder private var doseTimeScreen: some View {
        if draft.compounds.isEmpty {
            SetupQuestionPage(title: "Set your schedule later", subtitle: "When you add your first peptide in the Protocol tab, you can choose its days and times.") {
                Image(systemName: "calendar").font(.largeTitle).foregroundStyle(SetupTheme.muted)
                    .accessibilityHidden(true)
            }
        } else if draft.frequency == .varies {
            SetupQuestionPage(title: "When is each peptide scheduled?", subtitle: "Choose days and times for each peptide. Leave days blank to set them later in Protocol.") {
                ForEach(draft.compounds, id: \.self) { name in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(name).font(.headline)
                        WeekdayPicker(selection: weekdays(for: name), identifier: "setup.weekday.\(name)")
                        if let schedule = draft.peptideSchedules[name], let time = schedule.times.first {
                            DatePicker("Dose time", selection: Binding(get: { time.date(on: store.todayKey) ?? .now }, set: { date in
                                store.setup.peptideSchedules[name]?.times = [doseTime(from: date)]
                            }), displayedComponents: .hourAndMinute)
                                .accessibilityIdentifier("setup.dose-time.\(name)")
                        } else {
                            Text("Schedule not set").font(.caption).foregroundStyle(SetupTheme.muted)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        } else {
            SetupQuestionPage(title: "When are your doses scheduled?", subtitle: draft.compounds.joined(separator: " · ")) {
                if draft.frequency == .weekly || draft.frequency == .fewPerWeek {
                    Text(draft.frequency == .weekly ? "Dose day" : "Dose days")
                        .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    WeekdayPicker(selection: binding(\.sharedWeekdays), single: draft.frequency == .weekly, identifier: "setup.weekday")
                }
                DatePicker("Dose time", selection: Binding(get: { draft.doseTime }, set: { date in
                    let time = doseTime(from: date)
                    store.setup.doseHour = time.hour
                    store.setup.doseMinute = time.minute
                }), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                    .accessibilityIdentifier("setup.dose-time")
            }
        }
    }

    private func weekdays(for name: String) -> Binding<Set<Int>> {
        Binding(get: { store.setup.peptideSchedules[name]?.weekdays ?? [] }, set: { days in
            let time = store.setup.peptideSchedules[name]?.times.first ?? DoseTime(hour: draft.doseHour, minute: draft.doseMinute)
            store.setup.peptideSchedules[name] = days.isEmpty ? nil : .on(days, at: time)
        })
    }

    private func doseTime(from date: Date) -> DoseTime {
        DoseTime(hour: Calendar.current.component(.hour, from: date), minute: Calendar.current.component(.minute, from: date))
    }

    private var obstaclesScreen: some View {
        SetupQuestionPage(title: "What would you like help with?", subtitle: "Choose any concerns you have or skip this step.") {
            ForEach(SetupObstacle.allCases) { obstacle in
                SetupOptionRow(title: obstacle.title, icon: .symbol(obstacle.symbol), selected: draft.obstacles.contains(obstacle), multiple: true,
                               identifier: "setup.obstacle.\(obstacle.rawValue)") {
                    if draft.obstacles.contains(obstacle) { store.setup.obstacles.remove(obstacle) } else { store.setup.obstacles.insert(obstacle) }
                }
            }
        }
    }

    private var trustScreen: some View {
        SetupSummaryPage(
            symbol: "lock.shield",
            title: Text("Thank you for\ntrusting us"),
            subtitle: "You choose what to record and share.",
            identifier: "setup.privacy",
            showsUsageChoice: true
        ) {
            SetupSummaryRow("iphone", "Your privacy",
                            "Your journal stays on this iPhone unless you choose to back it up or share it.")
            Divider()
            SetupSummaryRow("stethoscope", "Your care",
                            "Along keeps a record. You and your clinician make treatment decisions.")
        }
    }

    private var remindersScreen: some View {
        SetupQuestionPage(title: "Would you like dose reminders?", subtitle: "Reminders follow your schedule. You can change them in Settings.") {
            ForEach(draft.compounds, id: \.self) { name in
                let schedule = draft.schedule(for: name)
                if schedule.kind != .unscheduled {
                    SetupCard {
                        Text(name).font(.headline)
                        Text("\(schedule.summary) · \(schedule.timesSummary)").font(.subheadline).foregroundStyle(SetupTheme.muted)
                    }
                }
            }
            if let reminderError {
                Text(reminderError).font(.footnote).foregroundStyle(SetupTheme.muted)
                    .accessibilityIdentifier("setup.reminders.notice")
            }
        }
    }

    private var referralField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Referral code", text: Binding(get: { draft.referralCode }, set: { store.setup.referralCode = String($0.uppercased().prefix(SetupDraft.referralLimit)) }))
                .font(.system(.title3, weight: .semibold)).multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($fieldFocused)
                .submitLabel(.done).onSubmit {
                    fieldFocused = false
                    if step == .referral && draft.canContinue(at: .referral) { advance() }
                }
                .padding(.horizontal, 16).frame(minHeight: 60)
                .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityIdentifier("setup.referral")
            if !draft.canContinue(at: .referral) {
                Text("Use letters, numbers, - or _ only.").font(.footnote).foregroundStyle(SetupTheme.highlight).frame(maxWidth: .infinity)
            }
        }
    }

    private var planScreen: some View {
        SetupPlanView(draft: draft, includeReflection: binding(\.includeReflection), editSchedule: {
            previousPlan = draft
            forward = false
            store.setup.step = .frequency
        }) {
            if draft.quickSetup {
                UsageAnalyticsToggle()
                DisclosureGroup("Have a referral code?") {
                    referralField.padding(.top, 8)
                }.padding(.top, 16)
            }
        }
    }

    // MARK: Paywall

    private var paywallScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: "Keep your Daybook",
                subtitle: draft.weeklyQuestion != nil
                    ? "Schedule, lot-aware Vault and your weekly question in one place."
                    : "Doses, lots and history together — without a second inventory app."
            )
            paywallProtocolPreview.padding(.top, SetupSpacing.section)
            VStack(alignment: .leading, spacing: 12) {
                benefit("checkmark.circle.fill", "One-tap dose log for \(draft.compounds.isEmpty ? "every peptide" : draft.compounds.prefix(2).joined(separator: " and "))")
                benefit("archivebox.fill", "Lot-aware Vault — find which vial a dose came from")
                benefit("bell.badge.fill", draft.remindersRequested == true ? draft.reminderSummary : "Optional reminders for each scheduled dose")
                if draft.hasChosenTarget && draft.steps.contains(.target) {
                    benefit("chart.xyaxis.line", "Track your goal of \(draft.formattedWeight(draft.targetKg))")
                } else {
                    benefit("mappin.and.ellipse", "3D site history alongside your dose records")
                }
            }.padding(.top, 20)
            MembershipPlans(selection: binding(\.plan), identifierPrefix: "setup.plan", showDebugExamples: true)
                .padding(.top, 22)
            if let notice = billingNotice {
                Text(notice).font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
                    .accessibilityIdentifier("setup.billing-notice")
            }
            paywallFinePrint.padding(.top, 18)
        }
        .task(id: step) {
            guard step == .paywall else { return }
            if billing.isEntitled && (!auth.isConfigured || auth.isSignedIn) {
                await completePaidSetup()
                return
            }
            analytics.track(.paywallViewed)
            guard billing.usesSuperwallDashboard else { return }
            _ = await billing.presentOnboardingPaywall()
            if billing.isEntitled {
                await completePaidSetup()
            }
        }
        .onChange(of: billing.isEntitled) { _, entitled in
            guard step == .paywall, entitled else { return }
            Task { await completePaidSetup() }
        }
    }

    private var paywallProtocolPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text("Your Daybook protocol")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                Spacer(minLength: 0)
            }
            if !draft.compounds.isEmpty {
                SetupFlowLayout(spacing: 6) {
                    ForEach(draft.compounds, id: \.self) { name in
                        HStack(spacing: 6) {
                            PeptideDot(color: PeptideColor.default(for: Peptide.category(for: name)), size: 8)
                            Text(name)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Daybook.ink)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Daybook.paper, in: Capsule())
                        .overlay(Capsule().strokeBorder(Daybook.edge, lineWidth: 0.6))
                    }
                }
            } else {
                Text("Ready for your first peptide whenever you add one.")
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .accessibilityHidden(true)
                Text((draft.asksForSchedule ? draft.frequency?.title : nil) ?? "Set your schedule anytime in the Protocol tab")
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(radius: 20)
        .accessibilityIdentifier("setup.paywall.preview")
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Daybook.cobalt).frame(width: 24)
            Text(text).font(.subheadline).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var billingNotice: String? {
        if let notice = billing.notice { return notice }
        #if DEBUG
        if billing.configuration.value?.superwallPublicKey == BillingConfiguration.localStoreKitKey {
            return "Local StoreKit prices. Simulator purchases unlock the app for this device only."
        }
        if !billing.isConfigured { return "Example prices for development. Purchases aren’t available in this build, so no payment will be taken." }
        #endif
        if !billing.isConfigured { return "Purchases aren’t available in this build. No payment will be taken." }
        if billing.catalogState == .loading { return "Loading App Store plans…" }
        if case .failed = billing.catalogState { return "We couldn’t load App Store plans. Check your connection and try again." }
        return nil
    }

    private var paywallAction: FooterAction {
        if billing.isEntitled {
            return FooterAction(title: "Open Along") {
                Task { await completePaidSetup() }
            }
        }
        if billing.isBusy || auth.isBusy { return FooterAction(title: "Please wait…", enabled: false) {} }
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
        var userID = auth.user?.id
        if userID == nil && auth.isConfigured {
            guard let verified = await auth.ensureSignedInAfterPurchase(email: submitted.accountEmail) else {
                if auth.journals?.active === source { source.setup.step = .account }
                return
            }
            userID = verified
        }
        if let profiles = auth.journals, let userID {
            guard let selected = await profiles.continueSetup(submitted, from: source, userID: userID) else { return }
            destination = selected
        }
        guard auth.journals == nil || auth.journals?.active === destination,
              !destination.journal.hasOnboarded, destination.setup.step == .paywall else { return }
        if destination.finishSetup(), destination.journal.isDesignPreview != true, !destination.journal.hasSampleData {
            analytics.track(.setupCompleted)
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
        VStack(spacing: 4) {
            MembershipDisclosure(plan: draft.plan)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { paywallLinks }
                VStack(spacing: 0) { paywallLinks }
            }.font(.caption).foregroundStyle(SetupTheme.muted).tint(SetupTheme.muted).frame(minHeight: 44)
            #if DEBUG
            Button("Open design preview") {
                Task { await completeSkippedPaywall() }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(SetupTheme.ink)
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

// MARK: - Typed weight

private struct WeightTarget: Identifiable {
    let path: WritableKeyPath<SetupDraft, Double>
    let title: String
    var id: String { title }
}

private struct SetupWeightEntrySheet: View {
    let title: String
    let unit: WeightUnit
    let current: Double
    let save: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var range: ClosedRange<Double> { unit == .kg ? SetupDraft.weightRange : 66.0...550.0 }
    private var value: Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
            .flatMap { range.contains($0) ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField(current.formatted(.number.precision(.fractionLength(1))), text: $text)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .font(.system(.title, weight: .semibold)).monospacedDigit()
                        .padding(16)
                        .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("\(title) in \(unit.rawValue)")
                        .accessibilityIdentifier("setup.weight.field")
                    Text("Enter \(range.lowerBound.formatted()) to \(range.upperBound.formatted()) \(unit.rawValue).")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                }
                .padding(24)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SetupPrimaryButton(title: "Save", enabled: value != nil, identifier: "setup.weight.save") {
                    guard let value else { return }
                    save(value)
                    dismiss()
                }
                .padding(.horizontal, SetupSpacing.margin).padding(.vertical, 10)
            }
            .appBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .alongKeyboardDismiss()
        }
        .alongSheet(detents: [.medium, .large])
        .onAppear { focused = true }
    }
}

private struct SetupAgeConfirmation: View {
    let years: Int
    let cancel: () -> Void
    let confirm: () -> Void
    @State private var height: CGFloat = 296

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Button(action: cancel) {
                    Image(systemName: "xmark").font(.subheadline.bold())
                        .frame(width: 36, height: 36).background(Daybook.sage, in: Circle())
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .foregroundStyle(SetupTheme.ink)
                .accessibilityLabel("Close").accessibilityIdentifier("setup.age.close")
                .frame(maxWidth: .infinity, alignment: .trailing)
                Text("Are you \(years) years old?")
                    .font(.title2.bold()).foregroundStyle(SetupTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("setup.age.question")
                Text("Please confirm your age to continue using Along.")
                    .font(.body).foregroundStyle(SetupTheme.muted)
                    .padding(.bottom, 12)
                SetupPrimaryButton(title: "Yes, I confirm", identifier: "setup.age.confirm", action: confirm)
                SetupTextButton(title: "No, I entered the wrong birthday", identifier: "setup.age.edit", action: cancel)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .alongSheet(detents: [.height(height)])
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
            Text(message).font(.footnote).foregroundStyle(SetupTheme.muted)
            if sync.conflict == nil {
                Button("Retry account backup") { Task { await sync.prepare() } }
            }
        }
        Button("Sign out") { auth.signOut() }
            .frame(minHeight: 44)
    }
}

/// Native Apple HIG `ASAuthorizationAppleIDButton` wired to `AuthStore.signInWithApple()`.
private struct AppleContinueButton: UIViewRepresentable {
    var style: ASAuthorizationAppleIDButton.Style
    var isEnabled: Bool
    var identifier: String
    var action: () -> Void

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func tapped() { action() }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(authorizationButtonType: .continue, authorizationButtonStyle: style)
        button.cornerRadius = 28
        button.isEnabled = isEnabled
        button.accessibilityIdentifier = identifier
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
        uiView.isEnabled = isEnabled
        uiView.accessibilityIdentifier = identifier
    }
}
