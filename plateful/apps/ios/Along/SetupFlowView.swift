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
    @State private var showBackup = false
    @State private var showLocalData = false
    @State private var showSignIn = false
    @State private var restoreAfterSignIn = false
    @State private var requestingReminders = false
    @State private var reminderError: String?
    @State private var completingPurchase = false
    @State private var search = ""
    @State private var accountEmail = ""
    @State private var accountPassword = ""
    @State private var showPassword = false
    // Never write the picker value to the resumable setup draft.
    @State private var birthday: Date?
    @State private var ageToConfirm: Int?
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
                    Text(paywallCaption)
                        .font(.caption)
                        .foregroundStyle(Daybook.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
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
            return FooterAction(title: "Set up my first week") { startSetup() }
        case .birthday:
            let age = birthday.flatMap { SetupDraft.adultAge(for: $0) }
            return FooterAction(title: "Continue", enabled: age != nil) { ageToConfirm = age }
        case .compounds: return FooterAction(title: draft.compounds.isEmpty ? "Add a peptide later" : "Continue", action: advance)
        case .goals: return FooterAction(title: draft.goals.isEmpty ? "Skip" : "Continue", action: advance)
        case .baseline: return FooterAction(title: draft.baselineRatings.isEmpty ? "Skip for now" : "Continue",
                                            enabled: draft.canContinue(at: .baseline), action: advance)
        case .reminders: return FooterAction(title: requestingReminders ? "Please wait…" : "Turn on reminders", symbol: "bell.fill", enabled: !requestingReminders, action: { saveReminderChoice(enabled: true) })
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
        case .reminders:
            SetupTextButton(title: "Not now", identifier: "setup.reminders.skip") {
                saveReminderChoice(enabled: false)
            }.disabled(requestingReminders)
        case .paywall where !billing.isEntitled:
            SetupTextButton(title: "Continue free", identifier: "setup.continue-free") {
                Task { await completeSetup(paid: false) }
            }
            .disabled(billing.isBusy || auth.isBusy || completingPurchase)
        default:
            EmptyView()
        }
    }

    // MARK: Navigation

    /// One route for everyone. Older drafts may still carry quickSetup; it no longer changes anything.
    private func startSetup() {
        store.setup.quickSetup = false
        advance()
    }

    private func advance() {
        guard draft.canContinue(at: step) || (step == .account && (!auth.isConfigured || auth.isSignedIn)) else { return }
        move(to: draft.step(after: step))
    }

    /// A draft resumed on a retired screen moves on without needing that screen's answer.
    private func skipRetired() {
        guard SetupDraft.retiredSteps.contains(step) else { return }
        move(to: draft.step(after: step))
    }

    private func move(to destination: SetupStep?) {
        guard let destination else { return }
        fieldFocused = false
        forward = true
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.24)) { store.setup.step = destination }
        reminderError = nil
        _ = store.saveSetup()
    }

    private func back() {
        guard !requestingReminders else { return }
        fieldFocused = false
        guard let previous = draft.step(before: step) else { return }
        forward = false
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.24)) { store.setup.step = previous }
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
        case .birthday: birthdayScreen
        case .experience: experienceScreen
        case .compounds: compoundsScreen
        case .schedules: schedulesScreen
        case .goals: goalsScreen
        case .baseline: baselineScreen
        case .reminders: remindersScreen
        case .firstDose: SetupFirstDoseView()
        case .account:
            if auth.isConfigured { accountScreen }
            else {
                SetupSummaryPage(
                    symbol: "book.closed",
                    title: Text("Keep your data\non this iPhone"),
                    subtitle: "This build saves your Along data on this iPhone.",
                    identifier: "setup.local-journal"
                ) {
                    SetupSummaryRow("iphone", "On this iPhone", "You can continue without creating an account.")
                    Divider()
                    SetupSummaryRow("arrow.up.doc", "Have a backup?",
                                    "Choose Restore backup to open your saved data.")
                }
            }
        case .paywall: paywallScreen
        // Retired screens: a draft saved on one moves straight on.
        case .source, .motivation, .focus, .horizon, .obstacles, .showcase, .pinMap, .weight, .target, .commitment,
             .shelf, .glpSurvey, .frequency, .doseTime, .firstPage, .letter, .trust, .referral, .ready, .building, .plan:
            Color.clear.task { skipRetired() }
        }
    }

    private var accountScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: auth.isSignedIn ? "Your account" : billing.isEntitled ? "Connect your account" : "Create your account",
                subtitle: auth.isSignedIn ? "Your Along data is linked to this account." : billing.isEntitled ? "Your membership is active. Confirm your account to open your Along data." : "Use your account to back up your Along data and open it on another device."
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
            Text("Your first peptide protocol, without the spreadsheet.")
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
        SetupQuestionPage(title: "What are you hoping to notice?",
                          subtitle: "We’ll ask about these once a week so you can see your own trend.") {
            ForEach(SetupGoal.allCases) { goal in
                SetupOptionRow(title: goal.title,
                               detail: FeelingEntry.Measure.measures(for: goal).map(\.rawValue).joined(separator: " · "),
                               icon: .symbol(goal.symbol), selected: draft.goals.contains(goal), multiple: true,
                               identifier: "setup.goal.\(goal.rawValue)") {
                    if draft.goals.contains(goal) { store.setup.goals.remove(goal) } else { store.setup.goals.insert(goal) }
                }
            }
            if !draft.checkInMeasures.isEmpty {
                Text("Your weekly check-in: \(draft.checkInMeasures.map(\.phrase).joined(separator: ", ")).")
                    .font(.footnote).foregroundStyle(SetupTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("setup.goals.measures")
            }
        }
    }

    private var baselineScreen: some View {
        let started = draft.experience == .experienced
        return SetupScrollPage {
            SetupHeading(title: started ? "Where are things today?" : "Before you start",
                         subtitle: started ? "Rate today. Your 4-week summary compares your weekly check-ins with this."
                                           : "Rate how things are now, before your first dose. Your 4-week summary compares your weekly check-ins with this.")
            ForEach(draft.checkInMeasures) { measure in
                CheckInRatingRow(measure: measure,
                                 rating: Binding(get: { store.setup.baselineRatings[measure.rawValue] },
                                                 set: { store.setup.baselineRatings[measure.rawValue] = $0 }),
                                 identifier: "setup.baseline.\(measure.rawValue)")
                    .padding(.top, SetupSpacing.section)
            }
            Text("Skip this and your first weekly check-in becomes your starting point.")
                .font(.caption).foregroundStyle(SetupTheme.muted).padding(.top, 16)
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

    private var schedulesScreen: some View {
        SetupScrollPage {
            SetupHeading(title: draft.compounds.count == 1 ? "When do you take \(draft.compounds[0])?" : "When do you take each one?",
                         subtitle: "Use your own protocol. Each peptide keeps its own schedule.")
            ForEach(draft.compounds, id: \.self) { name in
                SetupScheduleCard(name: name, schedule: Binding(get: { store.setup.peptideSchedules[name] },
                                                                set: { store.setup.peptideSchedules[name] = $0 }))
                    .padding(.top, SetupSpacing.section)
            }
            Text("Along never suggests a schedule. You can change any of this later in Protocol.")
                .font(.caption).foregroundStyle(SetupTheme.muted).padding(.top, 12)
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

    // MARK: Paywall

    private var paywallScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: "Keep everything in one place",
                subtitle: "Along is free for one peptide. Along Plus keeps your whole protocol together."
            )
            paywallProtocolPreview.padding(.top, SetupSpacing.section)
            VStack(alignment: .leading, spacing: 14) {
                Text("ALONG PLUS")
                    .font(.system(size: 11, weight: .bold)).tracking(1.1).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(AlongPlus.Feature.allCases, id: \.self) { feature in
                    benefit(feature.symbol, feature.title, feature.detail)
                }
            }.padding(.top, 20)
            MembershipPlans(selection: binding(\.plan), identifierPrefix: "setup.plan", showDebugExamples: true)
                .padding(.top, 22)
            if !draft.pausedOnFreePlan.isEmpty {
                SetupNote(text: "On the free plan, \(FourWeekSummary.list(draft.pausedOnFreePlan)) \(draft.pausedOnFreePlan.count == 1 ? "is" : "are") paused, not deleted. Upgrade any time to resume \(draft.pausedOnFreePlan.count == 1 ? "it" : "them").",
                          symbol: "pause.circle")
                    .padding(.top, 16)
                    .accessibilityIdentifier("setup.paywall.free-note")
            }
            if let notice = billingNotice {
                Text(notice).font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
                    .accessibilityIdentifier("setup.billing-notice")
            }
            paywallFinePrint.padding(.top, 18)
        }
        .task(id: step) {
            guard step == .paywall else { return }
            // Membership already confirmed → open the Daybook without another tap.
            if billing.isEntitled {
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
                Text(draft.firstWeekSummary)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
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
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(radius: 20)
        .accessibilityIdentifier("setup.paywall.preview")
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Daybook.cobalt).frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                Text(detail).font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Trial wording appears only when StoreKit reports a trial this person can use.
    private var paywallCaption: String {
        if let product = billing.product(for: draft.plan.billingPlan), let days = product.trialDays {
            return "\(days) days free, then \(product.priceWithPeriod) · Cancel anytime"
        }
        return "Cancel anytime in App Store settings"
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
        if let product = billing.product(for: draft.plan.billingPlan), let days = product.trialDays {
            title = "Start \(days)-day free trial"
        } else if let product = billing.product(for: draft.plan.billingPlan) {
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

    private func completePaidSetup() async { await completeSetup(paid: true) }

    /// Paid or free, setup finishes the same way: the account link is best effort and
    /// the person lands on Today. Without Plus, extra peptides are paused when read.
    private func completeSetup(paid: Bool) async {
        guard !completingPurchase else { return }
        completingPurchase = true
        defer { completingPurchase = false }
        persistAccountCredentials()
        let source = store
        let submitted = source.setup
        var destination = source

        // Best-effort account link — never bounce back to Account or strand
        // someone on the paywall.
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
