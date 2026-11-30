import Charts
import SwiftUI

// MARK: - Weight

/// The optional weight trend: latest value, plain change since the start of
/// the range, range chips and recent entries. Describes; never praises.
struct ProgressWeightView: View {
    var logWeight: () -> Void
    @Environment(JournalStore.self) private var store
    @State private var range: Range = .month
    @State private var selectedDate: Date?

    enum Range: String, CaseIterable, Identifiable {
        case week = "1W", month = "1M", quarter = "3M", all = "All"
        var id: String { rawValue }
        var days: Int? { switch self { case .week: 7; case .month: 30; case .quarter: 90; case .all: nil } }
    }

    private var unit: WeightUnit { store.journal.weightUnit }
    private var entries: [WeightEntry] { store.journal.weights.sorted { $0.displayDate < $1.displayDate } }
    private var inRange: [WeightEntry] {
        guard let days = range.days,
              let cutoff = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: store.referenceDate)) else { return entries }
        return entries.filter { $0.displayDate >= cutoff }
    }

    private func value(_ entry: WeightEntry) -> Double { unit.display(entry.kilograms) }
    private func text(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
    private func day(_ entry: WeightEntry) -> String { entry.displayDate.formatted(.dateTime.month(.abbreviated).day()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let latest = entries.last {
                trendCard(latest)
            } else {
                AppCard {
                    Text("Log a weight when you want a trend. It’s optional.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
            }
            SetupPrimaryButton(title: "Log weight", identifier: "progress.weight.log", action: logWeight)
            if !entries.isEmpty { recent }
        }
    }

    private func trendCard(_ latest: WeightEntry) -> some View {
        let points = inRange
        let selected = selectedDate.flatMap { date in points.min { abs($0.displayDate.timeIntervalSince(date)) < abs($1.displayDate.timeIntervalSince(date)) } }
        return AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Latest").font(.subheadline).foregroundStyle(SetupTheme.muted)
                        HStack(alignment: .lastTextBaseline, spacing: 3) {
                            Text(text(value(latest))).font(.system(size: 44, weight: .bold)).tracking(-1)
                            Text(unit.rawValue).font(.system(.title3, weight: .bold)).foregroundStyle(SetupTheme.muted)
                        }
                        .foregroundStyle(SetupTheme.ink)
                        if let change = changeText(points) {
                            Text(change).font(.subheadline).foregroundStyle(SetupTheme.muted)
                                .accessibilityIdentifier("progress.weight.change")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    if let selected {
                        Text("\(day(selected)) · \(text(value(selected))) \(unit.rawValue)")
                            .font(.footnote.weight(.semibold)).foregroundStyle(SetupTheme.inverseInk)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(SetupTheme.ink, in: Capsule())
                            .accessibilityIdentifier("progress.weight.selected")
                    }
                }
                if points.count >= 2 { chart(points, selected: selected) }
                else {
                    Text(points.isEmpty ? "No weights in this range." : "Log one more weight in this range to see a trend.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
                HStack(spacing: 8) {
                    ForEach(Range.allCases) { option in
                        Button { range = option; selectedDate = nil } label: {
                            Text(option.rawValue).font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(range == option ? SetupTheme.inverseInk : SetupTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(range == option ? SetupTheme.ink : SetupTheme.tile, in: Capsule())
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityAddTraits(range == option ? .isSelected : [])
                        .accessibilityIdentifier("progress.weight.range.\(option.rawValue)")
                    }
                }
            }
        }
    }

    /// "1.5 kg lower than Nov 1": plain, unweighted wording.
    private func changeText(_ points: [WeightEntry]) -> String? {
        guard let first = points.first, let last = points.last, first.id != last.id else { return nil }
        let difference = value(last) - value(first)
        let size = text(abs(difference))
        if size == text(0) { return "Same as \(day(first))" }
        return "\(size) \(unit.rawValue) \(difference < 0 ? "lower" : "higher") than \(day(first))"
    }

    private func chart(_ points: [WeightEntry], selected: WeightEntry?) -> some View {
        let values = points.map(value)
        let low = (values.min() ?? 0) - 1, high = (values.max() ?? 0) + 1
        return Chart {
            ForEach(points) { entry in
                AreaMark(x: .value("Day", entry.displayDate), yStart: .value("Base", low), yEnd: .value("Weight", value(entry)))
                    .interpolationMethod(.linear)
                    .foregroundStyle(LinearGradient(colors: [SetupTheme.ink.opacity(0.12), SetupTheme.ink.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Day", entry.displayDate), y: .value("Weight", value(entry)))
                    .interpolationMethod(.linear)
                    .foregroundStyle(SetupTheme.ink)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                PointMark(x: .value("Day", entry.displayDate), y: .value("Weight", value(entry)))
                    .symbol {
                        Circle().fill(entry.id == selected?.id ? SetupTheme.ink : SetupTheme.surface)
                            .overlay(Circle().strokeBorder(SetupTheme.ink, lineWidth: 2))
                            .frame(width: entry.id == selected?.id ? 14 : 9, height: entry.id == selected?.id ? 14 : 9)
                    }
            }
            if let selected {
                RuleMark(x: .value("Selected", selected.displayDate))
                    .foregroundStyle(SetupTheme.ink)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            }
        }
        .chartYScale(domain: low...high)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 190)
        .accessibilityIdentifier("progress.weight.chart")
    }

    private var recent: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.reversed().prefix(5).enumerated()), id: \.element.id) { index, entry in
                if index > 0 { Divider().overlay(SetupTheme.border) }
                HStack {
                    Text(Calendar.current.isDate(entry.displayDate, inSameDayAs: store.referenceDate) ? "Today" : day(entry))
                        .font(.body).foregroundStyle(SetupTheme.muted)
                    Spacer()
                    Text("\(text(value(entry))) \(unit.rawValue)").font(.system(.body, weight: .bold)).foregroundStyle(SetupTheme.ink)
                }
                .padding(.vertical, 14)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 2)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
        .accessibilityIdentifier("progress.weight.entries")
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
                ScrollView(.horizontal, showsIndicators: false) {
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
                        Text("Sample").font(.caption2.weight(.semibold)).foregroundStyle(SetupTheme.muted)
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
        .buttonStyle(.plain)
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
                                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(SetupTheme.muted)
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
