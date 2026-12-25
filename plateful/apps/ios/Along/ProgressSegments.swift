import SwiftUI

// MARK: - Notes

/// Dose notes and standalone notes together, newest first.
struct ProgressNotesView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(JournalStore.self) private var store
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
        let all = months(items)
        let filtered = filter != nil || !trimmedQuery.isEmpty
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                DaybookSearchField(placeholder: "Search notes", text: $query, identifier: "progress.notes.search", focus: $searching)
                Button { editor = .new(peptideID: filter) } label: {
                    Label("New note", systemImage: "square.and.pencil").labelStyle(.iconOnly)
                        .font(.body.weight(.semibold)).foregroundStyle(Daybook.onCobalt)
                        .iconFrame(48)
                        .background(Daybook.action, in: RoundedRectangle(cornerRadius: DaybookChrome.search, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("progress.notes.new")
            }
            if peptides.count > 1, filtered || !all.isEmpty {
                ProgressPeptideFilter(peptides: peptides, selection: $filter, prefix: "progress.notes.filter")
            }
            if all.isEmpty {
                ProgressEmptyCard(title: filtered ? "No matching notes" : "No notes yet",
                                  text: filtered ? "Try another search or peptide." : "Notes you write here and notes you add to a dose are kept together, newest first.",
                                  symbol: "note.text")
                    .accessibilityIdentifier("progress.notes.empty")
            } else {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(all) { month in
                        VStack(alignment: .leading, spacing: 10) {
                            AppSectionTitle(title: month.title, trailing: "\(month.items.count)")
                            VStack(spacing: 0) {
                                ForEach(Array(month.items.enumerated()), id: \.element.id) { index, item in
                                    if index > 0 { Divider().overlay(Daybook.edge).padding(.leading, typeSize.isAccessibilitySize ? 10 : 56) }
                                    row(item)
                                }
                            }
                            .padding(.leading, 6).padding(.trailing, 16)
                            .daybookCard()
                        }
                    }
                }
            }
        }
        .sheet(item: $editor) { NoteEditorSheet(mode: $0) }
        .sheet(item: $doseEditor) { DoseSheet(mode: $0) }
    }

    private func row(_ item: Item) -> some View {
        let peptide = item.peptideID.flatMap(store.peptide)
        let isDoseNote: Bool = { if case .dose = item { return true } else { return false } }()
        func part(_ style: Date.FormatStyle) -> String { DayIdentity.formatted(key: item.dayKey, rawDate: item.time, style: style) }
        return Button {
            switch item {
            case .dose(let log):
                guard let peptide else { return }
                doseEditor = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
            case .note(let note): editor = .edit(note)
            }
        } label: {
            let isLarge = typeSize.isAccessibilitySize
            let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                if isLarge {
                    Text(part(.dateTime.weekday(.abbreviated).day())).font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted)
                } else {
                    VStack(spacing: 0) {
                        Text(part(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted)
                        Text(part(.dateTime.day())).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(Daybook.ink)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 42)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.text).font(.body).foregroundStyle(Daybook.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let peptide { PeptideDot(color: peptide.displayColor, size: 8) }
                        Text([peptide?.name ?? "General", isDoseNote ? "dose note" : nil, item.isSample && !store.journal.hasSampleData ? "sample" : nil]
                            .compactMap { $0 }.joined(separator: ", "))
                            .font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                if !isLarge { Spacer(minLength: 0) }
            }
            .padding(.vertical, 13).padding(.leading, isLarge ? 10 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(peptide?.name ?? "General"), \(part(.dateTime.day().month(.wide))): \(item.text)")
        .accessibilityHint(isDoseNote ? "Opens this dose" : "Edit this note")
        .accessibilityAddTraits(.isButton)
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
        VStack(spacing: 0) {
            AlongSheetHeader(title: existing == nil ? "New note" : "Edit note", closeID: "note.cancel") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let prompt {
                        Text(prompt).font(.title3.weight(.semibold)).foregroundStyle(Daybook.ink)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                    }
                    VStack(alignment: .trailing, spacing: 4) {
                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(prompt == nil ? "What do you want to remember?" : "Write your answer").foregroundStyle(Daybook.muted)
                                    .padding(.horizontal, 5).padding(.vertical, 8).accessibilityHidden(true)
                            }
                            TextEditor(text: $text)
                                .focused($focused)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 150)
                                .accessibilityLabel("Note")
                                .accessibilityIdentifier("note.text")
                        }
                        // Only worth knowing near the limit.
                        if text.count > JournalNote.textLimit * 4 / 5 {
                            Text("\(text.count) of \(JournalNote.textLimit)")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(text.count > JournalNote.textLimit ? Color.red : Daybook.muted)
                        }
                    }
                    .padding(12)
                    .daybookCard()
                    VStack(spacing: 0) {
                        row("Peptide", symbol: "cross.vial.fill") {
                            Menu {
                                Picker("Peptide", selection: $peptideID) {
                                    Text("General").tag(UUID?.none)
                                    ForEach(store.journal.protocolPeptides) { peptide in Text(peptide.name).tag(UUID?.some(peptide.id)) }
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    if let peptide = peptideID.flatMap(store.peptide) { PeptideDot(color: peptide.displayColor, size: 9) }
                                    Text(peptideID.flatMap(store.peptide)?.name ?? "General").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("note.peptide")
                        }
                        Divider().overlay(Daybook.edge)
                        row("Date", symbol: "calendar") {
                            DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        }
                    }
                    .padding(.horizontal, 16).daybookCard()
                    if existing != nil {
                        Button("Delete note", role: .destructive) { confirmDelete = true }
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("note.delete")
                            .confirmationDialog("Delete this note?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    if let existing, store.removeNote(existing.id) { dismiss() }
                                }
                                .accessibilityIdentifier("note.delete.confirm")
                                Button("Cancel", role: .cancel) {}
                            } message: { Text("It will be removed from your notes and your backups.") }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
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
            .alongActionBar()
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .sensoryFeedback(.warning, trigger: confirmDelete) { _, isPresented in isPresented }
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

    private func row<Control: View>(_ title: String, symbol: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                .iconFrame(32).background(Daybook.tint, in: Circle())
            Text(title).font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: 58)
    }
}

// MARK: - Summary to share

/// What a stretch of days holds: doses, peptides and sites, exactly as recorded.
struct WeeklySummaryCard: View {
    let summary: WeeklyProtocolSummary
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsSites = false

    private var detail: String {
        [summary.skippedCount > 0 ? "\(summary.skippedCount) skipped" : nil,
         summary.sitesUsed.isEmpty ? nil : "\(summary.sitesUsed.count) \(summary.sitesUsed.count == 1 ? "site" : "sites") used"]
            .compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(summary.dateRangeLabel).font(.headline).foregroundStyle(Daybook.ink)
                BigFigure(value: "\(summary.takenCount)", unit: summary.takenCount == 1 ? "dose logged" : "doses logged", size: 44)
                if !detail.isEmpty { Text(detail).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted) }
                if summary.containsSampleData {
                    Label("Includes fictional sample records", systemImage: "flask.fill").labelStyle(TightLabelStyle())
                        .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt).padding(.top, 4)
                }
            }
            .padding(.vertical, 18)
            ForEach(summary.byPeptideEntries) { entry in
                Divider().overlay(Daybook.edge)
                row(entry)
            }
            if !summary.sitesUsed.isEmpty {
                Divider().overlay(Daybook.edge)
                DisclosureGroup(isExpanded: $showsSites) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(summary.sitesUsed, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Daybook.muted) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 14)
                } label: {
                    Text("Sites").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink).frame(minHeight: 50)
                }
                .tint(Daybook.cobalt)
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.weekly-summary")
    }

    private func row(_ entry: WeeklyProtocolSummary.PeptideEntry) -> some View {
        AdaptiveRow {
            if !typeSize.isAccessibilitySize {
                PeptideBadge(name: entry.name, color: store.peptide(entry.id)?.displayColor ?? .default(for: Peptide.category(for: entry.name)), size: 36)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                if !entry.latestAmount.isEmpty { Text("Latest \(entry.latestAmount)").font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted) }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Text("\(entry.count) \(entry.count == 1 ? "dose" : "doses")").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
