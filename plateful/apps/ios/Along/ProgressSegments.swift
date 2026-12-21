import Charts
import SwiftUI

// MARK: - Weight

struct ProgressWeightView: View {
    var logWeight: () -> Void
    @Environment(JournalStore.self) private var store
    @State private var period: WeightTrend.Period = .month
    @State private var editingPlan = false
    @State private var editingWeight: WeightEntry?
    @State private var pendingDelete: WeightEntry?

    var body: some View {
        let trend = WeightTrend(entries: store.journal.weights, period: period, ending: store.referenceDate)
        let unit = store.journal.weightUnit
        let recent = store.journal.weights.sorted { $0.displayDate > $1.displayDate }
        VStack(alignment: .leading, spacing: 18) {
            WeightTrendCard(trend: trend, unit: unit, period: $period)
            SetupPrimaryButton(title: "Log weight", symbol: "plus", identifier: "progress.weight.log", action: logWeight)
            if !store.journal.hasSampleData {
                Button { editingPlan = true } label: {
                    Label(store.medals.weightGoal?.firstKey(at: 100) != nil ? "Review your next goal" : "Manage weight plan", systemImage: "flag")
                        .frame(maxWidth: .infinity, minHeight: 46).font(.subheadline.bold())
                        .foregroundStyle(Daybook.cobalt).daybookCard(fill: Daybook.sage, raised: false)
                }
                .accessibilityIdentifier("progress.weight.plan")
                .sheet(isPresented: $editingPlan) { WeightPlanView() }
            }
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    AppSectionTitle(title: "Recent weigh-ins",
                                    trailing: recent.count > 5 ? nil : "\(recent.count) \(recent.count == 1 ? "entry" : "entries")")
                    VStack(spacing: 0) {
                        ForEach(Array(recent.prefix(5).enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { Divider().overlay(Daybook.edge) }
                            WeighInRow(entry: entry, unit: unit,
                                       edit: { editingWeight = entry },
                                       delete: { pendingDelete = entry })
                        }
                        if recent.count > 5 {
                            Divider().overlay(Daybook.edge)
                            NavigationLink {
                                WeightHistoryView()
                            } label: {
                                HStack {
                                    Text("See all \(recent.count) weigh-ins")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .accessibilityHidden(true)
                                }
                                .foregroundStyle(Daybook.cobalt)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(SetupPressStyle())
                            .accessibilityIdentifier("progress.weight.see-all")
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 2)
                    .daybookCard(radius: 22)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("progress.weight.entries")
                }
            }
        }
        .sheet(item: $editingWeight) { WeightLogSheet(editing: $0) }
        .modifier(WeighInDeletion(pending: $pendingDelete))
    }
}

private struct WeighInRow: View {
    let entry: WeightEntry
    let unit: WeightUnit
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: edit) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if entry.fromHealth == true {
                        Image(systemName: "heart.fill").foregroundStyle(Daybook.cobalt)
                            .accessibilityLabel("Imported from Apple Health")
                    }
                    Text(entry.dateText())
                        .font(.subheadline)
                        .foregroundStyle(Daybook.muted)
                        .monospacedDigit()
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(unit.display(entry.kilograms), format: .number.precision(.fractionLength(1)))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Daybook.ink)
                            .monospacedDigit()
                        Text(unit.rawValue)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityHint("Edit this weigh-in")
            .accessibilityIdentifier("progress.weight.entry.\(entry.id.uuidString)")

            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Delete weigh-in from \(entry.dateText())")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button(action: edit) { Label("Edit weigh-in", systemImage: "pencil") }
            Button(role: .destructive, action: delete) { Label("Delete weigh-in", systemImage: "trash") }
        }
    }
}

private struct WeighInDeletion: ViewModifier {
    @Binding var pending: WeightEntry?
    @Environment(JournalStore.self) private var store

    func body(content: Content) -> some View {
        let unit = store.journal.weightUnit
        content
            .sensoryFeedback(.warning, trigger: pending != nil) { _, isPresented in isPresented }
            .confirmationDialog(
                "Delete this weigh-in?",
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let entry = pending { store.removeWeight(entry.id) }
                    pending = nil
                }
                Button("Cancel", role: .cancel) { pending = nil }
            } message: {
                if let entry = pending {
                    Text("\(entry.dateText()) · \(unit.display(entry.kilograms).formatted(.number.precision(.fractionLength(1)))) \(unit.rawValue) will be removed from your log.")
                }
            }
    }
}

/// Every weigh-in, grouped by month.
private struct WeightHistoryView: View {
    @Environment(JournalStore.self) private var store
    @State private var query = ""
    @State private var editingWeight: WeightEntry?
    @State private var pendingDelete: WeightEntry?

    private struct Month: Identifiable {
        let id: String
        let title: String
        var entries: [WeightEntry]
    }

    private var months: [Month] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let unit = store.journal.weightUnit
        let sorted = store.journal.weights.sorted {
            DayIdentity.displayDate(key: $0.dateKey, rawDate: $0.date) > DayIdentity.displayDate(key: $1.dateKey, rawDate: $1.date)
        }
        var months: [Month] = []
        for entry in sorted {
            let title = DayIdentity.formatted(key: entry.dateKey, rawDate: entry.date, style: .dateTime.month(.wide).year())
            let value = unit.display(entry.kilograms).formatted(.number.precision(.fractionLength(1)))
            guard trimmed.isEmpty || [title, entry.dateText(), value].contains(where: { $0.localizedCaseInsensitiveContains(trimmed) }) else { continue }
            if months.last?.title == title {
                months[months.count - 1].entries.append(entry)
            } else {
                months.append(Month(id: title, title: title, entries: [entry]))
            }
        }
        return months
    }

    var body: some View {
        let groups = months
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if groups.isEmpty {
                    AppCard(padding: 20) {
                        Text(query.isEmpty ? "No weigh-ins recorded." : "No matching weigh-ins.")
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                    }
                }
                ForEach(groups) { month in
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: month.title)
                        VStack(spacing: 0) {
                            ForEach(Array(month.entries.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                WeighInRow(entry: entry, unit: store.journal.weightUnit,
                                           edit: { editingWeight = entry },
                                           delete: { pendingDelete = entry })
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 4)
                        .daybookCard(radius: 22)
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
        .modifier(WeighInDeletion(pending: $pendingDelete))
    }
}

private struct WeightGoalLine: View {
    let goal: WeightGoalProgress
    let unit: WeightUnit
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @State private var selected: JournalMedal?

    private func weight(_ kg: Double) -> String {
        "\(unit.display(kg).formatted(.number.precision(.fractionLength(1)))) \(unit.rawValue)"
    }

    var body: some View {
        let goals = store.medals.items.filter { $0.series == .goal }
        let milestone = goals.last(where: \.earned) ?? goals.first
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 6) {
            line {
                Text("Start \(weight(goal.start))")
                if !size.isAccessibilitySize { Spacer() }
                Text(goal.maintaining ? "Maintain \(weight(goal.target))" : "Goal \(weight(goal.target))")
                    .fontWeight(.bold)
            }
            .font(.subheadline).monospacedDigit()
            .foregroundStyle(Daybook.ink)
            if !goal.maintaining {
                ProgressView(value: goal.current)
                    .tint(Daybook.cobalt)
                    .accessibilityLabel("Progress toward your weight goal")
                if let milestone {
                    Button { selected = milestone } label: {
                        HStack(spacing: 8) {
                            MedalArt(medal: milestone, size: 36)
                            if let key = milestone.earnedKey {
                                Text(milestone.title).font(.subheadline.bold())
                                Spacer(minLength: 0)
                                Text(DayIdentity.formatted(key: key, rawDate: .now)).font(.caption)
                            } else {
                                Text("First milestone at \(milestone.target)% of your goal")
                                    .font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .frame(minHeight: 44)
                        .foregroundStyle(Daybook.cobalt)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("progress.weight.milestone")
                }
            }
        }
        .padding(.vertical, 4)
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
    let unit: WeightUnit
    @Binding var period: WeightTrend.Period
    @State private var selectedDate: Date?
    @ScaledMetric(relativeTo: .largeTitle) private var headlineFigure: CGFloat = 38

    private var selected: WeightTrend.Reading? {
        guard let selectedDate else { return nil }
        return trend.visible.min { abs($0.day.timeIntervalSince(selectedDate)) < abs($1.day.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        let starting = trend.readings.count == 1 && store.medals.weightGoal != nil
        let selection = starting ? nil : selected
        AppCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Text(starting ? "Your weight goal" : "Weight trend")
                    .font(.system(.headline, weight: .semibold))
                    .foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)

                if !trend.readings.isEmpty && !starting {
                    AppSegmentedPicker(options: WeightTrend.Period.allCases.map { option in
                        (value: option, title: option.rawValue, identifier: "progress.weight.range.\(option.rawValue)")
                    }, selection: $period)
                }

                if let reading = selection ?? trend.readings.last {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(selection == nil ? "Latest" : "Selected")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selection == nil ? Daybook.muted : Daybook.cobalt)
                            Text("·")
                                .font(.caption)
                                .foregroundStyle(Daybook.muted)
                            Text(reading.entry.dateText())
                                .font(.caption)
                                .foregroundStyle(Daybook.muted)
                                .monospacedDigit()
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(formatted(value(reading)))
                                .font(.system(size: headlineFigure, weight: .bold))
                                .tracking(-0.6)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(Daybook.ink)
                            Text(unit.rawValue)
                                .font(.headline.weight(.medium))
                                .foregroundStyle(Daybook.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(selection == nil ? "progress.weight.latest" : "progress.weight.selected")

                    if selection == nil, let goal = store.medals.weightGoal {
                        WeightGoalLine(goal: goal, unit: unit)
                    } else if selection == nil, let plan = store.journal.activePlan, plan.kind == .range {
                        MaintenanceSummary(plan: plan)
                    }

                    if starting {
                        Text("Your trend will appear after a second weigh-in.")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if trend.visible.isEmpty {
                        Text("No weigh-ins recorded in this period.")
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Daybook.sage.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        chart(selection: selection)
                            .chartXSelection(value: $selectedDate)
                            .sensoryFeedback(.selection, trigger: selection?.id)
                            .accessibilityLabel("Weight chart, \(unit.rawValue)")
                            .accessibilityIdentifier("progress.weight.chart")
                    }

                    if !starting {
                        Text(caption)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                            .monospacedDigit()
                            .accessibilityIdentifier("progress.weight.change")
                    }
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        SetupIconTile(icon: .symbol("scalemass"), size: 38)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Log your first weigh-in to start your chart.")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Daybook.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Recorded weigh-ins only — no predictions.")
                                .font(.footnote)
                                .foregroundStyle(Daybook.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .foregroundStyle(Daybook.ink)
        }
        .onChange(of: period) { selectedDate = nil }
    }

    private func value(_ reading: WeightTrend.Reading) -> Double { unit.display(reading.entry.kilograms) }
    private func formatted(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    private var caption: String {
        guard let first = trend.visible.first, let last = trend.visible.last else { return period.title }
        if first.id == last.id { return "\(period.title) · 1 weigh-in" }
        let delta = value(last) - value(first)
        let change = formatted(abs(delta)) == formatted(0) ? "No change" : "\(formatted(abs(delta))) \(unit.rawValue) \(delta < 0 ? "lower" : "higher")"
        return "\(period.title) · \(change)"
    }

    private func chart(selection: WeightTrend.Reading?) -> some View {
        let values = trend.visible.map(value)
        let minimum = values.min() ?? 0, maximum = values.max() ?? 0
        let padding = max(unit.display(0.5), (maximum - minimum) * 0.16)
        let base = max(0, minimum - padding)
        let start = trend.domain.lowerBound, end = trend.domain.upperBound
        let longSpan = end.timeIntervalSince(start) > 365 * 86_400
        let dateStyle: Date.FormatStyle = longSpan ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.month(.abbreviated).day()
        let ticks = period == .all && trend.visible.count == 1 ? [trend.visible[0].day] : [start, end]
        return Chart {
            ForEach(trend.visible) { reading in
                if trend.visible.count > 1 {
                    AreaMark(x: .value("Day", reading.day), yStart: .value("Base", base), yEnd: .value("Weight", value(reading)))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Daybook.cobalt.opacity(0.16), Daybook.sage.opacity(0.32), Daybook.cobalt.opacity(0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .accessibilityHidden(true)
                    LineMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                        .foregroundStyle(Daybook.cobalt)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .accessibilityHidden(true)
                }
                PointMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                    .foregroundStyle(Daybook.cobalt)
                    .symbolSize(reading.id == selection?.id ? 88 : 38)
                    .accessibilityLabel(reading.entry.dateText())
                    .accessibilityValue("\(formatted(value(reading))) \(unit.rawValue)")
            }
            if let selection {
                RuleMark(x: .value("Selected", selection.day))
                    .foregroundStyle(Daybook.cobalt.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: trend.domain, range: .plotDimension(startPadding: 6, endPadding: 6))
        .chartYScale(domain: base...(maximum + padding))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
                    .foregroundStyle(Daybook.edge)
                AxisValueLabel()
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Daybook.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: ticks) { tick in
                AxisValueLabel(format: dateStyle, anchor: ticks.count == 1 ? .top : (tick.index == 0 ? .topLeading : .topTrailing))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Daybook.muted)
            }
        }
        .frame(height: 186)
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
            case .month: "Last 30 days"
            case .quarter: "Last 90 days"
            case .half: "Last 6 months"
            case .all: "All time"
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
        if let days = period.days, let start = calendar.date(byAdding: .day, value: 1 - days, to: today) {
            let window = start...today
            domain = window
            visible = readings.filter { window.contains($0.day) }
        } else {
            visible = readings
            let start = readings.first?.day ?? today
            let end = readings.last?.day ?? today
            // A single observation still needs a nonzero time axis.
            domain = start == end ? start.addingTimeInterval(-43_200)...end.addingTimeInterval(43_200) : start...end
        }
    }
}

// MARK: - Notes

/// Dose notes and standalone notes together, newest first.
struct ProgressNotesView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter: UUID?
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var editor: NoteEditorSheet.Mode?
    @State private var doseEditor: DoseSheet.Mode?

    private enum Item: Identifiable {
        case dose(DoseLog), note(JournalNote)
        var id: String { switch self { case .dose(let log): "dose.\(log.id)"; case .note(let note): "note.\(note.id)" } }
        var dayKey: String { switch self { case .dose(let log): log.dayKey; case .note(let note): note.dateKey } }
        var time: Date { switch self { case .dose(let log): log.takenAt; case .note: .distantPast } }
        var peptideID: UUID? { switch self { case .dose(let log): log.peptideID; case .note(let note): note.peptideID } }
        var text: String { switch self { case .dose(let log): log.note; case .note(let note): note.text } }
        var isSample: Bool { switch self { case .dose(let log): log.isSample; case .note(let note): note.isSample } }
    }

    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var items: [Item] {
        let doses = store.journal.protocolLogs.filter { !$0.note.isEmpty }.map(Item.dose)
        let notes = store.journal.journalNotes.map(Item.note)
        let search = trimmedQuery
        return (doses + notes)
            .filter { item in
                if let filter, item.peptideID != filter { return false }
                if search.isEmpty { return true }
                let name = item.peptideID.flatMap(store.peptide)?.name ?? "General"
                return item.text.localizedCaseInsensitiveContains(search) || name.localizedCaseInsensitiveContains(search)
            }
            .sorted { ($0.dayKey, $0.time) > ($1.dayKey, $1.time) }
    }

    private struct Month: Identifiable {
        let id: String
        let title: String
        var items: [Item]
    }

    private func months(_ items: [Item]) -> [Month] {
        var months: [Month] = []
        for item in items {
            let id = String(item.dayKey.prefix(7))
            if months.last?.id == id {
                months[months.count - 1].items.append(item)
            } else {
                let title = DayIdentity.formatted(key: item.dayKey, rawDate: item.time, style: .dateTime.month(.wide).year())
                months.append(Month(id: id, title: title, items: [item]))
            }
        }
        return months
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DaybookSearchField(placeholder: "Search notes", text: $query, identifier: "progress.notes.search", focus: $searching)
            let controls = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            controls {
                if peptides.count > 1 {
                    ProgressPeptideFilter(peptides: peptides, selection: $filter, prefix: "progress.notes.filter", alwaysMenu: true)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                newNoteButton
            }
            let list = items
            if list.isEmpty {
                let filtered = filter != nil || !trimmedQuery.isEmpty
                AppCard(padding: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        SetupIconTile(icon: .symbol("note.text"), size: 38)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(filtered ? "No matching notes" : "No notes yet")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.ink)
                            Text(filtered ? "Try another search or peptide." : "Notes you write here, and notes you add to a dose, appear in one place.")
                                .font(.footnote)
                                .foregroundStyle(Daybook.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityIdentifier("progress.notes.empty")
            } else {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(months(list)) { month in
                        VStack(alignment: .leading, spacing: 10) {
                            AppSectionTitle(title: month.title, trailing: "\(month.items.count)")
                            VStack(spacing: 0) {
                                ForEach(Array(month.items.enumerated()), id: \.element.id) { index, item in
                                    if index > 0 { Divider().overlay(Daybook.edge) }
                                    row(item)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                            .daybookCard(radius: 22)
                        }
                    }
                }
            }
        }
        .sheet(item: $editor) { NoteEditorSheet(mode: $0) }
        .sheet(item: $doseEditor) { DoseSheet(mode: $0) }
    }

    private var newNoteButton: some View {
        Button { editor = .new(peptideID: filter) } label: {
            Label("New note", systemImage: "plus")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Daybook.onCobalt)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Daybook.cobalt, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("progress.notes.new")
    }

    private func row(_ item: Item) -> some View {
        let peptide = item.peptideID.flatMap(store.peptide)
        let date = DayIdentity.formatted(key: item.dayKey, rawDate: item.time, style: .dateTime.month(.abbreviated).day())
        let isDoseNote: Bool = { if case .dose = item { return true } else { return false } }()
        return Button {
            switch item {
            case .dose(let log):
                guard let peptide else { return }
                doseEditor = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
            case .note(let note): editor = .edit(note)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 7) {
                        if let peptide { PeptideDot(color: peptide.displayColor, size: 9) }
                        Text(peptide?.name ?? "General")
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Daybook.ink)
                            .lineLimit(1)
                        if isDoseNote { tag("Dose") }
                        if item.isSample { tag("Sample") }
                    }
                    Spacer(minLength: 8)
                    Text(date)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Daybook.muted)
                        .monospacedDigit()
                }
                Text(item.text)
                    .font(.subheadline)
                    .foregroundStyle(Daybook.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint(isDoseNote ? "Opens this dose" : "Edit this note")
        .accessibilityIdentifier("progress.\(item.id)")
    }

    private func tag(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Daybook.muted)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Daybook.sage, in: Capsule())
    }
}

/// New or existing standalone note: text, an optional peptide and a date.
struct NoteEditorSheet: View {
    enum Mode: Identifiable {
        case new(peptideID: UUID?), edit(JournalNote)
        var id: String { switch self { case .new: "new"; case .edit(let note): note.id.uuidString } }
    }

    var mode: Mode
    var prompt: String? = nil
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var peptideID: UUID?
    @State private var date = Date.now
    @State private var confirmDelete = false
    @State private var loaded = false
    @State private var saveFeedback = 0
    @State private var initialText = ""
    @State private var initialPeptideID: UUID?
    @State private var initialDay: String?
    @FocusState private var focused: Bool

    private var hasUnsavedChanges: Bool {
        loaded && (text != initialText || peptideID != initialPeptideID || DayIdentity.key(for: date) != initialDay)
    }
    private var existing: JournalNote? { if case .edit(let note) = mode { note } else { nil } }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !trimmed.isEmpty && text.count <= JournalNote.textLimit }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let prompt { Text(prompt).font(.headline).foregroundStyle(Daybook.ink) }
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(prompt == nil ? "What do you want to remember?" : "Write your reflection…").foregroundStyle(SetupTheme.muted)
                                .padding(.horizontal, 5).padding(.vertical, 8).accessibilityHidden(true)
                        }
                        TextEditor(text: $text)
                            .focused($focused)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 140)
                            .accessibilityLabel("Note")
                            .accessibilityIdentifier("note.text")
                    }
                    .padding(12)
                    .daybookCard(radius: 18)
                    Text("\(text.count)/\(JournalNote.textLimit)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(text.count > JournalNote.textLimit ? Color.red.opacity(0.85) : Daybook.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    row("Peptide") {
                        Menu {
                            Picker("Peptide", selection: $peptideID) {
                                Text("General").tag(UUID?.none)
                                ForEach(store.journal.protocolPeptides) { peptide in Text(peptide.name).tag(UUID?.some(peptide.id)) }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if let peptide = peptideID.flatMap(store.peptide) { PeptideDot(color: peptide.displayColor, size: 9) }
                                Text(peptideID.flatMap(store.peptide)?.name ?? "General").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                                Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(SetupTheme.muted)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("note.peptide")
                    }
                    row("Date") {
                        DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    if existing != nil {
                        Button("Delete note", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("note.delete")
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                SetupPrimaryButton(title: "Save note", enabled: valid, identifier: "note.save") {
                    var note = existing ?? JournalNote(dateKey: "", text: "")
                    note.text = trimmed
                    note.peptideID = peptideID
                    note.dateKey = DayIdentity.key(for: date) ?? ""
                    if store.saveNote(note) {
                        saveFeedback += 1
                        dismiss()
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(Daybook.paper)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .alongKeyboardDismiss()
            .sensoryFeedback(.success, trigger: saveFeedback)
            .sensoryFeedback(.warning, trigger: confirmDelete) { _, isPresented in isPresented }
            .navigationTitle(existing == nil ? "New note" : "Edit note").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("note.cancel") } }
            .confirmationDialog("Delete this note?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let existing, store.removeNote(existing.id) { dismiss() }
                }
                .accessibilityIdentifier("note.delete.confirm")
                Button("Cancel", role: .cancel) {}
            } message: { Text("It will be removed from your notes and your backups.") }
        }
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard !loaded else { return }
            defer {
                initialText = text; initialPeptideID = peptideID; initialDay = DayIdentity.key(for: date)
                loaded = true
            }
            switch mode {
            case .new(let peptide): peptideID = peptide; focused = true
            case .edit(let note):
                text = note.text; peptideID = note.peptideID
                date = min(DayIdentity.date(for: note.dateKey) ?? .now, .now)
            }
        }
    }

    private func row<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(title).font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
            Spacer()
            control()
        }
        .padding(.horizontal, 18).frame(minHeight: 56)
        .daybookCard(radius: 18)
    }
}

// MARK: - Adherence & Weekly Summary

/// Protocol-aware rolling 7-day adherence hero card. Rest days and unlogged slots are
/// never treated as streak breaks or failures.
struct ProtocolAdherenceCard: View {
    let adherence: ProtocolAdherence
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 40

    private var weeksLine: String {
        let unit = adherence.weeksRecorded == 1 ? "week" : "weeks"
        return "Recorded across \(adherence.weeksRecorded) \(unit)"
    }

    private var voiceOverLabel: String {
        if adherence.scheduledThisWeek > 0 {
            let status = adherence.isOnPlanThisWeek ? ", on plan" : ""
            return "\(adherence.recordedThisWeek) of \(adherence.scheduledThisWeek) scheduled doses this week\(status). \(weeksLine)."
        }
        let doseWord = adherence.totalTakenDoses == 1 ? "dose" : "doses"
        return "\(adherence.totalTakenDoses) \(doseWord) recorded. \(weeksLine)."
    }

    var body: some View {
        AppCard(padding: 20) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    if adherence.scheduledThisWeek > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(adherence.recordedThisWeek) of \(adherence.scheduledThisWeek)")
                                .font(.system(size: figureSize, weight: .bold))
                                .tracking(-0.5)
                                .monospacedDigit()
                                .foregroundStyle(Daybook.ink)
                                .contentTransition(.numericText())
                            if adherence.isOnPlanThisWeek {
                                Label("On plan", systemImage: "checkmark.seal.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Daybook.cobalt)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Daybook.sage, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Daybook.cobalt.opacity(0.22), lineWidth: 1))
                            }
                        }
                        Text("scheduled doses this week")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.ink)
                        Text(weeksLine)
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("\(adherence.totalTakenDoses) \(adherence.totalTakenDoses == 1 ? "dose" : "doses") recorded")
                            .font(.system(size: figureSize * 0.72, weight: .bold))
                            .tracking(-0.4)
                            .monospacedDigit()
                            .foregroundStyle(Daybook.ink)
                            .contentTransition(.numericText())
                            .fixedSize(horizontal: false, vertical: true)
                        Text(weeksLine)
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: adherence.isOnPlanThisWeek ? "checkmark.seal.fill" : "seal.fill")
                        .font(.system(size: 26))
                        .foregroundStyle((adherence.isOnPlanThisWeek || adherence.recordedThisWeek > 0 || adherence.totalTakenDoses > 0) ? Daybook.cobalt : Daybook.muted)
                        .frame(width: 56, height: 56)
                        .background(Daybook.sage, in: Circle())
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(voiceOverLabel)
        .accessibilityIdentifier("progress.adherence")
    }
}

/// Factual date-range summary card with privacy-first notes toggle and native `ShareLink`
/// export for personal records or clinician appointments.
struct WeeklySummaryCard: View {
    let summary: WeeklyProtocolSummary
    @Binding var includeNotes: Bool
    @State private var includeTimeline = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(summary.dateRangeLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(Daybook.muted)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Recorded doses")
                    .font(.system(.headline, weight: .bold))
                    .foregroundStyle(Daybook.ink)
                Spacer(minLength: 8)
                Text("\(summary.takenCount) \(summary.takenCount == 1 ? "dose" : "doses")")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Daybook.cobalt)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Daybook.sage, in: Capsule())
            }

            if summary.containsSampleData {
                Label("Includes fictional sample records", systemImage: "info.circle")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
            }
            if summary.skippedCount > 0 {
                Text("\(summary.skippedCount) marked skipped").font(.subheadline).foregroundStyle(Daybook.muted)
            }
            if summary.byPeptideEntries.isEmpty {
                Text("No doses marked taken in this period.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(summary.byPeptideEntries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entry.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.ink)
                            Spacer(minLength: 8)
                            Text(entry.latestAmount.isEmpty ? "\(entry.count)×" : "\(entry.count)× · last recorded \(entry.latestAmount)")
                                .font(.footnote.weight(.medium).monospacedDigit())
                                .foregroundStyle(Daybook.muted)
                        }
                    }
                }

                if !summary.sitesUsed.isEmpty {
                    DisclosureGroup("Recorded sites (\(summary.sitesUsed.count))") {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(summary.sitesUsed, id: \.self) { site in
                                Text(site).font(.footnote).foregroundStyle(Daybook.muted)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                    .tint(Daybook.cobalt).frame(minHeight: 44)
                }
            }

            Divider().overlay(Daybook.edge)

            Toggle(isOn: $includeTimeline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Include dose history").font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                    Text("Dates, taken or skipped, recorded amounts and sites. Vault details stay private.")
                        .font(.caption).foregroundStyle(Daybook.muted)
                }
            }
            .tint(Daybook.cobalt).frame(minHeight: 44)
            .accessibilityIdentifier("summary.timeline")

            Toggle(isOn: $includeNotes) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Include notes")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Daybook.ink)
                    Text(summary.noteCount == 0
                         ? "No personal notes in this period."
                         : "\(summary.noteCount) \(summary.noteCount == 1 ? "note" : "notes") in this period.")
                        .font(.caption)
                        .foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Daybook.cobalt)
            .accessibilityIdentifier("progress.weekly-summary.include-notes")

            ShareLink(
                item: summary.exportText(includeNotes: includeNotes, includeTimeline: includeTimeline),
                subject: Text("Along protocol summary (\(summary.dateRangeLabel))")
            ) {
                Label("Share summary", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.onCobalt)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Daybook.cobalt, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("progress.weekly-summary.share")

            Text("Personal log for record-keeping or appointments — not medical advice.")
                .font(.caption2)
                .foregroundStyle(Daybook.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.weekly-summary")
    }
}
