import SwiftUI

extension WeightUnit {
    func weightLabel(_ kg: Double) -> String {
        "\(display(kg).formatted(.number.precision(.fractionLength(1)))) \(rawValue)"
    }
}

struct WeightPlanView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = WeightPlan.Kind.range
    @State private var date = Date.now
    @State private var target = ""
    @State private var low = ""
    @State private var high = ""
    @State private var confirm = false
    @State private var loaded = false
    private var unit: WeightUnit { store.journal.weightUnit }
    private var key: String { DayIdentity.key(for: date) ?? store.todayKey }
    private var journal: Journal { store.journal }
    private var firstDate: Date {
        guard let last = journal.weightPlans?.last else {
            if let setup = journal.setupProfile, setup.hasChosenTarget, setup.steps.contains(.target) {
                return min(journal.startDate, .now)
            }
            return min(journal.startDate, journal.weights.map(\.displayDate).min() ?? .now, .now)
        }
        return min(.now, DayIdentity.date(for: last.startKey) ?? .now)
    }
    private var baseline: Double? {
        journal.weights.filter { !$0.isSample }.max(by: { $0.displayDate < $1.displayDate })?.kilograms
    }
    private func kg(_ text: String) -> Double? {
        guard let n = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), n.isFinite else { return nil }
        return unit.kilograms(n)
    }
    private var plan: WeightPlan {
        switch kind {
        case .target: WeightPlan(startKey: store.todayKey, kind: .target, baseline: baseline, target: kg(target))
        case .range: WeightPlan(startKey: key, kind: .range, lower: kg(low), upper: kg(high))
        case .journal: WeightPlan(startKey: store.todayKey, kind: .journal)
        }
    }

    private var problem: String? {
        switch kind {
        case .target: !target.isEmpty && !plan.isValid() ? "That’s too close to your latest reading, or outside the supported range." : nil
        case .range: !low.isEmpty && !high.isEmpty && !plan.isValid() ? "Put the lower number first." : nil
        case .journal: nil
        }
    }
    /// Named on the button until it's filled in, so a grey button always says why.
    private var missing: String? {
        switch kind {
        case .target: baseline == nil ? "Log a weigh-in first" : target.isEmpty ? "Enter your goal" : nil
        case .range: low.isEmpty || high.isEmpty ? "Enter both ends" : nil
        case .journal: nil
        }
    }
    private var hasDraft: Bool { !target.isEmpty || !low.isEmpty || !high.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Your weight plan", closeTitle: hasDraft ? "Cancel" : "Close", closeID: "plan.close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let goal = store.medals.weightGoal, let earned = goal.firstKey(at: 100) { reached(goal, on: earned) }
                    VStack(alignment: .leading, spacing: 12) {
                        AppSectionTitle(title: "What’s next?")
                        AppSegmentedPicker(options: WeightPlan.Kind.allCases.map { ($0, $0.rawValue, "plan.kind.\($0)") }, selection: $kind)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("plan.kind")
                        details
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
                                .font(.footnote.weight(.medium)).foregroundStyle(Daybook.caution).fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 6)
                        }
                    }
                    if let plans = journal.weightPlans, !plans.isEmpty { earlier(plans) }
                }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: missing ?? "Start this plan", enabled: plan.isValid() && !journal.hasSampleData, identifier: "plan.start") { confirm = true }
                .confirmationDialog("Start this plan?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Save plan") {
                        if store.startPlan(plan) {
                            store.showToast("Weight plan saved")
                            dismiss()
                        }
                    }.accessibilityIdentifier("plan.confirm")
                } message: {
                    Text("Your current plan ends and stays in your history. Weigh-ins on the start date count in both.")
                }
                .alongActionBar()
        }
        .appBackground().tint(Daybook.cobalt)
        .interactiveDismissDisabled(hasDraft)
        .onAppear {
            // Staying in a range is the likely next step only once a goal has been reached.
            guard !loaded else { return }
            loaded = true
            if baseline != nil, store.medals.weightGoal?.firstKey(at: 100) == nil { kind = .target }
        }
        .alongSheet()
    }

    private func reached(_ goal: WeightGoalProgress, on key: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill").font(.title).foregroundStyle(Daybook.leaf).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Goal reached").font(.headline).foregroundStyle(Daybook.ink)
                Text("\(unit.weightLabel(goal.start)) to \(unit.weightLabel(goal.target)), \(DayIdentity.formatted(key: key, rawDate: .now))")
                    .font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .daybookCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var details: some View {
        switch kind {
        case .target:
            if let baseline {
                FormCard {
                    FactLine(title: "Starting from", value: unit.weightLabel(baseline), first: true)
                    FormLine(title: "Your goal") {
                        FormNumberField(title: "Your goal", text: $target, suffix: unit.rawValue, identifier: "plan.target")
                    }
                }
                note("Set a goal only if it helps you. Along never suggests one.")
            } else {
                note("Log a weigh-in first, so the plan has somewhere to start.")
            }
        case .range:
            FormCard {
                FormLine(title: "Lower end", first: true) {
                    FormNumberField(title: "Lower end", text: $low, suffix: unit.rawValue, identifier: "plan.low")
                }
                FormLine(title: "Upper end") {
                    FormNumberField(title: "Upper end", text: $high, suffix: unit.rawValue, identifier: "plan.high")
                }
                FormLine(title: "Since") {
                    DatePicker("Since", selection: $date, in: firstDate...Date.now, displayedComponents: .date).labelsHidden().fixedSize()
                }
            }
            note("See your weigh-ins against a range you’d like to stay in.")
        case .journal:
            note("Keep logging with no goal or range. Your earlier weigh-ins stay where they are.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
    }

    private func earlier(_ plans: [WeightPlan]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Your plans so far")
            FormCard {
                ForEach(Array(plans.indices.reversed()), id: \.self) { i in
                    if i != plans.indices.last { Divider().overlay(Daybook.edge) }
                    history(plans[i], through: i + 1 < plans.count ? plans[i + 1].startKey : nil)
                }
                if let original = journal.setupProfile, original.hasChosenTarget, original.steps.contains(.target),
                   let start = DayIdentity.key(for: journal.startDate) {
                    Divider().overlay(Daybook.edge)
                    history(WeightPlan(startKey: start, kind: .target, baseline: original.weightKg, target: original.targetKg),
                            through: plans.first?.startKey)
                }
            }
        }
    }

    private func history(_ item: WeightPlan, through end: String?) -> some View {
        let from = DayIdentity.formatted(key: item.startKey, rawDate: .now)
        return VStack(alignment: .leading, spacing: 5) {
            Group {
                if let start = item.baseline, let target = item.target { Text("\(unit.weightLabel(start)) to \(unit.weightLabel(target))") }
                else if let a = item.lower, let b = item.upper { Text("Between \(unit.weightLabel(a)) and \(unit.weightLabel(b))") }
                else { Text("Just tracking") }
            }
            .font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
            Text(end.map { $0 == item.startKey ? from : "\(from) to \(DayIdentity.formatted(key: $0, rawDate: .now))" } ?? "Current, since \(from)")
                .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
            if let start = item.baseline, let target = item.target {
                let progress = WeightGoalProgress(start: start, target: target, readings: journal.readings(since: item.startKey, through: end))
                ForEach([25, 50, 100], id: \.self) { percent in
                    if let key = progress.firstKey(at: percent) {
                        Label("\(percent)% on \(DayIdentity.formatted(key: key, rawDate: .now))", systemImage: "checkmark.circle.fill").labelStyle(TightLabelStyle())
                            .font(.footnote.weight(.medium)).foregroundStyle(Daybook.leaf)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// How the weigh-ins since a range began sit against it. Counts only; never a verdict.
struct MaintenanceSummary: View {
    let plan: WeightPlan
    @Environment(JournalStore.self) private var store

    var body: some View {
        if let low = plan.lower, let high = plan.upper {
            let journal = store.journal
            let unit = journal.weightUnit
            let entries = journal.readings(since: plan.startKey)
            let inside = entries.filter { (low...high).contains($0.kilograms) }.count
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Your range").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                        Spacer(minLength: 8)
                        range(low, high, unit)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your range").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                        range(low, high, unit)
                    }
                }
                Text(entries.isEmpty ? "No weigh-ins since \(DayIdentity.formatted(key: plan.startKey, rawDate: .now))"
                     : "\(inside) of \(entries.count) \(entries.count == 1 ? "weigh-in" : "weigh-ins") in range since \(DayIdentity.formatted(key: plan.startKey, rawDate: .now))")
                    .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.range")
        }
    }

    private func range(_ low: Double, _ high: Double, _ unit: WeightUnit) -> some View {
        Text("\(unit.weightLabel(low)) – \(unit.weightLabel(high))")
            .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.cobalt)
    }
}
