import Charts
import SwiftUI

/// Progress: History · Weight · Sites · Notes. Opens on History and keeps the
/// chosen segment while the app is open.
struct ProgressScreen: View {
    enum Segment: String, Hashable { case history, weight, sites, notes }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(JournalStore.self) private var store
    @State private var segment: Segment = .history
    @State private var monthOffset = 0
    @State private var selectedPeptide: UUID?
    @State private var sitesPeptide: UUID?
    @State private var showAllAreas = false
    @State private var showWeight = false

    @State private var selectedDay: HistoryDay?
    @State private var showAllHistory = false
    @State private var editingDose: DoseSheet.Mode?
    @State private var editingPeptide: PeptideEditor.Mode?
    @State private var includeSummaryNotes = false

    private struct HistoryDay: Identifiable { let id: String }

    private var today: String { store.todayKey }
    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var logs: [DoseLog] { store.journal.protocolLogs }
    private var historyLogs: [DoseLog] {
        logs.filter { selectedPeptide == nil || $0.peptideID == selectedPeptide }
            .sorted { $0.takenAt > $1.takenAt }
    }
    private var showsWeight: Bool { store.journal.showWeight }

    /// Weight is hidden entirely, not disabled, when the person turned it off.
    private var shownSegment: Segment { segment == .weight && !showsWeight ? .history : segment }

    private var segmentOptions: [(value: Segment, title: String, identifier: String)] {
        [(.history, "History", "progress.segment.history")]
            + (showsWeight ? [(Segment.weight, "Weight", "progress.segment.weight")] : [])
            + [(.sites, "Sites", "progress.segment.sites"), (.notes, "Notes", "progress.segment.notes")]
    }

    private func selectSegment(_ target: Segment) {
        if reduceMotion {
            segment = target
        } else {
            withAnimation(DaybookMotion.out(0.18)) { segment = target }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                AppSegmentedPicker(options: segmentOptions, selection: Binding(get: { shownSegment }, set: { segment = $0 }))
                    .tutorialTarget(.progress)
                switch shownSegment {
                case .history:
                    if peptides.isEmpty {
                        empty
                    } else {
                        peptideChips(selection: $selectedPeptide, prefix: "progress.history.filter")
                        calendar
                        history
                        marksSection
                        weeklySummarySection
                        batchSection
                    }
                    if showsWeight {
                        ProgressWeightView(mode: .overview { selectSegment(.weight) })
                    }
                case .weight:
                    ProgressWeightView(mode: .detail { showWeight = true })
                case .sites:
                    if peptides.isEmpty {
                        empty
                    } else {
                        peptideChips(selection: $sitesPeptide, prefix: "progress.sites.filter")
                        siteInsightSection
                        sitesSection
                    }
                case .notes:
                    ProgressNotesView()
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .accessibilityHidden(selectedDay != nil || showWeight || showAllHistory || editingDose != nil || editingPeptide != nil)
        .sheet(isPresented: $showWeight) { WeightLogSheet() }
        .sheet(isPresented: $showAllHistory) { DoseHistorySheet(initialPeptide: selectedPeptide) }
        .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        .sheet(item: $editingPeptide) { PeptideEditor(mode: $0) }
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
            Menu {
                Toggle("Show weight chart", isOn: Binding(
                    get: { showsWeight },
                    set: { enabled in store.updateJournal { $0.showWeight = enabled } }
                ))
            } label: {
                Label("Customize Progress", systemImage: "slider.horizontal.3")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Daybook.ink)
                    .frame(width: 44, height: 44)
                    .background(Daybook.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.6))
                    .shadow(color: Daybook.shade.opacity(0.06), radius: 5, y: 2)
                    .contentShape(Circle())
            }
            .accessibilityIdentifier("progress.customize")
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

    private var adherence: ProtocolAdherence {
        ProtocolAdherence(peptides: peptides, logs: logs, todayKey: today)
    }

    private var weeklySummary: WeeklyProtocolSummary {
        WeeklyProtocolSummary(
            peptides: peptides,
            logs: logs,
            journalNotes: store.journal.journalNotes,
            todayKey: today
        )
    }

    private var weeklySummarySection: some View {
        WeeklySummaryCard(summary: weeklySummary, includeNotes: $includeSummaryNotes)
    }

    private func marks(for stats: ProtocolAdherence) -> [ProgressMark] {
        [
            ProgressMark(id: "first", title: "First log", detail: "First dose recorded", symbol: "checkmark.seal", earned: stats.totalTakenDoses >= 1),
            ProgressMark(id: "week-on-plan", title: "First week on plan", detail: "All scheduled doses logged in a week", symbol: "seal", earned: stats.weeksOnPlan >= 1 || stats.distinctLoggedDays >= 7),
            ProgressMark(id: "ten-doses", title: "10 doses", detail: "10 doses recorded", symbol: "book.closed", earned: stats.totalTakenDoses >= 10),
            ProgressMark(id: "sites", title: "4 pin sites", detail: "4 different pin sites logged", symbol: "mappin.and.ellipse", earned: stats.distinctPinSites >= 4),
            ProgressMark(id: "four-weeks", title: "4 weeks recorded", detail: "Recorded across 4 weeks", symbol: "calendar", earned: stats.weeksRecorded >= 4),
            ProgressMark(id: "thirty-days", title: "30 days logged", detail: "Logged on 30 days", symbol: "star.circle", earned: stats.distinctLoggedDays >= 30)
        ]
    }

    private var marksSection: some View {
        let stats = adherence
        let items = marks(for: stats)
        let earnedCount = items.filter(\.earned).count
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Marks", trailing: "\(earnedCount) of \(items.count)")
            ProtocolAdherenceCard(adherence: stats)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(items) { mark in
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
                            .font(.system(.subheadline, design: .serif))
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
        }
        .accessibilityIdentifier("progress.marks")
    }

    private var siteInsightSection: some View {
        let insight = SiteRotationInsight.build(logs: logs, peptideID: sitesPeptide)
        return VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Pin sites")
            AppCard(padding: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(insight.headline)
                        .font(.system(.headline, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                    Text(insight.detail)
                        .font(.subheadline)
                        .foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if !insight.regionCounts.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            let maxCount = max(insight.regionCounts.first?.count ?? 1, 1)
                            ForEach(Array(insight.regionCounts.prefix(4))) { row in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(row.region)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(Daybook.ink)
                                        Spacer()
                                        Text("\(row.count)")
                                            .font(.subheadline.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(Daybook.muted)
                                    }
                                    GeometryReader { proxy in
                                        ZStack(alignment: .leading) {
                                            Capsule()
                                                .fill(Daybook.sage)
                                            Capsule()
                                                .fill(Daybook.cobalt)
                                                .frame(width: max(8, proxy.size.width * CGFloat(row.count) / CGFloat(maxCount)))
                                        }
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .accessibilityIdentifier("progress.site-insight")
        }
    }

    private var calendar: some View {
        let monthStart = monthAnchor
        let calendar = Calendar.current
        let days = DayIdentity.monthGrid(containing: monthStart, calendar: calendar)
        let taken = takenPeptides(on: Set(days))
        let skipped = Set(logs.filter {
            $0.status == .skipped && (selectedPeptide == nil || $0.peptideID == selectedPeptide)
        }.map(\.dayKey))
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
        let active = peptides.filter { !$0.isPaused }
        if !active.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Divider().overlay(Daybook.edge)
                SetupFlowLayout(spacing: 12) {
                    ForEach(active) { peptide in
                        HStack(spacing: 6) {
                            PeptideDot(color: peptide.displayColor)
                            Text(peptide.name).font(.caption.weight(.medium)).foregroundStyle(Daybook.ink).lineLimit(1)
                        }
                        .opacity(selectedPeptide == nil || selectedPeptide == peptide.id ? 1 : 0.35)
                    }
                }
            }
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Colour key: \(active.map(\.name).joined(separator: ", "))")
            .accessibilityIdentifier("progress.calendar.legend")
        }
    }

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
                .frame(minHeight: 560)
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

    private var batchSection: some View {
        let batches = peptides.filter { $0.batchExpiryKey != nil }
        return Group {
            if !batches.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    AppSectionTitle(title: "Batch expiry")
                    ForEach(batches) { peptide in
                        let offset = peptide.batchExpiryOffset(from: today)
                        Button {
                            editingPeptide = .edit(peptide)
                        } label: {
                            AppCard(padding: 16) {
                                HStack(spacing: 10) {
                                    PeptideDot(color: peptide.displayColor, size: 9)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(peptide.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                                        Text(peptide.batchExpirySummary ?? "")
                                            .font(.caption).foregroundStyle(Daybook.muted)
                                            .monospacedDigit()
                                    }
                                    Spacer(minLength: 8)
                                    Text(batchLabel(offset))
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(batchColor(offset))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(batchPillFill(offset), in: Capsule())
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Daybook.muted)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityHint("Edit peptide batch date")
                    }
                }
                .accessibilityIdentifier("progress.batches")
            }
        }
    }

    private func batchLabel(_ offset: Int?) -> String {
        guard let offset else { return "" }
        if offset > 1 { return "In \(offset) days" }
        if offset == 1 { return "Tomorrow" }
        if offset == 0 { return "Today" }
        if offset == -1 { return "Yesterday" }
        return "\(abs(offset)) days ago"
    }

    private func batchColor(_ offset: Int?) -> Color {
        guard let offset else { return Daybook.muted }
        if offset < 0 {
            return Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.90, green: 0.67, blue: 0.36, alpha: 1)
                    : UIColor(red: 0.60, green: 0.35, blue: 0.08, alpha: 1)
            })
        }
        if offset <= 7 { return Daybook.ink }
        return Daybook.muted
    }

    private func batchPillFill(_ offset: Int?) -> Color {
        guard let offset else { return Daybook.sage.opacity(0.75) }
        if offset < 0 { return batchColor(offset).opacity(0.14) }
        return Daybook.sage.opacity(0.85)
    }

    private func peptideChips(selection: Binding<UUID?>, prefix: String) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                FilterChip(title: "All", selected: selection.wrappedValue == nil) { selection.wrappedValue = nil }
                    .accessibilityIdentifier("\(prefix).all")
                ForEach(peptides) { peptide in
                    FilterChip(title: peptide.name, selected: selection.wrappedValue == peptide.id, dot: peptide.displayColor) {
                        selection.wrappedValue = selection.wrappedValue == peptide.id ? nil : peptide.id
                    }
                    .accessibilityIdentifier("\(prefix).\(peptide.name)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var history: some View {
        let records = historyLogs
        let recent = Array(records.prefix(4))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent doses")
                    .font(.system(.headline, weight: .semibold))
                    .foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !records.isEmpty {
                    Button { showAllHistory = true } label: {
                        Text("See all")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("progress.history.see-all")
                }
            }
            if records.isEmpty {
                AppCard(padding: 18) {
                    Text("Doses you log appear here, including entries without notes.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, log in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        historyRow(log)
                    }
                    if records.count > 4 {
                        Divider().overlay(Daybook.edge)
                        Button { showAllHistory = true } label: {
                            HStack {
                                Text("See all \(records.count) doses")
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
                        .accessibilityIdentifier("progress.history.see-all.footer")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .daybookCard(radius: 22)
            }
        }
    }

    private func historyRow(_ log: DoseLog) -> some View {
        DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) {
            guard let peptide = store.peptide(log.peptideID) else { return }
            editingDose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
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

private struct ProgressMark: Identifiable {
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var earned: Bool
}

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
            log.spot?.shortTitle ?? log.site?.shortTitle,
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
                    if let amount = log.amountText, !amount.isEmpty {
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
                    if entries.isEmpty {
                        AppCard(padding: 18) {
                            Text("No doses recorded for this day.")
                                .font(.subheadline)
                                .foregroundStyle(Daybook.muted)
                        }
                    } else {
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

                    if dayKey <= today && !store.journal.protocolPeptides.isEmpty {
                        SetupPrimaryButton(title: "Log a dose", symbol: "plus", identifier: "progress.day.log") {
                            editingDose = .extra(dayKey: dayKey)
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle(DayIdentity.formatted(key: dayKey, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }
}

private struct DoseHistorySheet: View {
    let initialPeptide: UUID?
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var filter: UUID?
    @State private var query = ""
    @State private var editingDose: DoseSheet.Mode?
    @State private var loaded = false

    private struct SectionGroup: Identifiable {
        let id: String
        let title: String
        let logs: [DoseLog]
    }

    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var today: String { store.todayKey }
    private var yesterday: String? { ProtocolSchedule.key(today, adding: -1) }

    private var filteredLogs: [DoseLog] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.journal.protocolLogs
            .filter { log in
                if let filter, log.peptideID != filter { return false }
                guard !trimmed.isEmpty else { return true }
                let peptideName = store.peptide(log.peptideID)?.name ?? ""
                let siteText = log.spot?.title ?? log.site?.title ?? ""
                return peptideName.localizedCaseInsensitiveContains(trimmed)
                    || siteText.localizedCaseInsensitiveContains(trimmed)
                    || log.note.localizedCaseInsensitiveContains(trimmed)
            }
            .sorted { $0.takenAt > $1.takenAt }
    }

    private var sections: [SectionGroup] {
        var order: [String] = []
        var titles: [String: String] = [:]
        var buckets: [String: [DoseLog]] = [:]
        for log in filteredLogs {
            let bucketID: String
            let title: String
            if log.dayKey == today {
                bucketID = "0-today"
                title = "Today"
            } else if let yesterday, log.dayKey == yesterday {
                bucketID = "1-yesterday"
                title = "Yesterday"
            } else {
                let monthKey = String(log.dayKey.prefix(7))
                bucketID = "2-\(monthKey)"
                title = DayIdentity.formatted(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.month(.wide).year())
            }
            if buckets[bucketID] == nil {
                order.append(bucketID)
                titles[bucketID] = title
            }
            buckets[bucketID, default: []].append(log)
        }
        return order.compactMap { id in
            guard let logs = buckets[id], let title = titles[id] else { return nil }
            return SectionGroup(id: id, title: title, logs: logs)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !peptides.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                FilterChip(title: "All", selected: filter == nil) { filter = nil }
                                    .accessibilityIdentifier("progress.history.sheet.filter.all")
                                ForEach(peptides) { peptide in
                                    FilterChip(title: peptide.name, selected: filter == peptide.id, dot: peptide.displayColor) {
                                        filter = filter == peptide.id ? nil : peptide.id
                                    }
                                    .accessibilityIdentifier("progress.history.sheet.filter.\(peptide.name)")
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                    }

                    let groups = sections
                    if groups.isEmpty {
                        AppCard(padding: 20) {
                            Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                 ? "No doses recorded for this filter."
                                 : "No matching doses found.")
                                .font(.subheadline)
                                .foregroundStyle(Daybook.muted)
                        }
                    } else {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 10) {
                                    AppSectionTitle(title: group.title, trailing: "\(group.logs.count)")
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.logs.enumerated()), id: \.element.id) { index, log in
                                            if index > 0 { Divider().overlay(Daybook.edge) }
                                            DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) {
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
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Dose history")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search peptide, site, or note")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("progress.history.sheet.done")
                }
            }
            .sheet(item: $editingDose) { DoseSheet(mode: $0) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            filter = initialPeptide
        }
    }
}

struct WeightLogSheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now
    @State private var unit: WeightUnit = .kg
    @State private var saveFeedback = 0
    @ScaledMetric(relativeTo: .title) private var weightSize: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Log weight").font(.headline).foregroundStyle(Daybook.ink)
                HStack {
                    Spacer()
                    SheetCloseButton(identifier: "progress.weight.close") { dismiss() }
                }
            }
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SetupUnitToggle(left: "kg", right: "lb", isRight: Binding(get: { unit == .lb }, set: { unit = $0 ? .lb : .kg }))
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
                }
                .padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            SetupPrimaryButton(title: "Save weight", enabled: parsed != nil, identifier: "progress.weight.save") {
                if let parsed, store.addWeight(value: parsed, unit: unit, date: date) {
                    saveFeedback += 1
                    dismiss()
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Daybook.paper)
        }
        .appBackground()
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear { unit = store.journal.weightUnit }
    }

    private var parsed: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value.isFinite else { return nil }
        let kg = unit.kilograms(value)
        guard kg > 0 && kg <= 500 else { return nil }
        return value
    }
}
