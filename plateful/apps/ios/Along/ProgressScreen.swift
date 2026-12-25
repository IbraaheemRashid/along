import SwiftUI

/// Opens on the week at a glance and keeps the person's choice of segment for
/// the rest of the session. The segment bar stays in reach while scrolling.
struct ProgressScreen: View {
    enum Segment: String, Hashable { case recap, history, sites, notes, weight }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(JournalStore.self) private var store
    @State private var segment: Segment?
    @State private var historyPeptide: UUID?
    @State private var sitesPeptide: UUID?
    @State private var showWeight = false
    @State private var showSummary = false
    @State private var selectedDay: HistoryDay?
    @State private var editingDose: DoseSheet.Mode?

    private struct HistoryDay: Identifiable { let id: String }

    private var showsWeight: Bool { store.journal.showWeight }

    /// Weight is hidden entirely, not disabled, when the person turned it off.
    private var shownSegment: Segment {
        if let segment { return segment == .weight && !showsWeight ? .history : segment }
        return .recap
    }

    private var segmentOptions: [(value: Segment, title: String, identifier: String)] {
        var options: [(Segment, String, String)] = [
            (.recap, "Recap", "progress.segment.recap"),
            (.history, "History", "progress.segment.history"),
            (.sites, "Sites", "progress.segment.sites"),
            (.notes, "Notes", "progress.segment.notes")
        ]
        // A person with a weight goal gets it next to the recap.
        if showsWeight { options.insert((.weight, "Weight", "progress.segment.weight"), at: store.medals.weightGoal == nil ? 2 : 1) }
        return options
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: typeSize.isAccessibilitySize ? [] : .sectionHeaders) {
                        header.padding(.horizontal, 20).frame(maxWidth: 640).frame(maxWidth: .infinity).id("top")
                        Section {
                            content
                                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
                                .frame(maxWidth: 640).frame(maxWidth: .infinity)
                        } header: {
                            segments
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: shownSegment) { scroller.scrollTo("top", anchor: .top) }
            }
            .appBackground()
            .accessibilityHidden(selectedDay != nil || showWeight || showSummary || editingDose != nil)
            .navigationTitle("Progress")
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showWeight) { WeightLogSheet() }
        .sheet(isPresented: $showSummary) {
            WeeklySummarySheet(selection: shownSegment == .history ? historyPeptide : shownSegment == .sites ? sitesPeptide : nil)
        }
        .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        .sheet(item: $selectedDay) { selection in
            CalendarDaySheet(dayKey: selection.id, today: store.todayKey, selectedPeptide: shownSegment == .history ? historyPeptide : nil)
        }
        .onChange(of: store.progressSegmentRequest, initial: true) { _, request in
            guard let request, let value = Segment(rawValue: request) else { return }
            segment = value
            store.progressSegmentRequest = nil
        }
    }

    private var segments: some View {
        AppSegmentedPicker(options: segmentOptions, selection: Binding(get: { shownSegment }, set: { segment = $0 }))
            .frame(maxWidth: 600).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
            .background {
                // Solid behind the bar, then a short fade, so content slips under it cleanly.
                VStack(spacing: 0) {
                    Daybook.paper
                    LinearGradient(colors: [Daybook.paper, Daybook.paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 14)
                }
                .padding(.bottom, -14)
                .allowsHitTesting(false)
            }
    }

    @ViewBuilder private var content: some View {
        switch shownSegment {
        case .recap:
            ProgressRecap(open: { segment = $0 }, openDay: { selectedDay = HistoryDay(id: $0) }, logWeight: { showWeight = true })
        case .history:
            ProgressHistoryView(peptideID: $historyPeptide, openDay: { selectedDay = HistoryDay(id: $0) }, edit: edit)
        case .sites:
            ProgressSitesView(peptideID: $sitesPeptide, edit: edit)
        case .notes:
            ProgressNotesView()
        case .weight:
            ProgressWeightView { showWeight = true }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            DaybookTitle(title: "Progress", motif: .chart, titleID: "progress.title", showMotif: false)
            NavigationLink {
                MedalCollectionView()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "medal.fill")
                    Text(store.medals.earned.count, format: .number).font(.headline).monospacedDigit()
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge).fixedSize()
                .foregroundStyle(Daybook.cobalt)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .background(Daybook.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Daybook.edge, lineWidth: 0.7))
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Medals")
            .accessibilityValue("\(store.medals.earned.count) earned")
            .accessibilityIdentifier("progress.marks")
            AppIconButton(title: "Share protocol summary", symbol: "square.and.arrow.up", identifier: "progress.share-summary") { showSummary = true }
        }
    }

    private func edit(_ log: DoseLog) {
        guard let peptide = store.peptide(log.peptideID) else { return }
        editingDose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
    }
}

extension JournalStore {
    /// Search linked lots without including private sources in shared summaries.
    func matchingDoses(_ logs: [DoseLog], text: String) -> [DoseLog] {
        guard !text.isEmpty else { return logs }
        let vialIDs = Set(journal.vault.filter { $0.matches(text) }.map(\.id))
        let peptideIDs = Set(journal.protocolPeptides.filter { $0.name.localizedStandardContains(text) }.map(\.id))
        return logs.filter { log in
            if peptideIDs.contains(log.peptideID) || log.vialID.map(vialIDs.contains) == true { return true }
            return [log.spot?.title, log.spot?.shortTitle, log.site?.title, log.site?.shortTitle, log.note]
                .contains { $0?.localizedStandardContains(text) == true }
        }
    }
}

// MARK: - Shared Progress controls

/// Inline rounded search field with a clear button.
struct DaybookSearchField: View {
    var placeholder: String
    @Binding var text: String
    var identifier: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .focused(focus)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .foregroundStyle(Daybook.ink)
                .frame(minHeight: 48)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Daybook.muted)
                        .iconFrame(44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("\(identifier).clear")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 2)
        .daybookCard(raised: false, radius: DaybookChrome.search)
    }
}

/// Peptide filter: chips while they fit comfortably, otherwise a menu with a
/// checkmark on the current choice.
struct ProgressPeptideFilter: View {
    static let chipLimit = 5
    var peptides: [TrackedPeptide]
    @Binding var selection: UUID?
    var prefix: String
    var alwaysMenu = false

    var body: some View {
        if alwaysMenu || peptides.count > Self.chipLimit {
            menu
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    AlongChip(title: "All", selected: selection == nil, identifier: "\(prefix).all") { selection = nil }
                    ForEach(peptides) { peptide in
                        AlongChip(title: peptide.name, selected: selection == peptide.id, dot: peptide.displayColor, identifier: "\(prefix).\(peptide.name)") {
                            selection = selection == peptide.id ? nil : peptide.id
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private var menu: some View {
        let selected = peptides.first { $0.id == selection }
        return Menu {
            Picker("Peptide", selection: $selection) {
                Text("All peptides").tag(UUID?.none)
                ForEach(peptides) { peptide in Text(peptide.name).tag(UUID?.some(peptide.id)) }
            }
        } label: {
            HStack(spacing: 7) {
                if let selected { PeptideDot(color: selected.displayColor, size: 9) }
                Text(selected?.name ?? "All peptides")
                    .font(.system(.subheadline, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Daybook.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Daybook.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Daybook.edge))
            .contentShape(Capsule())
        }
        .accessibilityLabel("Peptide filter, \(selected?.name ?? "All peptides")")
        .accessibilityIdentifier("\(prefix).menu")
    }
}

// MARK: - Weekly summary

private struct WeeklySummarySheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Off every time the sheet opens or its days change, so details are only shared on purpose.
    @State private var includeNotes = false
    @State private var includeTimeline = false
    @State private var period = WeeklyProtocolSummary.Period.week
    @State private var selection: UUID?

    init(selection: UUID?) { _selection = State(initialValue: selection) }

    var body: some View {
        let journal = store.journal
        let summary = WeeklyProtocolSummary(peptides: journal.protocolPeptides, logs: journal.protocolLogs, journalNotes: journal.journalNotes,
                                            todayKey: store.todayKey, period: period, peptideID: selection)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        AppSegmentedPicker(options: WeeklyProtocolSummary.Period.allCases.map {
                            ($0, "\($0.rawValue) days", "summary.days.\($0.rawValue)")
                        }, selection: $period)
                        if journal.protocolPeptides.count > 1 {
                            ProgressPeptideFilter(peptides: journal.protocolPeptides, selection: $selection, prefix: "summary.filter", alwaysMenu: true)
                        }
                    }
                    WeeklySummaryCard(summary: summary)
                    SettingsGroup(title: "Also include", footer: "Shared as text, for your own records or an appointment. It isn’t medical advice.") {
                        SettingsToggle(title: "Every dose", detail: "Dates, amounts and sites", symbol: "list.bullet", first: true,
                                       identifier: "summary.timeline", isOn: $includeTimeline)
                        SettingsToggle(title: "Notes", detail: summary.noteCount == 0 ? "None in these days" : "\(summary.noteCount) in these days", symbol: "note.text",
                                       identifier: "progress.weekly-summary.include-notes", isOn: $includeNotes)
                            .disabled(summary.noteCount == 0)
                    }
                    SettingsGroup {
                        SettingsLink(title: "Make a PDF or CSV", symbol: "doc.text.fill", first: true, identifier: "summary.reports") { TrackerExportView() }
                    }
                }
                .onChange(of: period) { includeNotes = false; includeTimeline = false }
                .onChange(of: selection) { includeNotes = false; includeTimeline = false }
                .padding(20)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ShareLink(item: summary.exportText(includeNotes: includeNotes, includeTimeline: includeTimeline),
                          subject: Text("Along protocol summary (\(summary.dateRangeLabel))")) {
                    ShareButtonLabel(title: "Share summary")
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("progress.weekly-summary.share")
                .alongActionBar()
            }
            .appBackground()
            .navigationTitle("Protocol summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("progress.weekly-summary.done")
                }
            }
        }
        .alongSheet(detents: [.large])
    }
}
