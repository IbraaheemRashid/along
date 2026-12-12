import Charts
import SwiftUI

// MARK: - Weight

struct ProgressWeightView: View {
    enum Mode {
        case overview(openDetails: () -> Void)
        case detail(logWeight: () -> Void)
    }

    let mode: Mode
    @Environment(JournalStore.self) private var store
    @State private var period: WeightTrend.Period = .month
    @State private var showAllWeighIns = false
    @State private var pendingDelete: WeightEntry?

    var body: some View {
        let trend = WeightTrend(entries: store.journal.weights, period: period, ending: store.referenceDate)
        let unit = store.journal.weightUnit
        switch mode {
        case .overview(let openDetails):
            Button(action: openDetails) {
                WeightTrendCard(trend: trend, unit: unit, period: period, isOverview: true)
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityHint("Open weight history and logging")
            .accessibilityIdentifier("progress.weight.overview")
        case .detail(let logWeight):
            VStack(alignment: .leading, spacing: 18) {
                if !trend.readings.isEmpty {
                    AppSegmentedPicker(options: WeightTrend.Period.allCases.map { option in
                        (value: option, title: option.rawValue, identifier: "progress.weight.range.\(option.rawValue)")
                    }, selection: $period)
                }
                WeightTrendCard(trend: trend, unit: unit, period: period, isOverview: false)
                    .id(period)
                SetupPrimaryButton(title: "Log weight", symbol: "plus", identifier: "progress.weight.log", action: logWeight)
                if !trend.readings.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Recent weigh-ins")
                                .font(.system(.headline, weight: .semibold))
                                .foregroundStyle(Daybook.ink)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            if trend.readings.count > 5 {
                                Button { showAllWeighIns = true } label: {
                                    Text("See all")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Daybook.cobalt)
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(SetupPressStyle())
                            } else {
                                Text("\(trend.readings.count) \(trend.readings.count == 1 ? "entry" : "entries")")
                                    .font(.subheadline)
                                    .foregroundStyle(SetupTheme.muted)
                            }
                        }
                        VStack(spacing: 0) {
                            ForEach(Array(trend.readings.suffix(5).reversed().enumerated()), id: \.element.id) { index, reading in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                weighInRow(reading, unit: unit)
                            }
                            if trend.readings.count > 5 {
                                Divider().overlay(Daybook.edge)
                                Button { showAllWeighIns = true } label: {
                                    HStack {
                                        Text("See all \(trend.readings.count) weigh-ins")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Daybook.cobalt)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Daybook.cobalt)
                                            .accessibilityHidden(true)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityIdentifier("progress.weight.see-all")
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 2)
                        .daybookCard(radius: 22)
                        .accessibilityIdentifier("progress.weight.entries")
                    }
                }
            }
            .sensoryFeedback(.warning, trigger: pendingDelete != nil) { _, isPresented in isPresented }
            .confirmationDialog(
                "Delete this weigh-in?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let entry = pendingDelete {
                        store.removeWeight(entry.id)
                    }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: {
                if let entry = pendingDelete {
                    Text("\(entry.dateText()) · \(unit.display(entry.kilograms).formatted(.number.precision(.fractionLength(1)))) \(unit.rawValue) will be removed from your log.")
                }
            }
            .sheet(isPresented: $showAllWeighIns) {
                WeightHistorySheet(unit: unit)
            }
        }
    }

    private func weighInRow(_ reading: WeightTrend.Reading, unit: WeightUnit) -> some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(reading.entry.dateText())
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .monospacedDigit()
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(unit.display(reading.entry.kilograms), format: .number.precision(.fractionLength(1)))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Daybook.ink)
                        .monospacedDigit()
                    Text(unit.rawValue)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Daybook.muted)
                }
            }
            .accessibilityElement(children: .combine)

            Button {
                pendingDelete = reading.entry
            } label: {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Delete weigh-in from \(reading.entry.dateText())")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button(role: .destructive) {
                pendingDelete = reading.entry
            } label: {
                Label("Delete weigh-in", systemImage: "trash")
            }
        }
    }
}

private struct WeightHistorySheet: View {
    let unit: WeightUnit
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pendingDelete: WeightEntry?

    private var entries: [WeightEntry] {
        store.journal.weights.sorted {
            let lhs = DayIdentity.displayDate(key: $0.dateKey, rawDate: $0.date)
            let rhs = DayIdentity.displayDate(key: $1.dateKey, rawDate: $1.date)
            return lhs > rhs
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if entries.isEmpty {
                        AppCard(padding: 20) {
                            Text("No weigh-ins recorded.")
                                .font(.subheadline)
                                .foregroundStyle(Daybook.muted)
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                HStack(alignment: .center, spacing: 8) {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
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
                                    .accessibilityElement(children: .combine)
                                    Button {
                                        pendingDelete = entry
                                    } label: {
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
                                    Button(role: .destructive) {
                                        pendingDelete = entry
                                    } label: {
                                        Label("Delete weigh-in", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 4)
                        .daybookCard(radius: 22)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("All weigh-ins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sensoryFeedback(.warning, trigger: pendingDelete != nil) { _, isPresented in isPresented }
            .confirmationDialog(
                "Delete this weigh-in?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let entry = pendingDelete {
                        store.removeWeight(entry.id)
                    }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: {
                if let entry = pendingDelete {
                    Text("\(entry.dateText()) · \(unit.display(entry.kilograms).formatted(.number.precision(.fractionLength(1)))) \(unit.rawValue) will be removed from your log.")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }
}

private struct WeightTrendCard: View {
    let trend: WeightTrend
    let unit: WeightUnit
    let period: WeightTrend.Period
    let isOverview: Bool
    @State private var selectedDate: Date?
    @ScaledMetric(relativeTo: .largeTitle) private var headlineFigure: CGFloat = 38

    private var selected: WeightTrend.Reading? {
        guard let selectedDate else { return nil }
        return trend.visible.min { abs($0.day.timeIntervalSince(selectedDate)) < abs($1.day.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        let selection = selected
        AppCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    Text("Weight trend")
                        .font(.system(.headline, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                    Spacer()
                    if isOverview {
                        HStack(spacing: 4) {
                            Text(period.title)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Daybook.muted)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Daybook.muted)
                                .accessibilityHidden(true)
                        }
                    } else if !trend.readings.isEmpty {
                        Text(period.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Daybook.sage, in: Capsule())
                    }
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
                                .font(.system(size: headlineFigure, weight: .regular, design: .serif))
                                .tracking(-0.8)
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

                    if trend.visible.isEmpty {
                        Text("No weigh-ins recorded in this period.")
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Daybook.sage.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else if isOverview {
                        chart(selection: nil)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    } else {
                        chart(selection: selection)
                            .chartXSelection(value: $selectedDate)
                            .sensoryFeedback(.selection, trigger: selection?.id)
                            .accessibilityLabel("Weight chart, \(unit.rawValue)")
                            .accessibilityIdentifier("progress.weight.chart")
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(caption)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                            .monospacedDigit()
                            .accessibilityIdentifier("progress.weight.change")
                        if !isOverview {
                            Text("Recorded weigh-ins only — no targets or predictions.")
                                .font(.caption)
                                .foregroundStyle(Daybook.muted.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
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
                    .symbolSize(reading.id == selection?.id ? 88 : (isOverview ? 24 : 38))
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
        .frame(height: isOverview ? 88 : 186)
    }
}

private struct WeightTrend {
    enum Period: String, CaseIterable {
        case week = "1W", month = "1M", quarter = "3M", all = "All"

        var days: Int? {
            switch self {
            case .week: 7
            case .month: 30
            case .quarter: 90
            case .all: nil
            }
        }
        var title: String { days.map { "Last \($0) days" } ?? "All time" }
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
    @State private var filter: UUID?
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

    private var items: [Item] {
        let doses = store.journal.protocolLogs.filter { !$0.note.isEmpty }.map(Item.dose)
        let notes = store.journal.journalNotes.map(Item.note)
        return (doses + notes)
            .filter { filter == nil || $0.peptideID == filter }
            .sorted { ($0.dayKey, $0.time) > ($1.dayKey, $1.time) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !peptides.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        FilterChip(title: "All", selected: filter == nil) { filter = nil }
                            .accessibilityIdentifier("progress.notes.filter.all")
                        ForEach(peptides) { peptide in
                            FilterChip(title: peptide.name, selected: filter == peptide.id, dot: peptide.displayColor) {
                                filter = filter == peptide.id ? nil : peptide.id
                            }
                            .accessibilityIdentifier("progress.notes.filter.\(peptide.name)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            SetupPrimaryButton(title: "New note", symbol: "square.and.pencil", identifier: "progress.notes.new") { editor = .new(peptideID: filter) }
            let list = items
            if list.isEmpty {
                AppCard(padding: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        SetupIconTile(icon: .symbol("note.text"), size: 38)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(filter == nil ? "No notes yet" : "No notes for this peptide")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.ink)
                            Text(filter == nil ? "Notes you write here, and notes you add to a dose, appear in one place." : "Add a note above or attach one to any dose entry.")
                                .font(.footnote)
                                .foregroundStyle(Daybook.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityIdentifier("progress.notes.empty")
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(list) { item in row(item) }
                }
            }
        }
        .sheet(item: $editor) { NoteEditorSheet(mode: $0) }
        .sheet(item: $doseEditor) { DoseSheet(mode: $0) }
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 7) {
                        if let peptide { PeptideDot(color: peptide.displayColor, size: 9) }
                        Text(peptide?.name ?? "General")
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Daybook.ink)
                            .lineLimit(1)
                        if isDoseNote {
                            Text("Dose")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Daybook.muted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Daybook.sage, in: Capsule())
                        }
                        if item.isSample {
                            Text("Sample")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Daybook.muted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Daybook.sage, in: Capsule())
                        }
                    }
                    Spacer(minLength: 8)
                    Text(date)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Daybook.muted)
                        .monospacedDigit()
                }
                Text(item.text)
                    .font(.body)
                    .foregroundStyle(Daybook.ink)
                    .lineSpacing(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard(radius: 20)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint(isDoseNote ? "Opens this dose" : "Edit this note")
        .accessibilityIdentifier("progress.\(item.id)")
    }
}

/// New or existing standalone note: text, an optional peptide and a date.
struct NoteEditorSheet: View {
    enum Mode: Identifiable {
        case new(peptideID: UUID?), edit(JournalNote)
        var id: String { switch self { case .new: "new"; case .edit(let note): note.id.uuidString } }
    }

    var mode: Mode
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var peptideID: UUID?
    @State private var date = Date.now
    @State private var confirmDelete = false
    @State private var loaded = false
    @State private var saveFeedback = 0
    @FocusState private var focused: Bool

    private var existing: JournalNote? { if case .edit(let note) = mode { note } else { nil } }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !trimmed.isEmpty && text.count <= JournalNote.textLimit }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("What do you want to remember?").foregroundStyle(SetupTheme.muted)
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
                            Button("General") { peptideID = nil }
                            ForEach(store.journal.protocolPeptides) { peptide in Button(peptide.name) { peptideID = peptide.id } }
                        } label: {
                            HStack(spacing: 6) {
                                if let peptide = peptideID.flatMap(store.peptide) { PeptideDot(color: peptide.displayColor, size: 9) }
                                Text(peptideID.flatMap(store.peptide)?.name ?? "General").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                                Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(SetupTheme.muted)
                            }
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
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear {
            guard !loaded else { return }
            loaded = true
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
                                .font(.system(size: figureSize, weight: .regular, design: .serif))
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
                            .font(.system(size: figureSize * 0.72, weight: .regular, design: .serif))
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

/// Factual 7-day summary card with privacy-first notes toggle and native `ShareLink`
/// export for personal records or clinician appointments.
struct WeeklySummaryCard: View {
    let summary: WeeklyProtocolSummary
    @Binding var includeNotes: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Weekly summary", trailing: summary.dateRangeLabel)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("This week in Along")
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(Daybook.ink)
                    Spacer(minLength: 8)
                    Text("\(summary.takenCount) \(summary.takenCount == 1 ? "dose" : "doses")")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Daybook.sage, in: Capsule())
                }

                if summary.byPeptideEntries.isEmpty {
                    Text("No doses recorded in the last 7 days yet. Recorded doses and pin sites appear here for your records or appointments.")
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
                                Text(entry.latestAmount.isEmpty ? "\(entry.count)×" : "\(entry.count)× · \(entry.latestAmount)")
                                    .font(.footnote.weight(.medium).monospacedDigit())
                                    .foregroundStyle(Daybook.muted)
                            }
                        }
                    }

                    if !summary.sitesUsed.isEmpty {
                        Text("Pin sites: \(summary.sitesUsed.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider().overlay(Daybook.edge)

                Toggle(isOn: $includeNotes) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include notes")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Daybook.ink)
                        Text(summary.noteCount == 0
                             ? "No personal notes in the last 7 days."
                             : "\(summary.noteCount) \(summary.noteCount == 1 ? "note" : "notes") from the last 7 days (off by default).")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Daybook.cobalt)
                .accessibilityIdentifier("progress.weekly-summary.include-notes")

                ShareLink(
                    item: summary.exportText(includeNotes: includeNotes),
                    subject: Text("Along weekly protocol summary (\(summary.dateRangeLabel))")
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
}
