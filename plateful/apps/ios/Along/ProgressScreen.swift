import SwiftUI

/// Progress: History · Sites · Notes · Weight. Opens on History and keeps the
/// chosen segment while the app is open.
struct ProgressScreen: View {
    enum Segment: String, Hashable { case history, sites, notes, weight }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(JournalStore.self) private var store
    @State private var segment: Segment = .history
    @State private var monthOffset = 0
    @State private var selectedPeptide: UUID?
    @State private var sitesPeptide: UUID?
    @State private var showAllAreas = false
    @State private var showWeight = false
    @State private var showSummary = false
    @State private var selectedDay: HistoryDay?
    @State private var editingDose: DoseSheet.Mode?
    @State private var query = ""
    @FocusState private var asking: Bool

    private struct HistoryDay: Identifiable { let id: String }
    private struct Answer { let topic: AskTopic; let text: String }

    private var today: String { store.todayKey }
    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var logs: [DoseLog] { store.journal.protocolLogs }
    private var historyLogs: [DoseLog] {
        logs.filter { selectedPeptide == nil || $0.peptideID == selectedPeptide }
            .sorted { $0.takenAt > $1.takenAt }
    }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var showsWeight: Bool { store.journal.showWeight }

    /// Weight is hidden entirely, not disabled, when the person turned it off.
    private var shownSegment: Segment { segment == .weight && !showsWeight ? .history : segment }

    private var segmentOptions: [(value: Segment, title: String, identifier: String)] {
        [(.history, "History", "progress.segment.history"),
         (.sites, "Sites", "progress.segment.sites"),
         (.notes, "Notes", "progress.segment.notes")]
            + (showsWeight ? [(Segment.weight, "Weight", "progress.segment.weight")] : [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    AppSegmentedPicker(options: segmentOptions, selection: Binding(get: { shownSegment }, set: { segment = $0 }))
                    switch shownSegment {
                    case .history:
                        historyContent
                    case .sites:
                        if peptides.isEmpty {
                            empty
                        } else {
                            if peptides.count > 1 {
                                ProgressPeptideFilter(peptides: peptides, selection: $sitesPeptide, prefix: "progress.sites.filter")
                            }
                            sitesSection
                        }
                    case .notes:
                        ProgressNotesView()
                    case .weight:
                        ProgressWeightView { showWeight = true }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .appBackground()
            .accessibilityHidden(selectedDay != nil || showWeight || showSummary || editingDose != nil)
            .navigationTitle("Progress")
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showWeight) { WeightLogSheet() }
        .sheet(isPresented: $showSummary) {
            WeeklySummarySheet(selection: shownSegment == .history ? selectedPeptide : shownSegment == .sites ? sitesPeptide : nil)
        }
        .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        .sheet(item: $selectedDay) { selection in
            CalendarDaySheet(dayKey: selection.id, today: today, selectedPeptide: selectedPeptide)
        }
        .onChange(of: store.progressSegmentRequest, initial: true) { _, request in
            guard let request, let value = Segment(rawValue: request) else { return }
            segment = value
            store.progressSegmentRequest = nil
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            DaybookTitle(title: "Progress", motif: .chart, titleID: "progress.title", showMotif: false)
            Button { showSummary = true } label: {
                Label("Share protocol summary", systemImage: "square.and.arrow.up")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Daybook.ink)
                    .frame(width: 44, height: 44)
                    .background(Daybook.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.6))
                    .shadow(color: Daybook.shade.opacity(0.06), radius: 5, y: 2)
                    .contentShape(Circle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("progress.share-summary")
        }
    }

    private var empty: some View {
        AppCard(padding: 22) {
            HStack(alignment: .top, spacing: 14) {
                SetupIconTile(icon: .symbol("chart.xyaxis.line"), size: 40)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing to chart yet").font(.headline).foregroundStyle(Daybook.ink)
                    Text("Log doses on Today. Marks, the calendar and pin-site patterns show up here.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: History

    @ViewBuilder private var historyContent: some View {
        askBar
        let answer = currentAnswer
        if let answer { answerCard(answer) }
        if peptides.isEmpty {
            empty
        } else {
            let matches = trimmedQuery.isEmpty ? [] : store.matchingDoses(historyLogs, text: trimmedQuery)
            // Matches move up under the search bar so they're visible above the keyboard.
            let searching = !trimmedQuery.isEmpty && (!matches.isEmpty || answer == nil)
            if searching { recentDoses(matches, searching: true) }
            VStack(alignment: .leading, spacing: 10) {
                if peptides.count > 1 {
                    ProgressPeptideFilter(peptides: peptides, selection: $selectedPeptide, prefix: "progress.history.filter")
                }
                calendar
            }
            if !searching { recentDoses(historyLogs, searching: false) }
            marksRow
        }
    }

    // MARK: Search or ask

    private var askBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            DaybookSearchField(placeholder: "Search or ask your log", text: $query, identifier: "progress.ask.field", focus: $asking)
            if asking && query.isEmpty {
                SetupFlowLayout(spacing: 8) {
                    quickAsk("Last dose", .lastLogged)
                    quickAsk("Last site", .lastSite)
                    quickAsk("Next due", .nextScheduled)
                    quickAsk("Stock", .inventory)
                }
            }
        }
    }

    private func quickAsk(_ title: String, _ topic: AskTopic) -> some View {
        Button {
            query = topic.example
            asking = false
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Daybook.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Daybook.sage, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("progress.ask.quick.\(topic.rawValue)")
    }

    /// A deterministic journal lookup: safety topics always answer, plain
    /// search words only filter the log.
    private var currentAnswer: Answer? {
        let input = trimmedQuery
        guard !input.isEmpty else { return nil }
        let topic = AskTopic.guide(input, after: nil)
        let firstWord = AskTopic.normalized(input).split(separator: " ").first.map(String.init) ?? ""
        let isQuestion = input.hasSuffix("?") || ["what", "when", "which", "where", "how", "why", "can", "should", "do", "does", "did", "is", "are"].contains(firstWord)
        guard topic != .unknown || isQuestion else { return nil }
        let mentioned = AskTopic.mentionedPeptide(in: input, journal: store.journal)
        return Answer(topic: topic, text: topic.reply(in: store.journal, at: max(store.referenceDate, .now), peptideID: mentioned ?? selectedPeptide))
    }

    private func answerCard(_ answer: Answer) -> some View {
        let urgent = answer.topic == .urgent
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: urgent ? "exclamationmark.triangle.fill" : "book.closed")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(urgent ? Color.red : Daybook.cobalt)
                .accessibilityHidden(true)
            Text(answer.text)
                .font(urgent ? .subheadline.weight(.semibold) : .subheadline)
                .foregroundStyle(Daybook.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("progress.ask.reply")
        }
        .padding(16)
        .daybookCard(fill: Daybook.sage, raised: false, radius: 18)
    }

    // MARK: Calendar

    private var adherence: ProtocolAdherence {
        ProtocolAdherence(peptides: peptides.filter { selectedPeptide == nil || $0.id == selectedPeptide },
                          logs: logs.filter { selectedPeptide == nil || $0.peptideID == selectedPeptide },
                          todayKey: today)
    }

    private var calendar: some View {
        let monthStart = monthAnchor
        let calendar = Calendar.current
        let days = DayIdentity.monthGrid(containing: monthStart, calendar: calendar)
        let taken = takenPeptides(on: Set(days))
        let skipped = Set(logs.filter {
            $0.status == .skipped && (selectedPeptide == nil || $0.peptideID == selectedPeptide)
        }.map(\.dayKey))
        let week = adherence
        return VStack(alignment: .leading, spacing: 14) {
            let headerLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            headerLayout {
                AppSectionTitle(title: monthStart.formatted(.dateTime.month(.wide).year()))
                HStack(spacing: 4) {
                    Button { monthOffset -= 1 } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("Previous month")
                    .accessibilityIdentifier("progress.month.prev")

                    Button { monthOffset = 0 } label: {
                        Text("Today")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(monthOffset == 0 ? Daybook.muted : Daybook.cobalt)
                            .padding(.horizontal, 10)
                            .frame(minWidth: 44, minHeight: 32)
                            .background(monthOffset == 0 ? Color.clear : Daybook.sage, in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("progress.month.today")

                    Button { monthOffset += 1 } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(monthOffset >= 0 ? Daybook.muted.opacity(0.4) : Daybook.ink)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .disabled(monthOffset >= 0)
                    .accessibilityLabel("Next month")
                    .accessibilityIdentifier("progress.month.next")
                }
            }
            .foregroundStyle(Daybook.ink)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Daybook.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 2)
                }
                ForEach(days, id: \.self) { key in
                    let inMonth = isInDisplayedMonth(key, monthStart)
                    Button { selectedDay = HistoryDay(id: key) } label: {
                        DayCell(key: key, today: today, fraction: fraction(on: key), inMonth: inMonth,
                                taken: taken[key] ?? [], hasSkipped: skipped.contains(key))
                    }
                    .buttonStyle(SetupPressStyle())
                    .disabled(!inMonth || key > today)
                    .accessibilityIdentifier("progress.day.\(key)")
                }
            }
            if week.scheduledThisWeek > 0 {
                Text("\(week.recordedThisWeek) of \(week.scheduledThisWeek) scheduled doses this week")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("progress.week-status")
            }
            calendarLegend
        }
        .padding(18)
        .daybookCard(radius: 22)
        .sensoryFeedback(.selection, trigger: monthOffset)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.calendar")
    }

    /// Peptides with a taken dose on each day, in protocol order, honouring the
    /// peptide filter. Colour is for recognition only.
    private func takenPeptides(on days: Set<String>) -> [String: [TrackedPeptide]] {
        var ids: [String: Set<UUID>] = [:]
        for log in logs where log.status == .taken && days.contains(log.dayKey) {
            ids[log.dayKey, default: []].insert(log.peptideID)
        }
        let shown = peptides.filter { selectedPeptide == nil || $0.id == selectedPeptide }
        return ids.mapValues { set in shown.filter { set.contains($0.id) } }
    }

    @ViewBuilder private var calendarLegend: some View {
        let active = peptides.filter { selectedPeptide == nil ? !$0.isPaused : $0.id == selectedPeptide }
        let limit = 6
        if !active.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Divider().overlay(Daybook.edge)
                SetupFlowLayout(spacing: 12) {
                    ForEach(active.prefix(limit)) { peptide in
                        HStack(spacing: 6) {
                            PeptideDot(color: peptide.displayColor)
                            Text(peptide.name).font(.caption.weight(.medium)).foregroundStyle(Daybook.ink).lineLimit(1)
                        }
                    }
                    if active.count > limit {
                        Text("+\(active.count - limit) more").font(.caption.weight(.medium)).foregroundStyle(Daybook.muted)
                    }
                }
            }
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Colour key: \(active.map(\.name).joined(separator: ", "))")
            .accessibilityIdentifier("progress.calendar.legend")
        }
    }

    // MARK: Recent doses and marks

    private func recentDoses(_ records: [DoseLog], searching: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: searching ? "Matching doses" : "Recent doses")
            if records.isEmpty {
                AppCard(padding: 18) {
                    Text(searching ? "No matching doses found." : "Doses you log appear here, including entries without notes.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(records.prefix(3).enumerated()), id: \.element.id) { index, log in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) { edit(log) }
                    }
                    if records.count > 3 {
                        Divider().overlay(Daybook.edge)
                        NavigationLink {
                            DoseHistoryView(initialPeptide: selectedPeptide, initialQuery: searching ? trimmedQuery : "", onEdit: edit)
                        } label: {
                            HStack {
                                Text(searching ? "See all \(records.count) matches" : "See all \(records.count) doses")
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
                        .accessibilityIdentifier("progress.history.see-all")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .daybookCard(radius: 22)
            }
        }
    }

    private func edit(_ log: DoseLog) {
        guard let peptide = store.peptide(log.peptideID) else { return }
        editingDose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
    }

    private var marksRow: some View {
        let items = ProgressMark.all(for: ProtocolAdherence(peptides: peptides, logs: logs, todayKey: today))
        let earned = items.filter(\.earned).count
        return NavigationLink {
            MarksDetailView()
        } label: {
            HStack(spacing: 8) {
                Text("Marks").font(.system(.headline, weight: .bold)).foregroundStyle(Daybook.ink)
                Spacer()
                Text("\(earned) of \(items.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Daybook.muted)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 52)
            .daybookCard(radius: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("progress.marks")
    }

    // MARK: Sites

    private var sitesSection: some View {
        let heat = ProtocolSchedule.spotHeat(logs: logs, peptideID: sitesPeptide, lastDays: 30, today: today)
        let areas = heat.areas
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Where you’ve injected")
                        .font(.system(.headline, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("Last 30 days")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Daybook.muted)
                }
                .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 10)
                // The same SceneKit body as the dose sheet's picker, read-only.
                InjectionSitePicker(
                    peptideName: sitesPeptide.flatMap(store.peptide)?.name ?? "All peptides",
                    heat: heat, lastSpot: nil, initial: nil, isReview: true,
                    onFinish: { _ in }, onCancel: {}
                )
                .id(sitesPeptide)
                .frame(minHeight: 460)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .daybookCard(radius: 22)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("progress.sites")
            if areas.isEmpty {
                AppCard(padding: 20) {
                    Text("Doses you log with a site appear here. Heat shows history only.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(areas.prefix(showAllAreas ? areas.count : 5).enumerated()), id: \.element.id) { index, use in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(use.title)
                                    .font(.system(.subheadline, weight: .semibold))
                                    .foregroundStyle(Daybook.ink)
                                Text("Last used \(use.lastUsed.formatted(.dateTime.month(.abbreviated).day()))")
                                    .font(.footnote)
                                    .foregroundStyle(Daybook.muted)
                                    .monospacedDigit()
                            }
                            Spacer()
                            Text("\(use.count)×")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Daybook.cobalt)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .frame(minWidth: 44)
                                .background(Daybook.sage, in: Capsule())
                        }
                        .padding(.vertical, 13)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(use.title), \(use.count) \(use.count == 1 ? "log" : "logs"), last used \(use.lastUsed.formatted(.dateTime.month(.wide).day()))")
                        .accessibilityIdentifier("progress.sites.area.\(use.areaID)")
                    }
                    if areas.count > 5 {
                        Divider().overlay(Daybook.edge)
                        Button(showAllAreas ? "Show fewer" : "Show all \(areas.count)") { showAllAreas.toggle() }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("progress.sites.show-all")
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
                .daybookCard(radius: 22)
            }
        }
    }

    private var monthAnchor: Date {
        let calendar = Calendar.current
        let base = DayIdentity.date(for: today) ?? .now
        return calendar.date(byAdding: .month, value: monthOffset, to: calendar.date(from: calendar.dateComponents([.year, .month], from: base))!) ?? base
    }

    private func isInDisplayedMonth(_ key: String, _ monthStart: Date) -> Bool {
        guard let date = DayIdentity.date(for: key) else { return false }
        return Calendar.current.isDate(date, equalTo: monthStart, toGranularity: .month)
    }

    private func fraction(on key: String) -> Double? {
        let due = store.slots(on: key).filter { !$0.isExtra && (selectedPeptide == nil || $0.peptide.id == selectedPeptide) }
        guard !due.isEmpty, key <= today else { return nil }
        return Double(due.filter(\.isTaken).count) / Double(due.count)
    }
}

private extension JournalStore {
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
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("\(identifier).clear")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 2)
        .daybookCard(raised: false, radius: 16)
    }
}

/// Peptide filter: chips while they fit comfortably, otherwise a menu with a
/// checkmark on the current choice.
struct ProgressPeptideFilter: View {
    var peptides: [TrackedPeptide]
    @Binding var selection: UUID?
    var prefix: String
    var alwaysMenu = false

    var body: some View {
        if alwaysMenu || peptides.count > 5 {
            menu
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    FilterChip(title: "All", selected: selection == nil) { selection = nil }
                        .accessibilityIdentifier("\(prefix).all")
                    ForEach(peptides) { peptide in
                        FilterChip(title: peptide.name, selected: selection == peptide.id, dot: peptide.displayColor) {
                            selection = selection == peptide.id ? nil : peptide.id
                        }
                        .accessibilityIdentifier("\(prefix).\(peptide.name)")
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

/// Title with a leading Cancel, for editing sheets that have no navigation bar.
struct DaybookSheetHeader: View {
    var title: String
    var cancelIdentifier: String
    var cancel: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(.headline).foregroundStyle(Daybook.ink)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 92)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: cancel) {
                    Text("Cancel")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(SetupTheme.tile, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier(cancelIdentifier)
                Spacer()
            }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 8)
    }
}

// MARK: - Marks

private struct ProgressMark: Identifiable {
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var earned: Bool

    static func all(for stats: ProtocolAdherence) -> [ProgressMark] {
        [
            ProgressMark(id: "first", title: "First log", detail: "First dose recorded", symbol: "checkmark.seal", earned: stats.totalTakenDoses >= 1),
            ProgressMark(id: "week-on-plan", title: "First week on plan", detail: "All scheduled doses logged in a week", symbol: "seal", earned: stats.weeksOnPlan >= 1),
            ProgressMark(id: "ten-doses", title: "10 doses", detail: "10 doses recorded", symbol: "book.closed", earned: stats.totalTakenDoses >= 10),
            ProgressMark(id: "sites", title: "4 pin sites", detail: "4 different pin sites logged", symbol: "mappin.and.ellipse", earned: stats.distinctPinSites >= 4),
            ProgressMark(id: "four-weeks", title: "4 weeks recorded", detail: "Recorded across 4 weeks", symbol: "calendar", earned: stats.weeksRecorded >= 4),
            ProgressMark(id: "thirty-days", title: "30 days logged", detail: "Logged on 30 days", symbol: "star.circle", earned: stats.distinctLoggedDays >= 30)
        ]
    }
}

private struct MarksDetailView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stats = ProtocolAdherence(peptides: store.journal.protocolPeptides, logs: store.journal.protocolLogs, todayKey: store.todayKey)
        let items = ProgressMark.all(for: stats)
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ProtocolAdherenceCard(adherence: stats)
                AppSectionTitle(title: "Marks", trailing: "\(items.filter(\.earned).count) of \(items.count)")
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(items) { mark in cell(mark) }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .accessibilityIdentifier("progress.marks.detail")
        .navigationTitle("Marks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func cell(_ mark: ProgressMark) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: mark.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(mark.earned ? Daybook.cobalt : Daybook.muted)
                    .frame(width: 32, height: 32)
                    .background(mark.earned ? Daybook.surface : Daybook.sage.opacity(0.6), in: Circle())
                Spacer(minLength: 0)
                if mark.earned {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Daybook.cobalt)
                        .accessibilityHidden(true)
                }
            }
            Text(mark.title)
                .font(.system(.subheadline, weight: .bold))
                .foregroundStyle(Daybook.ink)
            Text(mark.detail)
                .font(.caption)
                .foregroundStyle(Daybook.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        .daybookCard(fill: mark.earned ? Daybook.sage : Daybook.surface, raised: mark.earned, radius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(mark.earned ? Daybook.cobalt.opacity(0.22) : .clear, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mark.title), \(mark.earned ? "earned" : "still ahead"). \(mark.detail)")
    }
}

// MARK: - Weekly summary

private struct WeeklySummarySheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Off every time the sheet opens, so notes are only shared on purpose.
    @State private var includeNotes = false
    @State private var period = WeeklyProtocolSummary.Period.week
    @State private var selection: UUID?

    init(selection: UUID?) { _selection = State(initialValue: selection) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    AppSegmentedPicker(options: WeeklyProtocolSummary.Period.allCases.map {
                        ($0, "\($0.rawValue) days", "summary.days.\($0.rawValue)")
                    }, selection: $period)
                    if !store.journal.protocolPeptides.isEmpty {
                        ProgressPeptideFilter(peptides: store.journal.protocolPeptides, selection: $selection,
                                              prefix: "summary.filter", alwaysMenu: true)
                    }
                    WeeklySummaryCard(summary: WeeklyProtocolSummary(peptides: store.journal.protocolPeptides,
                                                                 logs: store.journal.protocolLogs,
                                                                 journalNotes: store.journal.journalNotes,
                                                                 todayKey: store.todayKey, period: period, peptideID: selection),
                                      includeNotes: $includeNotes)
                        .id(period)
                }
                .onChange(of: period) { includeNotes = false }
                .onChange(of: selection) { includeNotes = false }
                .padding(20)
            }
            .scrollIndicators(.hidden)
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

// MARK: - Calendar and history

private struct DayCell: View {
    var key: String
    var today: String
    var fraction: Double?
    var inMonth: Bool
    /// Peptides with a taken dose this day, in protocol order.
    var taken: [TrackedPeptide] = []
    var hasSkipped = false
    private static let maximumDots = 3

    var body: some View {
        let day = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day())
        let shown = inMonth ? taken : []
        let isToday = key == today && inMonth
        let hasTaken = !shown.isEmpty
        VStack(spacing: 3) {
            DoseRing(
                fraction: inMonth ? fraction : nil,
                lineWidth: isToday ? 2.8 : 2.4,
                tint: isToday || hasTaken ? Daybook.cobalt : Daybook.ink
            ) {
                Text(day)
                    .font(.system(size: 11, weight: isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        inMonth
                            ? (isToday ? Daybook.cobalt : (key > today ? Daybook.muted : Daybook.ink))
                            : SetupTheme.disabled
                    )
            }
            .frame(width: 30, height: 30)
            .background(isToday ? Daybook.sage.opacity(0.85) : Color.clear, in: Circle())

            HStack(spacing: 2.5) {
                if hasSkipped && inMonth {
                    Image(systemName: "minus").font(.system(size: 7, weight: .bold)).foregroundStyle(Daybook.muted)
                }
                ForEach(shown.prefix(Self.maximumDots)) { PeptideDot(color: $0.displayColor, size: 5) }
                if shown.count > Self.maximumDots {
                    Text("+").font(.system(size: 8, weight: .bold)).foregroundStyle(Daybook.muted)
                }
            }
            .frame(height: 7)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .opacity(inMonth ? 1 : 0.32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(for: shown))
    }

    private func label(for shown: [TrackedPeptide]) -> String {
        let date = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide))
        var description = date
        if !shown.isEmpty { description += ", \(shown.map(\.name).joined(separator: ", ")) taken" }
        if hasSkipped { description += ", skipped dose" }
        return description
    }
}

struct FilterChip: View {
    var title: String
    var selected: Bool
    var dot: PeptideColor? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot {
                    PeptideDot(color: dot, size: 8)
                        .overlay(Circle().strokeBorder(selected ? Daybook.onCobalt.opacity(0.9) : .clear, lineWidth: 1.25))
                }
                Text(title).font(.system(.subheadline, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.ink)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(selected ? Daybook.cobalt : Daybook.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Daybook.cobalt : Daybook.edge))
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct DoseHistoryRow: View {
    @Environment(JournalStore.self) private var store
    var log: DoseLog
    var peptide: TrackedPeptide?
    var inCalendar = false
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) { content }
            .buttonStyle(SetupPressStyle())
            .accessibilityHint("Edit this dose record")
            .accessibilityIdentifier((inCalendar ? "progress.day-entry." : "progress.entry.") + log.id.uuidString)
    }

    private var content: some View {
        let statusLine = [
            "\(log.status == .taken ? "Taken" : "Skipped") · \(log.takenAt.formatted(date: .omitted, time: .shortened))",
            log.status == .taken ? log.spot?.shortTitle ?? log.site?.shortTitle : nil,
            log.scheduledTime == nil ? "Extra" : nil
        ]
            .compactMap { $0 }
            .joined(separator: " · ")

        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 7) {
                        if let peptide { PeptideDot(color: peptide.displayColor, size: 9) }
                        Text(peptide?.name ?? "Peptide")
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Daybook.ink)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if log.status == .taken, let amount = log.amountText, !amount.isEmpty {
                        Text(amount)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Daybook.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Daybook.sage, in: Capsule())
                    }
                    if !inCalendar {
                        Text(DayIdentity.formatted(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.month(.abbreviated).day()))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                            .monospacedDigit()
                    }
                }

                Text(statusLine)
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .monospacedDigit()
                    .lineLimit(inCalendar ? 2 : 1)

                if let id = log.vialID, let vial = store.vial(id) {
                    Text("Vial · \(vial.linkTitle)")
                        .font(.caption.weight(.medium)).foregroundStyle(Daybook.cobalt)
                }
                if !log.note.isEmpty {
                    Text(log.note)
                        .font(.caption)
                        .foregroundStyle(Daybook.ink.opacity(0.85))
                        .lineLimit(inCalendar ? nil : 1)
                        .fixedSize(horizontal: false, vertical: inCalendar)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct CalendarDaySheet: View {
    let dayKey: String
    let today: String
    let selectedPeptide: UUID?
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editingDose: DoseSheet.Mode?

    private var entries: [DoseLog] {
        store.journal.protocolLogs
            .filter { $0.dayKey == dayKey && (selectedPeptide == nil || $0.peptideID == selectedPeptide) }
            .sorted { $0.takenAt > $1.takenAt }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let unrecorded = store.slots(on: dayKey).filter { slot in
                        dayKey <= today && !slot.isExtra && slot.log == nil
                            && (selectedPeptide == nil || selectedPeptide == slot.peptide.id)
                    }
                    if !unrecorded.isEmpty {
                        AppSectionTitle(title: "Scheduled · no record")
                        VStack(spacing: 0) {
                            ForEach(unrecorded) { slot in
                                Button { editingDose = .slot(slot) } label: {
                                    HStack(spacing: 10) {
                                        PeptideDot(color: slot.peptide.displayColor)
                                        Text(slot.peptide.name).font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text(slot.time?.text ?? "").font(.subheadline.monospacedDigit())
                                        Image(systemName: "plus.circle").foregroundStyle(Daybook.cobalt)
                                    }
                                    .foregroundStyle(Daybook.ink).frame(minHeight: 52)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityHint("Record this scheduled entry")
                                .accessibilityIdentifier("progress.unlogged.\(slot.id)")
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                    }
                    if entries.isEmpty && unrecorded.isEmpty {
                        AppCard(padding: 18) {
                            Text("No doses recorded for this day.")
                                .font(.subheadline)
                                .foregroundStyle(Daybook.muted)
                        }
                    } else if !entries.isEmpty {
                        if !unrecorded.isEmpty { AppSectionTitle(title: "Recorded") }
                        VStack(spacing: 0) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, log in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID), inCalendar: true) {
                                    guard let peptide = store.peptide(log.peptideID) else { return }
                                    editingDose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .daybookCard(radius: 22)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                if dayKey <= today && !store.journal.protocolPeptides.isEmpty {
                    SetupPrimaryButton(title: "Log an extra dose", symbol: "plus", identifier: "progress.day.log") {
                        editingDose = .extra(dayKey: dayKey)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(Daybook.paper)
                }
            }
            .appBackground()
            .navigationTitle(DayIdentity.formatted(key: dayKey, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        }
        .alongSheet(detents: [.medium, .large])
    }
}

/// The full logbook, pushed from Recent doses. The parent screen owns the
/// dose editor.
private struct DoseHistoryView: View {
    let initialPeptide: UUID?
    let initialQuery: String
    let onEdit: (DoseLog) -> Void
    @Environment(JournalStore.self) private var store
    @State private var filter: UUID?
    @State private var query = ""
    @State private var loaded = false

    private struct SectionGroup: Identifiable {
        let id: String
        let title: String
        var logs: [DoseLog]
    }

    private var sections: [SectionGroup] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = store.todayKey
        let yesterday = ProtocolSchedule.key(today, adding: -1)
        let logs = store.matchingDoses(store.journal.protocolLogs, text: trimmed)
            .filter { filter == nil || $0.peptideID == filter }
            .sorted { $0.takenAt > $1.takenAt }
        var groups: [SectionGroup] = []
        var positions: [String: Int] = [:]
        for log in logs {
            let id: String
            let title: String
            if log.dayKey == today {
                (id, title) = ("today", "Today")
            } else if log.dayKey == yesterday {
                (id, title) = ("yesterday", "Yesterday")
            } else {
                id = String(log.dayKey.prefix(7))
                title = DayIdentity.formatted(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.month(.wide).year())
            }
            if let index = positions[id] {
                groups[index].logs.append(log)
            } else {
                positions[id] = groups.count
                groups.append(SectionGroup(id: id, title: title, logs: [log]))
            }
        }
        return groups
    }

    var body: some View {
        let groups = sections
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if store.journal.protocolPeptides.count > 1 {
                    ProgressPeptideFilter(peptides: store.journal.protocolPeptides, selection: $filter, prefix: "progress.history.sheet.filter")
                }
                if groups.isEmpty {
                    AppCard(padding: 20) {
                        Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                             ? "No doses recorded for this filter."
                             : "No matching doses found.")
                            .font(.subheadline)
                            .foregroundStyle(Daybook.muted)
                    }
                }
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: group.title, trailing: "\(group.logs.count)")
                        VStack(spacing: 0) {
                            ForEach(Array(group.logs.enumerated()), id: \.element.id) { index, log in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) { onEdit(log) }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .daybookCard(radius: 22)
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .appBackground()
        .navigationTitle("Dose history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search peptide, site, or note")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            filter = initialPeptide
            query = initialQuery
        }
    }
}

// MARK: - Weight entry

/// Log a weigh-in, or correct an existing one.
struct WeightLogSheet: View {
    var editing: WeightEntry? = nil
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now
    @State private var unit: WeightUnit = .kg
    @State private var loaded = false
    @State private var saveFeedback = 0
    @ScaledMetric(relativeTo: .title) private var weightSize: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            DaybookSheetHeader(title: editing == nil ? "Log weight" : "Edit weigh-in", cancelIdentifier: "progress.weight.close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SetupUnitToggle(left: "kg", right: "lb", isRight: Binding(get: { unit == .lb }, set: { changeUnit($0 ? .lb : .kg) }))
                        .frame(maxWidth: 240)
                    HStack(spacing: 10) {
                        TextField("Weight", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.system(size: weightSize, weight: .bold).monospacedDigit())
                            .foregroundStyle(Daybook.ink)
                            .accessibilityIdentifier("progress.weight.value")
                        Text(unit.rawValue)
                            .font(.headline)
                            .foregroundStyle(Daybook.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 60)
                    .daybookCard(radius: 18)
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                    if dayTaken {
                        Text("You already have a weigh-in on that day. Choose another date, or edit that entry.")
                            .font(.footnote)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            SetupPrimaryButton(title: editing == nil ? "Save weight" : "Save changes", enabled: parsed != nil && !dayTaken,
                               identifier: "progress.weight.save", action: save)
                .padding(.horizontal, 22).padding(.vertical, 12)
                .background(Daybook.paper)
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.medium, .large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            unit = store.journal.weightUnit
            if let editing {
                text = formatted(editing.kilograms, in: unit)
                date = min(DayIdentity.displayDate(key: editing.dateKey, rawDate: editing.date), .now)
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
              store.updateJournal({ journal in
                  guard let index = journal.weights.firstIndex(where: { $0.id == entry.id }) else { return }
                  journal.weights[index].date = date
                  journal.weights[index].dateKey = key
                  journal.weights[index].kilograms = kilograms
              }) else { return false }
        store.showToast("Weight record saved")
        return true
    }
}
