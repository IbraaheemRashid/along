import Charts
import SwiftUI

/// Weigh-ins the person recorded, and nothing predicted from them.
struct ProgressWeightView: View {
    var logWeight: () -> Void
    @Environment(JournalStore.self) private var store
    @State private var period: WeightTrend.Period = .quarter
    @State private var editingPlan = false
    @State private var editingWeight: WeightEntry?

    var body: some View {
        let entries = store.journal.weights.sorted { $0.displayDate > $1.displayDate }
        VStack(alignment: .leading, spacing: 16) {
            WeightTrendCard(trend: WeightTrend(entries: store.journal.weights, period: period, ending: store.referenceDate),
                            unit: store.journal.weightUnit, period: $period)
            HStack(spacing: 10) {
                AppCapsuleButton(title: "Log weight", symbol: "plus", primary: true, identifier: "progress.weight.log", action: logWeight)
                if !store.journal.hasSampleData {
                    AppCapsuleButton(title: store.medals.weightGoal?.firstKey(at: 100) != nil ? "Next goal" : "Weight plan", symbol: "flag.fill",
                                     identifier: "progress.weight.plan") { editingPlan = true }
                }
            }
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    AppSectionTitle(title: "Weigh-ins", trailing: "Change")
                    VStack(spacing: 0) {
                        ForEach(Array(entries.prefix(5).enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { Divider().overlay(Daybook.edge) }
                            WeighInRow(entry: entry, previous: entries.dropFirst(index + 1).first, unit: store.journal.weightUnit) { editingWeight = entry }
                        }
                        if entries.count > 5 {
                            Divider().overlay(Daybook.edge)
                            NavigationLink { WeightHistoryView() } label: { SeeAllLabel(title: "See all \(entries.count) weigh-ins") }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityIdentifier("progress.weight.see-all")
                        }
                    }
                    .padding(.horizontal, 16)
                    .daybookCard()
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("progress.weight.entries")
                }
            }
        }
        .sheet(isPresented: $editingPlan) { WeightPlanView() }
        .sheet(item: $editingWeight) { WeightLogSheet(editing: $0) }
    }
}

private struct WeighInRow: View {
    let entry: WeightEntry
    let previous: WeightEntry?
    let unit: WeightUnit
    let edit: () -> Void
    @State private var deleting = false

    private var change: String? {
        guard let previous else { return nil }
        let delta = unit.display(entry.kilograms) - unit.display(previous.kilograms)
        guard abs(delta) >= 0.05 else { return "0.0" }
        // A true minus is as wide as the plus, so the column lines up.
        return delta.formatted(.number.sign(strategy: .always(includingZero: false)).precision(.fractionLength(1))).replacingOccurrences(of: "-", with: "−")
    }

    var body: some View {
        Button(action: edit) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(unit.display(entry.kilograms), format: .number.precision(.fractionLength(1)))
                            .font(.body.weight(.bold)).foregroundStyle(Daybook.ink)
                        Text(unit.rawValue).font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                    }
                    HStack(spacing: 5) {
                        Text(DayIdentity.short(key: entry.dateKey, rawDate: entry.date, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        if entry.fromHealth == true {
                            Image(systemName: "heart.fill").font(.caption2).accessibilityLabel("Imported from Apple Health")
                        }
                    }
                    .font(.footnote).foregroundStyle(Daybook.muted)
                }
                Spacer(minLength: 8)
                if let change {
                    Text(change).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
                        .accessibilityLabel("Change since the weigh-in before, \(change) \(unit.rawValue)")
                }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
            }
            .monospacedDigit()
            .padding(.vertical, 11).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit this weigh-in")
        .accessibilityAction(named: "Delete weigh-in") { deleting = true }
        .accessibilityIdentifier("progress.weight.entry.\(entry.id.uuidString)")
        .contextMenu {
            Button(action: edit) { Label("Edit weigh-in", systemImage: "pencil") }
            Button(role: .destructive) { deleting = true } label: { Label("Delete weigh-in", systemImage: "trash") }
        }
        .modifier(WeighInDeletion(entry: entry, asking: $deleting))
    }
}

/// Asks before deleting, right where the person asked for it.
struct WeighInDeletion: ViewModifier {
    var entry: WeightEntry
    @Binding var asking: Bool
    var deleted: () -> Void = {}
    @Environment(JournalStore.self) private var store

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.warning, trigger: asking) { _, isPresented in isPresented }
            .confirmationDialog("Delete this weigh-in?", isPresented: $asking, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.removeWeight(entry.id)
                    deleted()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(store.journal.weightUnit.weightLabel(entry.kilograms)) on \(entry.shortDate) will be removed from your log.")
            }
    }
}

/// Every weigh-in, grouped by month.
private struct WeightHistoryView: View {
    @Environment(JournalStore.self) private var store
    @State private var query = ""
    @State private var editingWeight: WeightEntry?

    private struct Item: Identifiable {
        let entry: WeightEntry
        let previous: WeightEntry?
        var id: UUID { entry.id }
    }
    private struct Month: Identifiable {
        let id: String
        var items: [Item]
    }

    private var months: [Month] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let unit = store.journal.weightUnit
        let sorted = store.journal.weights.sorted { $0.displayDate > $1.displayDate }
        var months: [Month] = []
        for (index, entry) in sorted.enumerated() {
            let title = DayIdentity.formatted(key: entry.dateKey, rawDate: entry.date, style: .dateTime.month(.wide).year())
            let value = unit.display(entry.kilograms).formatted(.number.precision(.fractionLength(1)))
            guard trimmed.isEmpty || [title, entry.dateText(), value].contains(where: { $0.localizedCaseInsensitiveContains(trimmed) }) else { continue }
            let item = Item(entry: entry, previous: sorted.dropFirst(index + 1).first)
            if months.last?.id == title { months[months.count - 1].items.append(item) }
            else { months.append(Month(id: title, items: [item])) }
        }
        return months
    }

    var body: some View {
        let groups = months
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if groups.isEmpty {
                    Text(query.isEmpty ? "No weigh-ins recorded." : "No matching weigh-ins.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                }
                ForEach(groups) { month in
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: month.id, trailing: "\(month.items.count)")
                        VStack(spacing: 0) {
                            ForEach(Array(month.items.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                WeighInRow(entry: item.entry, previous: item.previous, unit: store.journal.weightUnit) { editingWeight = item.entry }
                            }
                        }
                        .padding(.horizontal, 16)
                        .daybookCard()
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("All weigh-ins")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $query, prompt: "Search date or weight")
        .sheet(item: $editingWeight) { WeightLogSheet(editing: $0) }
    }
}

/// The goal from the person's own plan, and the last milestone they passed.
private struct WeightGoalLine: View {
    let goal: WeightGoalProgress
    let unit: WeightUnit
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @State private var selected: JournalMedal?

    var body: some View {
        let goals = store.medals.items.filter { $0.series == .goal }
        let milestone = goals.last(where: \.earned) ?? goals.first
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 10) {
            if !goal.maintaining {
                MeterBar(fraction: goal.current, color: Daybook.action, height: 10)
                    .accessibilityElement().accessibilityLabel("Progress toward your weight goal")
                    .accessibilityValue("\(Int(goal.current * 100)) percent")
            }
            line {
                Text("Start \(unit.weightLabel(goal.start))").foregroundStyle(Daybook.muted)
                if !size.isAccessibilitySize { Spacer() }
                Text(goal.maintaining ? "Maintain \(unit.weightLabel(goal.target))" : "Goal \(unit.weightLabel(goal.target))")
                    .fontWeight(.bold).foregroundStyle(Daybook.ink)
            }
            .font(.subheadline.weight(.medium)).monospacedDigit()
            if !goal.maintaining, let milestone {
                Button { selected = milestone } label: {
                    HStack(spacing: 10) {
                        MedalArt(medal: milestone, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(milestone.earnedKey == nil ? "First milestone at \(milestone.target)%" : milestone.title)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                            if let key = milestone.earnedKey {
                                Text("Reached \(DayIdentity.formatted(key: key, rawDate: .now))").font(.footnote).foregroundStyle(Daybook.muted)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("progress.weight.milestone")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.weight.goal")
        .sheet(item: $selected) { medal in
            MedalDetail(medal: medal, sample: false)
                .alongSheet(detents: size.isAccessibilitySize ? [.large] : [.medium, .large])
        }
    }
}

private struct WeightTrendCard: View {
    let trend: WeightTrend
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let unit: WeightUnit
    @Binding var period: WeightTrend.Period
    @State private var selectedDate: Date?

    private var selected: WeightTrend.Reading? { selectedDate.flatMap(nearest) }

    private func nearest(to date: Date) -> WeightTrend.Reading? {
        trend.visible.min { abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let latest = trend.readings.last {
                figure(latest)
                if trend.readings.count == 1 {
                    Text("Your trend starts with a second weigh-in.").font(.subheadline).foregroundStyle(Daybook.muted)
                } else {
                    if trend.visible.isEmpty {
                        Text("No weigh-ins in this period.").font(.subheadline).foregroundStyle(Daybook.muted)
                            .frame(maxWidth: .infinity, minHeight: 176)
                            .background(Daybook.well.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        chart
                    }
                    AppSegmentedPicker(options: WeightTrend.Period.allCases.map { option in
                        (value: option, title: option.rawValue, identifier: "progress.weight.range.\(option.rawValue)")
                    }, selection: $period)
                }
                if let goal = store.medals.weightGoal {
                    Divider().overlay(Daybook.edge)
                    WeightGoalLine(goal: goal, unit: unit)
                } else if let plan = store.journal.activePlan, plan.kind == .range {
                    Divider().overlay(Daybook.edge)
                    MaintenanceSummary(plan: plan)
                }
            } else {
                HStack(spacing: 14) {
                    Image(systemName: "scalemass.fill").font(.title3).foregroundStyle(Daybook.cobalt)
                        .iconFrame(48).background(Daybook.tint, in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Log your first weigh-in").font(.headline).foregroundStyle(Daybook.ink)
                        Text("Your chart only ever shows weights you recorded.").font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
        .onChange(of: period) { selectedDate = nil }
    }

    private func figure(_ latest: WeightTrend.Reading) -> some View {
        let reading = selected ?? latest
        let isSelected = selected != nil
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(isSelected ? "Weighed" : "Latest"), \(reading.entry.shortDate)")
                    .font(.footnote.weight(.semibold)).foregroundStyle(isSelected ? Daybook.cobalt : Daybook.muted)
                BigFigure(value: formatted(value(reading)), unit: unit.rawValue, size: 46)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(isSelected ? "progress.weight.selected" : "progress.weight.latest")
            if !isLarge { Spacer(minLength: 0) }
            if trend.readings.count > 1 {
                VStack(alignment: isLarge ? .leading : .trailing, spacing: 1) {
                    Text(changeText).font(.subheadline.weight(.bold)).foregroundStyle(Daybook.ink)
                    Text(changePeriod).font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(isLarge ? .leading : .trailing).padding(.bottom, 6)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("progress.weight.change")
            }
        }
        .monospacedDigit()
        .animation(.snappy(duration: 0.2), value: reading.id)
    }

    private func value(_ reading: WeightTrend.Reading) -> Double { unit.display(reading.entry.kilograms) }
    private func formatted(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    private var changeText: String {
        guard let first = trend.visible.first, let last = trend.visible.last else { return "No weigh-ins" }
        if first.id == last.id { return "1 weigh-in" }
        let delta = value(last) - value(first)
        return abs(delta) < 0.05 ? "No change" : "\(formatted(abs(delta))) \(unit.rawValue) \(delta < 0 ? "lower" : "higher")"
    }

    /// A record younger than the window names its own first day instead.
    private var changePeriod: String {
        guard let first = trend.visible.first, first.id == trend.readings.first?.id else { return period.title }
        return "since \(first.entry.shortDate)"
    }

    private var chart: some View {
        let values = trend.visible.map(value)
        let low = values.min() ?? 0, high = values.max() ?? 0
        let pad = max(unit.display(0.4), (high - low) * 0.18)
        let base = max(0, low - pad)
        let start = trend.domain.lowerBound, end = trend.domain.upperBound
        let longSpan = end.timeIntervalSince(start) > 300 * 86_400
        let style: Date.FormatStyle = longSpan ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.month(.abbreviated).day()
        let ticks = [start, start.addingTimeInterval(end.timeIntervalSince(start) / 2), end]
        // Past a season or so, individual dots merge into a rope, so only the ends keep one.
        let sparse = trend.visible.count <= 24
        return Chart {
            ForEach(trend.visible) { reading in
                if trend.visible.count > 1 {
                    AreaMark(x: .value("Day", reading.day), yStart: .value("Base", base), yEnd: .value("Weight", value(reading)))
                        .foregroundStyle(LinearGradient(colors: [Daybook.action.opacity(0.18), Daybook.action.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                    LineMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                        .foregroundStyle(Daybook.action)
                        .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .accessibilityHidden(true)
                }
            }
            if let selected {
                RuleMark(x: .value("Selected", selected.day)).foregroundStyle(Daybook.muted.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1)).accessibilityHidden(true)
            }
            ForEach(trend.visible) { reading in
                let emphasised = reading.id == selected?.id || (selected == nil && reading.id == trend.visible.last?.id)
                if sparse || emphasised {
                    PointMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                        .symbol {
                            Circle().fill(Daybook.action).frame(width: emphasised ? 12 : 7, height: emphasised ? 12 : 7)
                                .padding(2).background(Daybook.surface, in: Circle())
                        }
                        .accessibilityLabel(reading.entry.dateText())
                        .accessibilityValue("\(formatted(value(reading))) \(unit.rawValue)")
                }
            }
        }
        .chartXScale(domain: trend.domain, range: .plotDimension(startPadding: 8, endPadding: 10))
        .chartYScale(domain: base...(high + pad))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7)).foregroundStyle(Daybook.edge)
                AxisValueLabel().font(.caption.monospacedDigit()).foregroundStyle(Daybook.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: ticks) { tick in
                AxisValueLabel(format: style, anchor: tick.index == 0 ? .topLeading : tick.index == 2 ? .topTrailing : .top)
                    .font(.caption.monospacedDigit()).foregroundStyle(Daybook.muted)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let plot = proxy.plotFrame.map({ geometry[$0] }) {
                    let date = { (x: CGFloat) in proxy.value(atX: x - plot.minX, as: Date.self) }
                    ChartScrubber(moved: { selectedDate = $0.flatMap(date) },
                                  // A second tap on the same weigh-in goes back to the latest.
                                  tapped: { x in selectedDate = date(x).flatMap { nearest(to: $0)?.id == selected?.id ? nil : $0 } })
                }
            }
        }
        // Axis labels share one line under the plot. The figures above them scale in full.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(height: 184)
        .sensoryFeedback(.selection, trigger: selected?.id)
        .accessibilityLabel("Weight chart, \(unit.rawValue)")
        .accessibilityIdentifier("progress.weight.chart")
    }
}

/// Reads a chart under a tap or a sideways drag. `chartXSelection` also claims quick
/// vertical flicks, so a page could not be scrolled from on top of its chart.
private struct ChartScrubber: UIViewRepresentable {
    /// The position under the finger, then nil once it lifts.
    var moved: (CGFloat?) -> Void
    var tapped: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.parent = self }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ChartScrubber
        init(parent: ChartScrubber) { self.parent = parent }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed: parent.moved(recognizer.location(in: recognizer.view).x)
            default: parent.moved(nil)
            }
        }

        @objc func tap(_ recognizer: UITapGestureRecognizer) { parent.tapped(recognizer.location(in: recognizer.view).x) }
    }
}

private struct WeightTrend {
    enum Period: String, CaseIterable {
        case month = "1M", quarter = "3M", half = "6M", all = "All"

        var days: Int? {
            switch self {
            case .month: 30
            case .quarter: 90
            case .half: 182
            case .all: nil
            }
        }
        var title: String {
            switch self {
            case .month: "in 30 days"
            case .quarter: "in 90 days"
            case .half: "in 6 months"
            case .all: "in total"
            }
        }
    }

    struct Reading: Identifiable {
        let entry: WeightEntry
        let day: Date
        var id: UUID { entry.id }
    }

    let readings: [Reading]
    let visible: [Reading]
    let domain: ClosedRange<Date>

    init(entries: [WeightEntry], period: Period, ending: Date, calendar: Calendar = .current) {
        readings = entries.map { entry in
            let date = DayIdentity.displayDate(key: entry.dateKey, rawDate: entry.date, timeZone: calendar.timeZone)
            return Reading(entry: entry, day: calendar.startOfDay(for: date))
        }.sorted { $0.day < $1.day }

        let today = calendar.startOfDay(for: ending)
        let first = readings.first?.day ?? today
        // A record shorter than the window fills the chart instead of hugging its right edge.
        let start = period.days.flatMap { calendar.date(byAdding: .day, value: 1 - $0, to: today) }.map { max($0, min(first, today)) } ?? first
        let end = max(today, readings.last?.day ?? today)
        visible = readings.filter { $0.day >= start }
        // A single observation still needs a nonzero time axis.
        domain = start < end ? start...end : start.addingTimeInterval(-43_200)...end.addingTimeInterval(43_200)
    }
}

// MARK: - Weight entry

/// Log a weigh-in, or correct an existing one.
struct WeightLogSheet: View {
    var editing: WeightEntry? = nil
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @State private var date = Date.now
    @State private var unit: WeightUnit = .kg
    @State private var loaded = false
    @State private var deleting = false
    @State private var saveFeedback = 0
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var figure: CGFloat = 52

    private var placeholder: String {
        let last = store.journal.weights.max { $0.displayDate < $1.displayDate }
        return last.map { unit.display($0.kilograms).formatted(.number.precision(.fractionLength(1))) } ?? "0.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: editing == nil ? "Log weight" : "Edit weigh-in", closeID: "progress.weight.close") { dismiss() }
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            TextField("Weight", text: $text, prompt: Text(placeholder).foregroundStyle(Daybook.muted.opacity(0.45)))
                                .keyboardType(.decimalPad).focused($focused).selectsValueOnFocus()
                                .font(.system(size: figure, weight: .bold)).monospacedDigit().foregroundStyle(Daybook.ink)
                                .multilineTextAlignment(.trailing).fixedSize()
                                .accessibilityIdentifier("progress.weight.value")
                            Text(unit.rawValue).font(.title3.weight(.semibold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle()).onTapGesture { focused = true }
                        AppSegmentedPicker(options: [(WeightUnit.kg, "kg", "progress.weight.unit.kg"), (.lb, "lb", "progress.weight.unit.lb")],
                                           selection: Binding(get: { unit }, set: changeUnit))
                            .frame(maxWidth: 180)
                    }
                    .padding(.vertical, 20).padding(.horizontal, 18).daybookCard()

                    let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout())
                    row {
                        Label("Date", systemImage: "calendar").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                        DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).padding(.horizontal, 18).daybookCard()

                    if dayTaken {
                        Text("You already have a weigh-in on that day. Choose another date, or edit that entry.")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let replaced {
                        Text("One weigh-in is kept per day. Saving replaces \(unit.weightLabel(replaced.kilograms)).")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("progress.weight.replaces")
                    }
                    if let editing {
                        Button("Delete weigh-in", role: .destructive) { deleting = true }
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("progress.weight.delete")
                            .modifier(WeighInDeletion(entry: editing, asking: $deleting) { dismiss() })
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: text.isEmpty ? "Enter your weight" : editing == nil ? "Save weight" : "Save changes",
                               enabled: parsed != nil && !dayTaken,
                               identifier: "progress.weight.save", action: save)
                .alongActionBar()
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        // Editing has one more row, so it opens a little taller.
        .alongSheet(detents: [editing == nil ? .medium : .fraction(0.62), .large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            unit = store.journal.weightUnit
            if let editing {
                text = formatted(editing.kilograms, in: unit)
                date = min(DayIdentity.displayDate(key: editing.dateKey, rawDate: editing.date), .now)
            } else {
                focused = true
            }
        }
    }

    private var parsed: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value.isFinite else { return nil }
        let kg = unit.kilograms(value)
        guard kg > 0 && kg <= 500 else { return nil }
        return value
    }

    private func formatted(_ kilograms: Double, in unit: WeightUnit) -> String {
        unit.display(kilograms).formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }

    private var valueChanged: Bool { editing.map { text != formatted($0.kilograms, in: unit) } ?? !text.isEmpty }
    private var dateChanged: Bool {
        guard loaded, let editing else { return false }
        return DayIdentity.key(for: date) != (editing.dateKey ?? DayIdentity.key(for: editing.date))
    }
    private var hasUnsavedChanges: Bool { loaded && (valueChanged || dateChanged) }

    /// One weigh-in per day: moving an entry must not stack two on a date.
    private var dayTaken: Bool {
        guard dateChanged, let editing, let key = DayIdentity.key(for: date) else { return false }
        return store.journal.weights.contains { $0.id != editing.id && ($0.dateKey ?? DayIdentity.key(for: $0.date)) == key }
    }

    /// What a new weigh-in on this date would take the place of.
    private var replaced: WeightEntry? {
        guard editing == nil, let key = DayIdentity.key(for: date) else { return nil }
        return store.journal.weights.first { ($0.dateKey ?? DayIdentity.key(for: $0.date)) == key }
    }

    /// An untouched prefill follows the unit so it is never reinterpreted.
    private func changeUnit(_ new: WeightUnit) {
        if let editing, !valueChanged { text = formatted(editing.kilograms, in: new) }
        unit = new
    }

    private func save() {
        guard let parsed else { return }
        if let editing {
            guard hasUnsavedChanges else { dismiss(); return }
            if dateChanged {
                guard move(editing, kilograms: valueChanged ? unit.kilograms(parsed) : editing.kilograms) else { return }
            } else {
                guard store.addWeight(value: parsed, unit: unit, date: editing.date, editing: editing.id) else { return }
            }
        } else {
            guard store.addWeight(value: parsed, unit: unit, date: date) else { return }
        }
        saveFeedback += 1
        dismiss()
    }

    /// `addWeight` keeps an existing entry's date, so a date correction is
    /// written in one journal update.
    private func move(_ entry: WeightEntry, kilograms: Double) -> Bool {
        guard let key = DayIdentity.key(for: date), JournalValidation.recordDate(date), JournalValidation.weight(kilograms),
              store.recordEntry({ journal in
                  guard let index = journal.weights.firstIndex(where: { $0.id == entry.id }) else { return }
                  journal.weights[index].date = date
                  journal.weights[index].dateKey = key
                  journal.weights[index].kilograms = kilograms
              }) else { return false }
        store.showToast("Weight record saved")
        return true
    }
}
