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
            VStack(alignment: .leading, spacing: 16) {
                if !trend.readings.isEmpty {
                    AppSegmentedPicker(options: WeightTrend.Period.allCases.map { option in
                        (value: option, title: option.rawValue, identifier: "progress.weight.range.\(option.rawValue)")
                    }, selection: $period)
                }
                WeightTrendCard(trend: trend, unit: unit, period: period, isOverview: false)
                    .id(period)
                SetupPrimaryButton(title: "Log weight", identifier: "progress.weight.log", action: logWeight)
                if !trend.readings.isEmpty {
                    AppSectionTitle(title: "Recent weigh-ins")
                    VStack(spacing: 0) {
                        ForEach(Array(trend.readings.suffix(5).reversed().enumerated()), id: \.element.id) { index, reading in
                            if index > 0 { Divider().overlay(SetupTheme.border) }
                            HStack {
                                Text(reading.entry.dateText()).font(.body).foregroundStyle(Daybook.muted)
                                Spacer()
                                Text("\(unit.display(reading.entry.kilograms), format: .number.precision(.fractionLength(1))) \(unit.rawValue)")
                                    .font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                            }
                            .padding(.vertical, 14)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 2)
                    .daybookCard()
                    .accessibilityIdentifier("progress.weight.entries")
                }
            }
        }
    }
}

private struct WeightTrendCard: View {
    let trend: WeightTrend
    let unit: WeightUnit
    let period: WeightTrend.Period
    let isOverview: Bool
    @State private var selectedDate: Date?

    private var selected: WeightTrend.Reading? {
        guard let selectedDate else { return nil }
        return trend.visible.min { abs($0.day.timeIntervalSince(selectedDate)) < abs($1.day.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        let selection = selected
        AppCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Weight trend").font(.headline)
                    Spacer()
                    if isOverview { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true) }
                }
                .foregroundStyle(Daybook.ink)
                if let reading = selection ?? trend.readings.last {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selection == nil ? "Latest" : "Selected") · \(reading.entry.dateText())")
                            .font(.subheadline).foregroundStyle(Daybook.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(formatted(value(reading))).font(.system(.largeTitle, design: .serif)).monospacedDigit()
                            Text(unit.rawValue).font(.headline).foregroundStyle(Daybook.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(selection == nil ? "progress.weight.latest" : "progress.weight.selected")
                    if trend.visible.isEmpty {
                        Text("No weigh-ins in this period.").font(.subheadline).foregroundStyle(Daybook.muted)
                    } else if isOverview {
                        chart(selection: nil)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    } else {
                        chart(selection: selection)
                            .chartXSelection(value: $selectedDate)
                            .accessibilityLabel("Weight chart, \(unit.rawValue)")
                            .accessibilityIdentifier("progress.weight.chart")
                    }
                    Text(caption).font(.footnote).foregroundStyle(Daybook.muted)
                        .accessibilityIdentifier("progress.weight.change")
                } else {
                    Text("Log your first weigh-in to start your chart.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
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
        let padding = max(unit.display(0.5), (maximum - minimum) * 0.15)
        let base = max(0, minimum - padding)
        let start = trend.domain.lowerBound, end = trend.domain.upperBound
        let longSpan = end.timeIntervalSince(start) > 365 * 86_400
        let dateStyle: Date.FormatStyle = longSpan ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.month(.abbreviated).day()
        let ticks = period == .all && trend.visible.count == 1 ? [trend.visible[0].day] : [start, end]
        return Chart {
            ForEach(trend.visible) { reading in
                if trend.visible.count > 1 {
                    AreaMark(x: .value("Day", reading.day), yStart: .value("Base", base), yEnd: .value("Weight", value(reading)))
                        .foregroundStyle(LinearGradient(colors: [Daybook.cobalt.opacity(0.14), Daybook.cobalt.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                    LineMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                        .foregroundStyle(Daybook.cobalt)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .accessibilityHidden(true)
                }
                PointMark(x: .value("Day", reading.day), y: .value("Weight", value(reading)))
                    .foregroundStyle(Daybook.cobalt)
                    .symbolSize(reading.id == selection?.id ? 75 : (isOverview ? 22 : 32))
                    .accessibilityLabel(reading.entry.dateText())
                    .accessibilityValue("\(formatted(value(reading))) \(unit.rawValue)")
            }
            if let selection {
                RuleMark(x: .value("Selected", selection.day))
                    .foregroundStyle(Daybook.cobalt.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: trend.domain, range: .plotDimension(startPadding: 5, endPadding: 5))
        .chartYScale(domain: base...(maximum + padding))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3])).foregroundStyle(Daybook.edge)
                AxisValueLabel().foregroundStyle(Daybook.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: ticks) { tick in
                AxisValueLabel(format: dateStyle, anchor: ticks.count == 1 ? .top : (tick.index == 0 ? .topLeading : .topTrailing))
                    .foregroundStyle(Daybook.muted)
            }
        }
        .frame(height: isOverview ? 84 : 174)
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
        VStack(alignment: .leading, spacing: 14) {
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
            let list = items
            if list.isEmpty {
                AppCard {
                    Text(filter == nil ? "Notes you write here, and notes you add to a dose, appear in one place." : "No notes for this peptide yet.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
                .accessibilityIdentifier("progress.notes.empty")
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(list) { item in row(item) }
                }
            }
            SetupPrimaryButton(title: "New note", identifier: "progress.notes.new") { editor = .new(peptideID: filter) }
        }
        .sheet(item: $editor) { NoteEditorSheet(mode: $0) }
        .sheet(item: $doseEditor) { DoseSheet(mode: $0) }
    }

    private func row(_ item: Item) -> some View {
        let peptide = item.peptideID.flatMap(store.peptide)
        let date = DayIdentity.formatted(key: item.dayKey, rawDate: item.time, style: .dateTime.month(.abbreviated).day())
        return Button {
            switch item {
            case .dose(let log):
                guard let peptide else { return }
                doseEditor = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
            case .note(let note): editor = .edit(note)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if let peptide { PeptideDot(color: peptide.displayColor, size: 9) }
                    Text(peptide?.name ?? "General").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                    if item.isSample {
                        Text("Sample").font(.caption.bold()).foregroundStyle(SetupTheme.muted)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(SetupTheme.tile, in: Capsule())
                    }
                    Spacer()
                    Text(date).font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
                Text(item.text).font(.body).foregroundStyle(SetupTheme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint({ if case .dose = item { return "Opens this dose" } else { return "Edit this note" } }())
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
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    Text("\(text.count)/\(JournalNote.textLimit)").font(.caption)
                        .foregroundStyle(text.count > JournalNote.textLimit ? Color.red.opacity(0.85) : SetupTheme.muted)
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
                    if store.saveNote(note) { dismiss() }
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(SetupTheme.surface)
            }
            .background(SetupTheme.surface)
            .alongKeyboardDismiss()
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
        .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
