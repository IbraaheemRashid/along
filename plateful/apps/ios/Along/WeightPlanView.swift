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

    var body: some View {
        NavigationStack {
            Form {
                if let goal = store.medals.weightGoal, let earned = goal.firstKey(at: 100) {
                    Section {
                        Label("Goal reached · \(DayIdentity.formatted(key: earned, rawDate: .now))", systemImage: "trophy.fill")
                            .font(.headline).foregroundStyle(Daybook.cobalt)
                        Text("\(unit.weightLabel(goal.start)) → \(unit.weightLabel(goal.target))")
                    }
                }
                Section {
                    Picker("Focus", selection: $kind) {
                        ForEach(WeightPlan.Kind.allCases, id: \.self) { option in Text(option.rawValue) }
                    }
                    .accessibilityIdentifier("plan.kind")
                    switch kind {
                    case .target:
                        if let baseline {
                            LabeledContent("Starting weight", value: unit.weightLabel(baseline))
                            field("Your goal", text: $target, id: "plan.target")
                            if !target.isEmpty && !plan.isValid() {
                                Text("This goal is too close to your latest reading or outside the supported range.")
                                    .font(.footnote)
                            }
                        } else { Text("Log a starting weight first.") }
                    case .range:
                        field("Lower end", text: $low, id: "plan.low")
                        field("Upper end", text: $high, id: "plan.high")
                        DatePicker("Since", selection: $date, in: firstDate...Date.now, displayedComponents: .date)
                        if !low.isEmpty && !high.isEmpty && !plan.isValid() {
                            Text("Enter a valid range with the lower number first.").font(.footnote)
                        }
                    case .journal:
                        Text("Keep your history and future weigh-ins without an active target.")
                    }
                } header: { Text("What’s next?") }
                footer: { Text("This changes weight tracking only. Your protocol, reminders and past entries stay as they are.") }
                Section {
                    Button("Start this plan") { confirm = true }
                        .frame(minHeight: 44).disabled(!plan.isValid() || journal.hasSampleData)
                        .accessibilityIdentifier("plan.start")
                }
                if let plans = journal.weightPlans, !plans.isEmpty {
                    Section("Plan history") {
                        ForEach(plans.indices.reversed(), id: \.self) { i in
                            let end = i + 1 < plans.count ? plans[i + 1].startKey : nil
                            history(plans[i], through: end)
                        }
                        if let original = journal.setupProfile, original.hasChosenTarget, original.steps.contains(.target),
                           let start = DayIdentity.key(for: journal.startDate) {
                            history(WeightPlan(startKey: start, kind: .target, baseline: original.weightKg, target: original.targetKg),
                                    through: plans.first?.startKey)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).appBackground().tint(Daybook.cobalt)
            .navigationTitle("Your weight plan").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog("Start this plan?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Save plan") {
                    if store.startPlan(plan) {
                        store.showToast("Weight plan saved")
                        dismiss()
                    }
                }.accessibilityIdentifier("plan.confirm")
            } message: {
                Text("Your previous plan will be in Plan history. Weigh-ins on the start date count in both plans.")
            }
        }
        .alongSheet()
    }

    private func field(_ label: String, text: Binding<String>, id: String) -> some View {
        HStack {
            Text(label)
            TextField("—", text: text).multilineTextAlignment(.trailing)
                .keyboardType(.decimalPad).accessibilityLabel("\(label), \(unit.rawValue)").accessibilityIdentifier(id)
            Text(unit.rawValue).foregroundStyle(Daybook.muted)
        }.frame(minHeight: 44)
    }

    private func history(_ item: WeightPlan, through end: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(DayIdentity.formatted(key: item.startKey, rawDate: .now)) – \(end.map { DayIdentity.formatted(key: $0, rawDate: .now) } ?? "Now")")
                .font(.caption).foregroundStyle(Daybook.muted)
            if let start = item.baseline, let target = item.target {
                Text("\(unit.weightLabel(start)) → \(unit.weightLabel(target))")
                let progress = WeightGoalProgress(start: start, target: target, readings: journal.readings(since: item.startKey, through: end))
                ForEach([25, 50, 100], id: \.self) { percent in
                    if let key = progress.firstKey(at: percent) {
                        Label("\(percent)% · \(DayIdentity.formatted(key: key, rawDate: .now))", systemImage: "medal.fill")
                            .font(.footnote).foregroundStyle(Daybook.cobalt)
                    }
                }
            } else if let a = item.lower, let b = item.upper {
                Text("Maintain · \(unit.weightLabel(a)) – \(unit.weightLabel(b))")
            } else { Text("Just track") }
        }
    }
}

struct MaintenanceSummary: View {
    let plan: WeightPlan
    @Environment(JournalStore.self) private var store
    var body: some View {
        if let low = plan.lower, let high = plan.upper {
            let journal = store.journal
            let unit = journal.weightUnit
            let entries = journal.readings(since: plan.startKey)
            let inside = entries.filter { (low...high).contains($0.kilograms) }.count
            VStack(alignment: .leading, spacing: 5) {
                Text("Your range · \(unit.weightLabel(low)) – \(unit.weightLabel(high))")
                    .font(.subheadline.bold()).foregroundStyle(Daybook.cobalt)
                Text(entries.isEmpty ? "No weigh-ins in this period." : "\(inside) of \(entries.count) \(entries.count == 1 ? "weigh-in" : "weigh-ins") in range")
                    .font(.subheadline)
                Text("Since \(DayIdentity.formatted(key: plan.startKey, rawDate: .now))")
                    .font(.caption).foregroundStyle(Daybook.muted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.range")
        }
    }
}
