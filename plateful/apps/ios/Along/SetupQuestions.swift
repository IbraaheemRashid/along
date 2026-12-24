import SwiftUI

// One question to a page. Each reads and writes the saved setup draft, so an
// answer survives a relaunch the moment it is tapped.

struct SetupExperiencePage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "Where are you with peptides?", subtitle: "Choose the stage that fits you best.") {
            ForEach(PeptideExperience.allCases) { option in
                SetupOptionRow(title: option.title, detail: option.detail, symbol: option.symbol,
                               selected: store.setup.experience == option, identifier: "setup.experience.\(option.rawValue)") {
                    store.setup.experience = option
                }
            }
        }
    }
}

struct SetupGoalsPage: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: SetupSpacing.row), count: typeSize.isAccessibilitySize ? 1 : 2)
        SetupQuestionPage(title: "What are your peptides for?", subtitle: "Choose all that apply.") {
            LazyVGrid(columns: columns, spacing: SetupSpacing.row) {
                ForEach(SetupGoal.allCases) { goal in
                    SetupOptionTile(title: goal.title, symbol: goal.symbol, selected: store.setup.goals.contains(goal),
                                    identifier: "setup.goal.\(goal.rawValue)") {
                        store.setup.goals.formSymmetricDifference([goal])
                    }
                }
            }
        }
    }
}

struct SetupFocusPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "What would progress feel like day to day?",
                          subtitle: store.setup.tracksWeightGoal ? "Pick one thing you’d like to notice beyond the scale." : "Pick a moment you’d like to make room for.") {
            ForEach(SetupFocus.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.title, symbol: option.symbol, selected: store.setup.focus == option,
                               identifier: "setup.focus.\(option.rawValue)") {
                    store.setup.focus = store.setup.focus == option ? nil : option
                    store.setup.includeReflection = false
                }
            }
        }
    }
}

struct SetupObstaclesPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "What would you like help with?", subtitle: "Choose any that apply, or skip this step.") {
            ForEach(SetupObstacle.allCases) { obstacle in
                SetupOptionRow(title: obstacle.title, symbol: obstacle.symbol, selected: store.setup.obstacles.contains(obstacle), multiple: true,
                               identifier: "setup.obstacle.\(obstacle.rawValue)") {
                    store.setup.obstacles.formSymmetricDifference([obstacle])
                }
            }
        }
    }
}

struct SetupShowcasePage: View {
    var body: some View {
        SetupQuestionPage(title: "This is how you log a dose", subtitle: "One tap saves the time. Try it.") {
            SetupTryCard()
        }
    }
}

struct SetupHorizonPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "Six months from now, what would you like to look back on?",
                          subtitle: "We’ll open Progress there first.") {
            ForEach(SetupHorizon.allCases, id: \.rawValue) { option in
                SetupOptionRow(title: option.title, symbol: option.symbol, selected: store.setup.horizon == option,
                               identifier: "setup.horizon.\(option.rawValue)") {
                    store.setup.horizon = store.setup.horizon == option ? nil : option
                }
            }
        }
    }
}

struct SetupFrequencyPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        let draft = store.setup
        SetupQuestionPage(title: draft.quickSetup ? "What’s your schedule?" : draft.experience == .planning ? "How often will you dose?" : "How often do you dose?",
                          subtitle: draft.quickSetup ? draft.compounds.joined(separator: " · ") : "Choose the frequency in your own protocol, or set it later.") {
            ForEach(DoseFrequency.allCases) { option in
                SetupOptionRow(title: option.title, detail: option.detail, symbol: option.symbol, selected: draft.frequency == option,
                               identifier: "setup.frequency.\(option.rawValue)") {
                    if store.setup.frequency != option { store.setup.sharedWeekdays = [] }
                    store.setup.frequency = option
                }
            }
        }
    }
}

// MARK: - Birthday

/// The date lives only on this page. Setup saves the confirmation, never the birthday.
struct SetupBirthdayPage: View {
    @Environment(JournalStore.self) private var store
    @Binding var birthday: Date?

    var body: some View {
        SetupScrollPage {
            SetupHeading(title: "When’s your birthday?", subtitle: "Along is for adults 18 and older.")
            FormCard {
                FormLine(title: "Birthday", first: true) {
                    Text(birthday?.formatted(date: .long, time: .omitted) ?? "Scroll to choose")
                        .font(.body.weight(.semibold)).foregroundStyle(birthday == nil ? Daybook.muted : Daybook.ink)
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("setup.birthday.value")
                }
                Divider().overlay(Daybook.edge)
                DatePicker("Birthday", selection: Binding(get: { birthday ?? Self.start }, set: { birthday = $0 }),
                           in: Self.range, displayedComponents: .date)
                    .wheelInCard()
                    .accessibilityIdentifier("setup.birthday")
            }
            .padding(.top, SetupSpacing.section)
            Group {
                if let birthday, SetupDraft.adultAge(for: birthday) == nil {
                    Label("You need to be 18 or older to use Along.", systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(Daybook.caution)
                        .accessibilityIdentifier("setup.birthday.ineligible")
                } else {
                    Label("We check your age once, then discard the date.", systemImage: "lock.fill")
                        .foregroundStyle(Daybook.muted)
                }
            }
            .font(.footnote.weight(.medium)).labelStyle(TightLabelStyle())
            .frame(maxWidth: .infinity).padding(.top, 16)
        }
        .onAppear { if birthday == nil { birthday = store.setup.birthDate } }
        .onDisappear { birthday = nil }
    }

    /// Where the wheel opens. Nothing is chosen until it moves, so nobody
    /// continues on a date they didn't pick.
    private static var start: Date { Calendar.current.date(byAdding: .year, value: -35, to: .now) ?? .now }
    private static var range: ClosedRange<Date> {
        (Calendar.current.date(byAdding: .year, value: -110, to: .now) ?? .distantPast)...Date.now
    }
}

struct SetupAgeConfirmation: View {
    let years: Int
    let cancel: () -> Void
    let confirm: () -> Void
    @State private var height: CGFloat = 296

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                SheetCloseButton(identifier: "setup.age.close", action: cancel)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Text("Are you \(years) years old?")
                    .font(.title2.bold()).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("setup.age.question")
                Text("Please confirm your age to continue using Along.")
                    .font(.body).foregroundStyle(Daybook.muted)
                    .padding(.bottom, 14)
                SetupPrimaryButton(title: "Yes, I confirm", identifier: "setup.age.confirm", action: confirm)
                SetupTextButton(title: "No, change my birthday", identifier: "setup.age.edit", action: cancel)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .alongSheet(detents: [.height(height)])
    }
}

// MARK: - Weight

struct SetupWeightPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "What’s your current weight?", subtitle: "We’ll save this as your first weigh-in.") {
            SetupWeightCard(path: \.weightKg, title: "Current weight", showsUnits: true)
        }
    }
}

struct SetupTargetPage: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        SetupQuestionPage(title: "What’s your goal weight?", subtitle: "You can change this at any time.") {
            SetupWeightCard(path: \.targetKg, title: "Goal weight", anchor: store.setup.weightKg)
        }
    }
}

/// A number, a ruler to drag and half-unit steps either side. Tapping the number types it.
private struct SetupWeightCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 54
    let path: WritableKeyPath<SetupDraft, Double>
    let title: String
    /// The weight the ruler measures from.
    var anchor: Double?
    var showsUnits = false
    @State private var typing = false
    /// Rebuilds the ruler after a step or a typed change so it shows the new value.
    @State private var revision = 0

    private var draft: SetupDraft { store.setup }
    private var unit: WeightUnit { draft.weightUnit }
    private var shown: Double { unit.display(draft[keyPath: path]) }

    var body: some View {
        VStack(spacing: 18) {
            if showsUnits {
                SetupUnitToggle(left: "kg", right: "lb", isRight: Binding(get: { !store.setup.usesMetric }, set: { store.setup.usesMetric = !$0 }))
                    .frame(maxWidth: 220)
            }
            HStack(spacing: 6) {
                step("Decrease by 0.5 \(unit.rawValue)", symbol: "minus", identifier: "setup.weight.minus") { set(shown - 0.5) }
                Button { typing = true } label: { readout }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("\(title), \(draft.formattedWeight(draft[keyPath: path]))")
                    .accessibilityHint("Type a number")
                    .accessibilityIdentifier("setup.weight.type")
                step("Increase by 0.5 \(unit.rawValue)", symbol: "plus", identifier: "setup.weight.plus") { set(shown + 0.5) }
            }
            .padding(.horizontal, 14)
            ruler
            Text(caption).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.muted)
                .multilineTextAlignment(.center).contentTransition(.numericText())
                .padding(.horizontal, 16)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
        .daybookCard()
        .sheet(isPresented: $typing) {
            SetupWeightEntrySheet(title: title, unit: unit, current: shown, save: set)
        }
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(shown.formatted(.number.precision(.fractionLength(1))))
                .font(.system(size: numberSize, weight: .bold)).tracking(-1).monospacedDigit()
                .contentTransition(.numericText(value: shown))
            Text(unit.rawValue).font(.title2.weight(.semibold)).foregroundStyle(Daybook.muted)
        }
        .foregroundStyle(Daybook.ink)
        .lineLimit(1).minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity, minHeight: 60)
        .contentShape(Rectangle())
    }

    /// Arithmetic on their own two numbers, never a suggestion.
    private var caption: String {
        guard anchor != nil else { return "Drag the ruler, or tap the number to type it" }
        switch draft.targetChange {
        case let change where abs(change) < 0.5: return "Stay around \(draft.formattedWeight(draft.weightKg))"
        case ..<0: return "\(draft.formattedChange) below today’s \(draft.formattedWeight(draft.weightKg))"
        default: return "\(draft.formattedChange) above today’s \(draft.formattedWeight(draft.weightKg))"
        }
    }

    private func step(_ label: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).labelStyle(.iconOnly).font(.body.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Daybook.ink)
                .frame(width: 44, height: 44).background(Daybook.well, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }

    private var ruler: some View {
        SetupRuler(value: Binding(get: { shown }, set: { store.setup[keyPath: path] = kilograms($0) }),
                   range: unit == .kg ? SetupDraft.weightRange : 66.0...550.0, step: unit == .kg ? 0.1 : 0.5,
                   anchor: anchor.map(unit.display), accessibilityLabel: title, unit: unit.rawValue)
            .id("\(unit.rawValue).\(revision)")
            .accessibilityIdentifier("setup.ruler")
    }

    private func kilograms(_ display: Double) -> Double {
        let bounded = min(SetupDraft.weightRange.upperBound, max(SetupDraft.weightRange.lowerBound, unit.kilograms(display)))
        return (bounded * 100).rounded() / 100
    }

    /// `value` is in the person's display unit.
    private func set(_ value: Double) {
        store.setup[keyPath: path] = kilograms((value * 10).rounded() / 10)
        revision += 1
    }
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
        VStack(spacing: 0) {
            AlongSheetHeader(title: title, closeTitle: "Cancel", closeID: "setup.weight.cancel") { dismiss() }
            ScrollView {
                VStack(spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        TextField(current.formatted(.number.precision(.fractionLength(1))), text: $text)
                            .keyboardType(.decimalPad).focused($focused)
                            .font(.system(.largeTitle, weight: .bold)).monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("\(title) in \(unit.rawValue)")
                            .accessibilityIdentifier("setup.weight.field")
                        Text(unit.rawValue).font(.title2.weight(.semibold)).foregroundStyle(Daybook.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(18).daybookCard()
                    Text("Enter \(range.lowerBound.formatted()) to \(range.upperBound.formatted()) \(unit.rawValue).")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
        }
        .background(Daybook.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: "Save", enabled: value != nil, identifier: "setup.weight.save") {
                guard let value else { return }
                save(value)
                dismiss()
            }
            .alongActionBar()
        }
        .alongSheet(detents: [.medium, .large])
        .onAppear { focused = true }
    }
}
