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
    @State private var requestingReminders = false
    @State private var reminderError: String?
    @State private var completingPurchase = false
    @State private var previousPlan: SetupDraft?
    @State private var search = ""
    @State private var accountEmail = ""
    @State private var accountPassword = ""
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
                    .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .background(SetupTheme.surface.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        // Keyboard must not resize the setup chrome — that layout thrash was crashing email fields.
        .ignoresSafeArea(.keyboard)
        .tint(SetupTheme.ink)
        .sheet(isPresented: $showBackup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
        .sheet(isPresented: $showLocalData) { LocalDataView() }
        .sheet(isPresented: $showSignIn) {
            SetupSignInSheet(
                restoreBackup: {
                    showSignIn = false
                    Task { try? await Task.sleep(for: .seconds(0.4)); showBackup = true }
                },
                onSignedIn: {
                    showSignIn = false
                }
            )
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
            .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 4)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
    }

    private struct FooterAction {
        var title: String
        var symbol: String? = nil
        var enabled = true
        var action: () -> Void
    }

    @ViewBuilder private var footer: some View {
        if step != .building {
            let primary = primaryAction
            VStack(spacing: 6) {
                SetupPrimaryButton(title: primary.title, symbol: primary.symbol, enabled: primary.enabled,
                                   identifier: step == .paywall ? "setup.subscribe" : "setup.continue", action: primary.action)
                if step != .welcome || !typeSize.isAccessibilitySize { footerAccessory }
            }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 8)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .background(alignment: .top) {
                SetupTheme.surface.ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [SetupTheme.surface.opacity(0), SetupTheme.surface], startPoint: .top, endPoint: .bottom)
                            .frame(height: 24).offset(y: -24).allowsHitTesting(false)
                    }
            }
        }
    }

    private var primaryAction: FooterAction {
        switch step {
        case .welcome:
            return FooterAction(title: "Set up my tracker") { startSetup(quick: true) }
        case .birthday:
            if draft.birthDate != nil { return FooterAction(title: "Confirm date of birth", enabled: draft.isAdult(), action: advance) }
            return FooterAction(title: "I’m 18 or older") {
                store.setup.confirmedAdult = true
                advance()
            }
        case .source: return FooterAction(title: draft.heardFrom == nil ? "Skip" : "Continue", action: advance)
        case .obstacles: return FooterAction(title: draft.obstacles.isEmpty ? "Skip" : "Continue", action: advance)
        case .commitment: return FooterAction(title: "Continue", action: advance)
        case .compounds: return FooterAction(title: draft.compounds.isEmpty ? "Add a peptide later" : "Continue", action: advance)
        case .reminders: return FooterAction(title: requestingReminders ? "Please wait…" : "Turn on reminders", symbol: "bell.fill", enabled: !requestingReminders, action: { saveReminderChoice(enabled: true) })
        case .referral:
            return FooterAction(title: draft.referralCode.isEmpty ? "Skip" : "Continue", enabled: draft.canContinue(at: .referral), action: advance)
        case .ready: return FooterAction(title: "See my schedule", action: advance)
        case .plan:
            return FooterAction(title: auth.isConfigured ? "Continue to account" : "Continue", enabled: draft.canContinue(at: .plan), action: advance)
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

    @ViewBuilder private var footerAccessory: some View {
        switch step {
        case .welcome:
            SetupTextButton(title: "Walk me through Along", identifier: "setup.guided") { startSetup(quick: false) }
            if auth.isSignedIn {
                SignedInSetupActions()
            } else {
                Button { showSignIn = true } label: {
                    (Text("Already have an account? ").foregroundStyle(SetupTheme.muted) + Text("Sign in").fontWeight(.semibold).foregroundStyle(SetupTheme.ink))
                        .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("setup.sign-in")
            }
            if store.hasPersonalRecords {
                SetupTextButton(title: "Your data & reminders", identifier: "setup.local-data") { showLocalData = true }
            }
        case .reminders:
            SetupTextButton(title: "Not now", identifier: "setup.reminders.skip") {
                saveReminderChoice(enabled: false)
            }.disabled(requestingReminders)
        case .paywall:
            Text("No free trial · Cancel anytime").font(.caption).foregroundStyle(SetupTheme.muted)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        default:
            EmptyView()
        }
    }

    // MARK: Navigation

    private func startSetup(quick: Bool) {
        store.setup.quickSetup = quick
        advance()
    }

    private func advance() {
        guard draft.canContinue(at: step) || (step == .account && (!auth.isConfigured || auth.isSignedIn)) else { return }
        fieldFocused = false
        var next = store.setup
        if step == .weight { next.prepareTarget() }
        if step == .target { next.hasChosenTarget = true }
        guard let destination = next.step(after: step) else { return }
        let finishedEditing = previousPlan != nil && (step == .doseTime || (step == .frequency && next.frequency == .later))
        next.step = finishedEditing ? .plan : destination
        if finishedEditing { previousPlan = nil }
        forward = true
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { store.setup = next }
        reminderError = nil
        _ = store.saveSetup()
    }

    private func back() {
        guard !requestingReminders else { return }
        fieldFocused = false
        guard let previous = draft.step(before: step) else { return }
        forward = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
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
        case .source: sourceScreen
        case .showcase: showcaseScreen
        case .pinMap: pinMapScreen
        case .birthday: birthdayScreen
        case .weight: weightScreen
        case .target: targetScreen
        case .commitment: commitmentScreen
        case .compounds: compoundsScreen
        case .frequency: frequencyScreen
        case .doseTime: doseTimeScreen
        case .obstacles: obstaclesScreen
        case .trust: trustScreen
        case .reminders: remindersScreen
        case .referral: referralScreen
        case .ready: readyScreen
        case .building: Color.clear.task { advance() }
        case .plan:
            SetupPlanView(draft: draft, editSchedule: {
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
        case .account:
            if auth.isConfigured { accountScreen }
            else {
                SetupQuestionPage(title: "Keep your journal on this iPhone", subtitle: "This build saves your protocol on this device. You can export and restore a backup from Settings.") {
                    Label("Saved on this iPhone", systemImage: "iphone")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .paywall: paywallScreen
        }
    }

    private var accountScreen: some View {
        SetupScrollPage {
            SetupHeading(
                title: billing.isEntitled ? "Connect your journal" : "Save your protocol",
                subtitle: billing.isEntitled ? "Your membership is active. Confirm your account to open your journal." : "Use your account to keep a backup and open your journal on another device."
            )
            VStack(spacing: 12) {
                AlongFormField(text: $accountEmail, kind: .email, placeholder: "Email", identifier: "setup.account.email") {
                    fieldFocused = false
                }
                if !auth.isSignedIn {
                    AlongFormField(text: $accountPassword, kind: .password, placeholder: "Password (min 6 characters)", identifier: "setup.account.password") {
                        let action = accountAction
                        if action.enabled { action.action() }
                    }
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
            .padding(.top, 20)

            if !auth.isSignedIn {
                HStack(spacing: 12) {
                    Rectangle().fill(SetupTheme.border).frame(height: 1)
                    Text("or").font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted)
                    Rectangle().fill(SetupTheme.border).frame(height: 1)
                }
                .padding(.vertical, 8)

                accountProvider("Continue with Apple", identifier: "apple", filled: true) {
                    Image(systemName: "apple.logo").font(.system(size: 19, weight: .medium))
                } action: {
                    fieldFocused = false
                    Task { await continueWithProvider(auth.signInWithApple) }
                }
                accountProvider("Continue with Google", identifier: "google", filled: false) {
                    Text("G").font(.system(size: 19, weight: .bold, design: .rounded))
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
            .foregroundStyle(filled ? SetupTheme.inverseInk : SetupTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(filled ? SetupTheme.ink : SetupTheme.surface, in: Capsule())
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
            Text("Track your peptides\nin one place").setupTitleFont().multilineTextAlignment(.center).foregroundStyle(SetupTheme.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 24).padding(.bottom, 26)
    }

    private var experienceScreen: some View {
        SetupQuestionPage(title: "Where are you with peptides?", subtitle: "We’ll shape your setup around where you are right now.") {
            ForEach(PeptideExperience.allCases) { option in
                SetupOptionRow(title: option.title, detail: option.detail, icon: .symbol(option.symbol), selected: draft.experience == option,
                               identifier: "setup.experience.\(option.rawValue)") { store.setup.experience = option }
            }
        }
    }

    private var goalsScreen: some View {
        SetupQuestionPage(title: "What are your peptides for?", subtitle: "Choose all that apply. Your protocol is organised around these.") {
            ForEach(SetupGoal.allCases) { goal in
                SetupOptionRow(title: goal.title, icon: .symbol(goal.symbol), selected: draft.goals.contains(goal), multiple: true,
                               identifier: "setup.goal.\(goal.rawValue)") {
                    if draft.goals.contains(goal) { store.setup.goals.remove(goal) } else { store.setup.goals.insert(goal) }
                }
            }
        }
    }

    private var sourceScreen: some View {
        SetupQuestionPage(title: "Where did you hear about us?", subtitle: "Optional. You can skip this question.") {
            ForEach(HeardFrom.allCases) { source in
                SetupOptionRow(
                    title: source.title,
                    icon: .symbol(source.symbol),
                    selected: draft.heardFrom == source,
                    identifier: "setup.source.\(source.rawValue)"
                ) { store.setup.heardFrom = source }
            }
        }
    }

    private var showcaseScreen: some View {
        SetupQuestionPage(title: "Know exactly what you took, and when", subtitle: "Log each dose in one tap: the peptide, the amount and the time. Your whole week, at a glance.") {
            SetupWeekCard(pattern: [true, true, false, true, true, false, true], animated: !reduceMotion, footnote: "Next · BPC-157, tomorrow at 8:00")
        }
    }

    private var pinMapScreen: some View {
        SetupQuestionPage(
            title: "Pin sites, remembered",
            subtitle: "Mark a spot when you log. Progress shows your own pattern over time — Along never picks a site for you."
        ) {
            InjectionSitePicker(
                peptideName: "Your dose",
                heat: SpotHeat(),
                lastSpot: nil,
                initial: nil,
                isDemo: true,
                onFinish: { _ in },
                onCancel: {}
            )
            .frame(minHeight: 460)
            .padding(.horizontal, -8)
            .accessibilityIdentifier("setup.pinMap.demo")
        }
    }

    @ViewBuilder private var birthdayScreen: some View {
        if let savedBirthday = draft.birthDate {
            legacyBirthdayPicker(savedBirthday)
        } else {
            SetupQuestionPage(title: "Are you 18 or older?", subtitle: "Along is for adults. Confirm your age to set up your tracker.") {
                SetupIconTile(icon: .symbol("person.crop.circle"), size: 64)
            }
        }
    }

    private func legacyBirthdayPicker(_ savedBirthday: Date) -> some View {
        SetupQuestionPage(title: "When were you born?", subtitle: "Along is for adults aged 18 and over.") {
            DatePicker("Date of birth", selection: Binding(get: { draft.birthDate ?? savedBirthday }, set: { store.setup.birthDate = $0 }), in: Self.birthRange, displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                .accessibilityIdentifier("setup.birthday")
            Group {
                if let age = draft.age(), draft.isAdult() {
                    Text("You’re \(age)").foregroundStyle(SetupTheme.muted)
                } else {
                    Text("You need to be 18 or older to use Along.").foregroundStyle(SetupTheme.highlight)
                }
            }.font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).contentTransition(.numericText())
        }
    }

    private static var birthRange: ClosedRange<Date> {
        let calendar = Calendar.current
        let earliest = calendar.date(byAdding: .year, value: -110, to: .now) ?? .distantPast
        return earliest...Date.now
    }

    private var weightScreen: some View {
        SetupQuestionPage(title: "What’s your current weight?", subtitle: "Your starting point, saved as your first weight record.") {
            SetupUnitToggle(left: "lb", right: "kg", isRight: binding(\.usesMetric)).frame(maxWidth: .infinity)
            weightReadout(label: "Current weight", kilograms: draft.weightKg)
            weightRuler(\.weightKg, anchor: nil, label: "Current weight")
        }
    }

    private var targetScreen: some View {
        SetupQuestionPage(title: "What’s your goal weight?", subtitle: "You can change this at any time.") {
            weightReadout(label: draft.targetDirection, kilograms: draft.targetKg)
            weightRuler(\.targetKg, anchor: draft.weightKg, label: "Goal weight")
        }
    }

    private func weightReadout(label: String, kilograms: Double) -> some View {
        VStack(spacing: 6) {
            Text(label).font(.subheadline).foregroundStyle(SetupTheme.muted)
            Text(draft.formattedWeight(kilograms)).font(.system(size: 44, weight: .bold)).monospacedDigit()
                .foregroundStyle(SetupTheme.ink).contentTransition(.numericText())
        }.frame(maxWidth: .infinity).padding(.top, 18)
    }

    private func weightRuler(_ path: WritableKeyPath<SetupDraft, Double>, anchor: Double?, label: String) -> some View {
        let unit = draft.weightUnit
        let range = unit == .kg ? SetupDraft.weightRange : 66.0...550.0
        return SetupRuler(value: Binding(get: { unit.display(store.setup[keyPath: path]) }, set: { value in
            let kilograms = min(SetupDraft.weightRange.upperBound, max(SetupDraft.weightRange.lowerBound, unit.kilograms(value)))
            store.setup[keyPath: path] = (kilograms * 100).rounded() / 100
        }), range: range, step: unit == .kg ? 0.1 : 0.5, anchor: anchor.map(unit.display), accessibilityLabel: label, unit: unit.rawValue)
        .id(unit)
        .padding(.horizontal, -24)
        .accessibilityIdentifier("setup.ruler")
    }

    private var commitmentScreen: some View {
        VStack(spacing: 14) {
            Spacer()
            SetupRingArtwork(symbol: "calendar.badge.checkmark").padding(.bottom, 10)
            commitmentTitle.setupTitleFont().multilineTextAlignment(.center).foregroundStyle(SetupTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(commitmentDetail).font(.body).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
            Spacer(); Spacer()
        }.padding(.horizontal, 32)
    }

    private var commitmentTitle: Text {
        if draft.tracksWeightGoal && abs(draft.targetChange) >= 0.5 {
            return Text("Reaching ") + Text(draft.formattedWeight(draft.targetKg)).foregroundStyle(SetupTheme.highlight) + Text(" starts with consistency")
        }
        return Text("Consistency is the part ") + Text("you control").foregroundStyle(SetupTheme.highlight)
    }

    private var commitmentDetail: String {
        switch draft.experience {
        case .planning?: "Protocols run on schedules. Set yours up now, and from your first dose you’ll know exactly where you are."
        case .experienced?: "Protocols run on schedules. Keep every dose, amount and time in one place, so nothing slips."
        default: "Protocols run on schedules. Missed or doubled doses are easy to make early on. Along keeps you on track."
        }
    }

    private var compoundsScreen: some View {
        SetupScrollPage {
            SetupHeading(title: "Which peptides do you want to track?", subtitle: "Tap to add. Search for anything not listed.")
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(SetupTheme.muted)
                TextField("Search peptides", text: $search).focused($fieldFocused)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                    .onSubmit { fieldFocused = false }
                    .accessibilityIdentifier("setup.compounds.search")
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(SetupTheme.muted) }.accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 50)
            .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 20)

            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty {
                chipSection("Popular peptides") {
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
                    MissingPeptideActions(query: query, customIdentifier: "setup.compounds.add", addCustom: addSearchedCompound)
                } else {
                    chipSection("Results") {
                        ForEach(matches) { compoundChip($0.name, clearingSearch: true) }
                        if !matches.contains(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) && SetupDraft.validCompound(query) {
                            SetupChip(title: "Add “\(query)” as custom", selected: false, identifier: "setup.compounds.add") { addSearchedCompound() }
                        }
                    }
                }
            }
            if !draft.compounds.isEmpty {
                Text("\(draft.compounds.count) selected").font(.footnote.weight(.medium)).foregroundStyle(SetupTheme.muted).padding(.top, 16)
            }
        }
    }

    private func compoundChip(_ name: String, clearingSearch: Bool = false) -> some View {
        SetupChip(title: name, selected: draft.contains(name), identifier: "setup.compound.\(name)") {
            store.setup.toggleCompound(name)
            if clearingSearch { search = ""; fieldFocused = false }
        }
    }

    private func addSearchedCompound() {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SetupDraft.validCompound(query) else { return }
        let canonical = Peptide.library.first { $0.name.caseInsensitiveCompare(query) == .orderedSame }?.name ?? query
        if !draft.contains(canonical) { store.setup.toggleCompound(canonical) }
        fieldFocused = false
        search = ""
    }

    private func chipSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).tracking(0.8).foregroundStyle(SetupTheme.muted)
            SetupFlowLayout(spacing: 8) { content() }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22)
    }

    private var frequencyScreen: some View {
        SetupQuestionPage(
            title: draft.quickSetup
                ? "What’s your schedule?"
                : (draft.experience == .planning ? "How often will you dose?" : "How often do you dose?"),
            subtitle: draft.quickSetup
                ? draft.compounds.joined(separator: " · ")
                : "Choose the frequency in your own protocol. You’ll set each peptide’s days and times in the app."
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
            SetupQuestionPage(title: "Set your schedule later", subtitle: "When you add your first peptide in Your peptides, you can choose its days and times.") {
                Image(systemName: "calendar").font(.largeTitle).foregroundStyle(SetupTheme.muted)
                    .accessibilityHidden(true)
            }
        } else if draft.frequency == .varies {
            SetupQuestionPage(title: "When is each peptide scheduled?", subtitle: "Choose the days and time you follow for each peptide. Leave the days blank to set a schedule later in Your peptides, including intervals or multiple times a day.") {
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
                    Text(draft.frequency == .weekly ? "Choose one day" : "Choose at least two days")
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
        SetupQuestionPage(title: draft.experience == .experienced ? "What’s getting in the way?" : "What feels hardest about it?", subtitle: "Optional. Choose anything you’d like help tracking.") {
            ForEach(SetupObstacle.allCases) { obstacle in
                SetupOptionRow(title: obstacle.title, icon: .symbol(obstacle.symbol), selected: draft.obstacles.contains(obstacle), multiple: true,
                               identifier: "setup.obstacle.\(obstacle.rawValue)") {
                    if draft.obstacles.contains(obstacle) { store.setup.obstacles.remove(obstacle) } else { store.setup.obstacles.insert(obstacle) }
                }
            }
        }
    }

    private var trustScreen: some View {
        ScrollView {
            VStack(spacing: 18) {
                SetupRingArtwork(symbol: "lock.shield")
                SetupHeading(title: "Thank you for trusting us", subtitle: "Now let’s build your protocol.", centered: true)
                VStack(spacing: 14) {
                    trustRow("iphone", "Private by design", "Your protocol stays on this iPhone, with optional cloud backup when you’re signed in. We never sell your data.")
                    Divider()
                    trustRow("stethoscope", "A tracker, not a prescriber", "Along keeps your record straight. Dosing and treatment decisions stay with you and your clinician.")
                }
                .padding(18).background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                UsageAnalyticsToggle()
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func trustRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SetupIconTile(icon: .symbol(symbol), size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                Text(detail).font(.footnote).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var remindersScreen: some View {
        SetupQuestionPage(title: "Remind you when a dose is due?", subtitle: "Use the schedule you entered. You can change reminders in Settings.") {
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

    private var referralScreen: some View {
        SetupQuestionPage(title: "Have a referral code?", subtitle: "Optional. Enter a code from a creator or friend.", centered: false) {
            referralField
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

    private var readyScreen: some View {
        SetupQuestionPage(title: draft.compounds.isEmpty ? "Your schedule preview" : "When was your last injection?",
                          subtitle: draft.compounds.isEmpty ? "You can add your first peptide and its schedule later." : "Optional. Add a past injection for any peptide, or continue if you haven’t started.") {
            ForEach(draft.compounds, id: \.self) { name in
                SetupCard {
                    Text(name).font(.headline)
                    if let entry = draft.lastInjections[name] {
                        DatePicker("Last injection", selection: Binding(get: { entry.takenAt }, set: { date in
                            guard let key = DayIdentity.key(for: date) else { return }
                            var updated = entry
                            updated.takenAt = date
                            updated.dayKey = key
                            store.setup.lastInjections[name] = updated
                        }), in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                        Picker("Site (optional)", selection: Binding(get: { entry.site }, set: { store.setup.lastInjections[name]?.site = $0 })) {
                            Text("Unspecified").tag(InjectionSite?.none)
                            ForEach(InjectionSite.allCases) { site in Text(site.title).tag(Optional(site)) }
                        }
                        Button("Remove entry") { store.setup.lastInjections[name] = nil }
                            .accessibilityLabel("Remove last injection for \(name)")
                    } else {
                        Button {
                            let now = Date.now
                            if let key = DayIdentity.key(for: now) {
                                store.setup.lastInjections[name] = SetupInjection(takenAt: now, dayKey: key)
                            }
                        } label: { Label("Add last injection", systemImage: "plus") }
                        .accessibilityLabel("Add last injection for \(name)")
                        .accessibilityIdentifier("setup.last-injection.\(name)")
                    }
                }
            }
        }
    }

    // MARK: Paywall

    private var paywallScreen: some View {
        SetupScrollPage {
            SetupHeading(title: "Unlock your protocol", subtitle: "Track the peptides and schedules you choose.")
            VStack(alignment: .leading, spacing: 14) {
                benefit("checkmark.circle.fill", "One-tap dose log for \(draft.compounds.isEmpty ? "every peptide" : draft.compounds.prefix(2).joined(separator: " and "))")
                benefit("bell.badge.fill", draft.remindersRequested == true ? draft.reminderSummary : "Optional reminders for each scheduled dose")
                benefit("chart.line.uptrend.xyaxis", draft.tracksWeightGoal ? "Progress towards \(draft.formattedWeight(draft.targetKg))" : "A full history of every dose")
            }.padding(.top, 22)
            VStack(spacing: 12) {
                planOption(.annual, title: "Yearly", period: "year", badge: "BEST VALUE")
                planOption(.monthly, title: "Monthly", period: "month", badge: nil)
            }.padding(.top, 26)
            if let notice = billingNotice {
                Text(notice).font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
                    .accessibilityIdentifier("setup.billing-notice")
            }
            paywallFinePrint.padding(.top, 18)
        }
        .task(id: step) {
            guard step == .paywall else { return }
            analytics.track(.paywallViewed)
            guard billing.usesSuperwallDashboard else { return }
            _ = await billing.presentOnboardingPaywall()
        }
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(SetupTheme.ink).frame(width: 26)
            Text(text).font(.body).foregroundStyle(SetupTheme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func planOption(_ plan: OnboardingPlan, title: String, period: String, badge: String?) -> some View {
        let selected = draft.plan == plan
        let detailsLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        let price = billing.product(for: plan.billingPlan)?.displayPrice ?? examplePrice(plan)
        return Button { store.setup.plan = plan } label: {
            VStack(spacing: 0) {
                if let badge {
                    Text(badge).font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(selected ? SetupTheme.inverseInk : SetupTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 28).background(selected ? SetupTheme.ink : SetupTheme.tile)
                }
                HStack(spacing: 14) {
                    ZStack {
                        Circle().strokeBorder(selected ? SetupTheme.ink : SetupTheme.border, lineWidth: 1.5)
                        if selected { Circle().fill(SetupTheme.ink); Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(SetupTheme.inverseInk) }
                    }.frame(width: 24, height: 24)
                    detailsLayout {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                            Text(plan == .annual ? "Billed once a year" : "Billed every month").font(.footnote).foregroundStyle(SetupTheme.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Text(price.map { "\($0)/\(period)" } ?? "—").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 68)
            }
            .background(SetupTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? SetupTheme.ink : SetupTheme.border, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityIdentifier("setup.plan.\(plan.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func examplePrice(_ plan: OnboardingPlan) -> String? {
        #if DEBUG
        if !billing.isConfigured { return plan == .annual ? "£49.99" : "£12.99" }
        #endif
        return nil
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
        return FooterAction(title: "Continue", enabled: billing.canPurchase) {
            Task {
                _ = await billing.purchase(plan: draft.plan.billingPlan)
                if billing.isEntitled { await completePaidSetup() }
            }
        }
    }

    private func continueWithProvider(_ signIn: () async -> String?) async {
        let source = store
        let submitted = source.setup
        guard let id = await signIn(), let user = auth.user, user.id == id else { return }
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

    private func completeSkippedPaywall() async {
        // Development records always stay local.
        _ = store.finishSetupPreview()
    }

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
            Text(billing.product(for: draft.plan.billingPlan).map { "\($0.priceWithPeriod), renews automatically until cancelled in Settings." } ?? "Renews automatically until cancelled in Settings.")
                .font(.caption).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { paywallLinks }
                VStack(spacing: 0) { paywallLinks }
            }.font(.caption).foregroundStyle(SetupTheme.muted).tint(SetupTheme.muted).frame(minHeight: 32)
            #if DEBUG
            Button("Open design preview") {
                Task { await completeSkippedPaywall() }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(SetupTheme.ink)
            .frame(minHeight: 32)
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
            .disabled(billing.isBusy || auth.isBusy).frame(minHeight: 32).accessibilityIdentifier("setup.restore")
        Button("Your data") { showLocalData = true }.frame(minHeight: 32).accessibilityIdentifier("setup.local-data")
    }
}

// MARK: - Page layouts

/// Title at the top, answers centred in the remaining space. Scrolls only when
/// the content is taller than the screen, e.g. at the largest text sizes.
struct SetupQuestionPage<Content: View>: View {
    var title: String
    var subtitle: String?
    var centered = true
    @ViewBuilder var content: Content
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    SetupHeading(title: title, subtitle: subtitle).padding(.top, 18)
                    if centered { Spacer(minLength: 28) } else { Color.clear.frame(height: 32) }
                    VStack(spacing: 12) { content }
                    Spacer(minLength: 28)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 560, minHeight: proxy.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

struct SetupScrollPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 32)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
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
