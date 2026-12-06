import Charts
import SwiftUI

/// Progress: Weight · History · Sites · Notes. Opens on History and keeps the
/// chosen segment while the app is open.
struct ProgressScreen: View {
    enum Segment: String, Hashable { case weight, history, sites, notes }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(JournalStore.self) private var store
    @State private var segment: Segment = .history
    @State private var monthOffset = 0
    @State private var selectedPeptide: UUID?
    @State private var sitesPeptide: UUID?
    @State private var showAllAreas = false
    @State private var showWeight = false

    @State private var selectedDay: HistoryDay?
    @State private var historyLimit = 20
    @ScaledMetric(relativeTo: .largeTitle) private var streakFigure: CGFloat = 40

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
        (showsWeight ? [(Segment.weight, "Weight", "progress.segment.weight")] : [])
            + [(.history, "History", "progress.segment.history"), (.sites, "Sites", "progress.segment.sites"), (.notes, "Notes", "progress.segment.notes")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                AppSegmentedPicker(options: segmentOptions, selection: Binding(get: { shownSegment }, set: { segment = $0 }))
                switch shownSegment {
                case .weight:
                    ProgressWeightView(mode: .detail { showWeight = true })
                case .history:
                    if showsWeight {
                        ProgressWeightView(mode: .overview { segment = .weight })
                    }
                    if peptides.isEmpty {
                        empty
                    } else {
                        calendar
                        history
                        marksSection
                        batchSection
                    }
                case .sites:
                    if peptides.isEmpty {
                        empty
                    } else {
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
        .accessibilityHidden(selectedDay != nil || showWeight)
        .sheet(isPresented: $showWeight) { WeightLogSheet() }
        .sheet(item: $selectedDay) { selection in
            let entries = historyLogs.filter { $0.dayKey == selection.id }
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if entries.isEmpty {
                            Text("No doses recorded for this day.").foregroundStyle(SetupTheme.muted)
                        }
                        ForEach(entries) { log in DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID), inCalendar: true) }
                    }.padding(20)
                }
                .navigationTitle(DayIdentity.formatted(key: selection.id, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { selectedDay = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: selectedPeptide) { _, _ in historyLimit = 20 }
        .onChange(of: store.progressSegmentRequest, initial: true) { _, request in
            guard let request, let value = Segment(rawValue: request) else { return }
            segment = value
            store.progressSegmentRequest = nil
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            DaybookTitle(title: "Progress", motif: .chart, titleID: "progress.title")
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
                    .contentShape(Circle())
            }
            .accessibilityIdentifier("progress.customize")
        }
    }

    private var empty: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nothing to chart yet").font(.headline).foregroundStyle(SetupTheme.ink)
                Text("Log doses on Today. Marks, the calendar and pin-site patterns show up here.")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted)
            }
        }
    }

    private var loggedDays: Set<String> {
        Set(logs.filter { $0.status == .taken }.map(\.dayKey))
    }

    /// Consecutive days with a recorded dose, counting back from today.
    /// Yesterday still counts while today is unfinished. A gap simply starts again.
    private var loggingStreak: Int {
        let days = loggedDays
        guard !days.isEmpty else { return 0 }
        let cursor: String
        if days.contains(today) {
            cursor = today
        } else if let yesterday = ProtocolSchedule.key(today, adding: -1), days.contains(yesterday) {
            cursor = yesterday
        } else {
            return 0
        }
        var count = 0
        var day: String? = cursor
        while let current = day, days.contains(current), count < 5000 {
            count += 1
            day = ProtocolSchedule.key(current, adding: -1)
        }
        return count
    }

    private var marks: [ProgressMark] {
        let days = loggedDays.count
        let taken = logs.filter { $0.status == .taken }
        let sites = Set(taken.compactMap { $0.spot?.id ?? $0.site?.rawValue }).count
        return [
            ProgressMark(id: "first", title: "First log", detail: "One dose recorded", symbol: "checkmark.seal", earned: !taken.isEmpty),
            ProgressMark(id: "three", title: "Three days", detail: "Logged on 3 days", symbol: "book.closed", earned: days >= 3),
            ProgressMark(id: "week", title: "A week", detail: "Logged on 7 days", symbol: "calendar", earned: days >= 7),
            ProgressMark(id: "row", title: "Seven in a row", detail: "A week without a gap", symbol: "seal", earned: loggingStreak >= 7),
            ProgressMark(id: "month", title: "A month", detail: "Logged on 30 days", symbol: "star.circle", earned: days >= 30),
            ProgressMark(id: "sites", title: "Site notes", detail: "4 different pin sites", symbol: "mappin.and.ellipse", earned: sites >= 4)
        ]
    }

    private var marksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Marks")
            AppCard(padding: 18) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(loggingStreak)")
                            .font(.system(size: streakFigure, weight: .regular, design: .serif))
                            .foregroundStyle(Daybook.ink)
                            .contentTransition(.numericText())
                        Text(loggingStreak == 1 ? "day in a row" : "days in a row")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.ink)
                        Text(loggingStreak == 0
                             ? "A mark appears each day you record a dose."
                             : "Days you recorded a dose, counting back from today.")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "seal.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(loggingStreak > 0 ? Daybook.cobalt : Daybook.muted)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(loggingStreak) \(loggingStreak == 1 ? "day" : "days") in a row")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(marks) { mark in
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: mark.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(mark.earned ? Daybook.cobalt : Daybook.muted)
                        Text(mark.title)
                            .font(.system(.subheadline, design: .serif))
                            .foregroundStyle(Daybook.ink)
                        Text(mark.detail)
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                    .daybookCard(fill: mark.earned ? Daybook.sage : Daybook.surface, raised: mark.earned, radius: 18)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(mark.title), \(mark.earned ? "earned" : "still ahead"). \(mark.detail)")
                }
            }
        }
        .accessibilityIdentifier("progress.marks")
    }

    private var siteInsightSection: some View {
        let insight = SiteRotationInsight.build(logs: logs, peptideID: selectedPeptide)
        return VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Pin sites")
            AppCard(padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(insight.headline)
                        .font(.headline)
                        .foregroundStyle(SetupTheme.ink)
                    Text(insight.detail)
                        .font(.subheadline)
                        .foregroundStyle(SetupTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if !insight.regionCounts.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(insight.regionCounts.prefix(4))) { row in
                                HStack {
                                    Text(row.region).font(.subheadline.weight(.medium)).foregroundStyle(SetupTheme.ink)
                                    Spacer()
                                    Text("\(row.count)")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(SetupTheme.muted)
                                }
                                GeometryReader { proxy in
                                    let maxCount = max(insight.regionCounts.first?.count ?? 1, 1)
                                    Capsule()
                                        .fill(SetupTheme.ink.opacity(0.85))
                                        .frame(width: max(8, proxy.size.width * CGFloat(row.count) / CGFloat(maxCount)), height: 6)
                                }
                                .frame(height: 6)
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
            let headerLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            headerLayout {
                AppSectionTitle(title: monthStart.formatted(.dateTime.month(.wide).year()))
                HStack(spacing: 4) {
                    Button { monthOffset -= 1 } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(SetupPressStyle()).accessibilityLabel("Previous month").accessibilityIdentifier("progress.month.prev")
                    Button { monthOffset = 0 } label: {
                        Text("Today").font(.caption.weight(.semibold)).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(SetupPressStyle()).accessibilityIdentifier("progress.month.today")
                    Button { monthOffset += 1 } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(SetupPressStyle()).disabled(monthOffset >= 0).accessibilityLabel("Next month").accessibilityIdentifier("progress.month.next")
                }
            }
            .foregroundStyle(SetupTheme.ink)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1]).font(.caption.bold()).foregroundStyle(SetupTheme.muted).frame(maxWidth: .infinity)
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
        .padding(16)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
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
            SetupFlowLayout(spacing: 12) {
                ForEach(active) { peptide in
                    HStack(spacing: 6) {
                        PeptideDot(color: peptide.displayColor)
                        Text(peptide.name).font(.caption.weight(.medium)).foregroundStyle(SetupTheme.ink).lineLimit(1)
                    }
                    .opacity(selectedPeptide == nil || selectedPeptide == peptide.id ? 1 : 0.35)
                }
            }
            .padding(.top, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Colour key: \(active.map(\.name).joined(separator: ", "))")
            .accessibilityIdentifier("progress.calendar.legend")
        }
    }

    private var sitesSection: some View {
        let heat = ProtocolSchedule.spotHeat(logs: logs, peptideID: sitesPeptide, lastDays: 30, today: today)
        let areas = heat.areas
        return VStack(alignment: .leading, spacing: 14) {
            peptideChips(selection: $sitesPeptide, prefix: "progress.sites.filter")
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Where you’ve injected").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("Last 30 days").font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
                .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
                // The same SceneKit body as the dose sheet's picker, read-only.
                InjectionSitePicker(
                    peptideName: sitesPeptide.flatMap(store.peptide)?.name ?? "All peptides",
                    heat: heat, lastSpot: nil, initial: nil, isReview: true,
                    onFinish: { _ in }, onCancel: {}
                )
                .id(sitesPeptide)
                .frame(minHeight: 560)
            }
            .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("progress.sites")
            if areas.isEmpty {
                AppCard {
                    Text("Doses you log with a site appear here. Heat shows history only.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(areas.prefix(showAllAreas ? areas.count : 5).enumerated()), id: \.element.id) { index, use in
                        if index > 0 { Divider().overlay(SetupTheme.border) }
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(use.title).font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                                Text("Last used \(use.lastUsed.formatted(.dateTime.month(.abbreviated).day()))")
                                    .font(.footnote).foregroundStyle(SetupTheme.muted)
                            }
                            Spacer()
                            Text("\(use.count)×").font(.system(.title3, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        }
                        .padding(.vertical, 12)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(use.title), \(use.count) \(use.count == 1 ? "log" : "logs"), last used \(use.lastUsed.formatted(.dateTime.month(.wide).day()))")
                        .accessibilityIdentifier("progress.sites.area.\(use.areaID)")
                    }
                    if areas.count > 5 {
                        Divider().overlay(SetupTheme.border)
                        Button(showAllAreas ? "Show fewer" : "Show all \(areas.count)") { showAllAreas.toggle() }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("progress.sites.show-all")
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
                .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupTheme.border))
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
                        AppCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(peptide.name).font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                                    Text(peptide.batchExpirySummary ?? "")
                                        .font(.caption).foregroundStyle(SetupTheme.muted)
                                }
                                Spacer()
                                Text(batchLabel(offset))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(batchColor(offset))
                            }
                        }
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
        guard let offset else { return SetupTheme.muted }
        if offset < 0 { return Color.red.opacity(0.85) }
        if offset <= 7 { return SetupTheme.ink }
        return SetupTheme.muted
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
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Dose history")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    FilterChip(title: "All", selected: selectedPeptide == nil) { selectedPeptide = nil }
                    ForEach(peptides) { peptide in
                        FilterChip(title: peptide.name, selected: selectedPeptide == peptide.id) {
                            selectedPeptide = selectedPeptide == peptide.id ? nil : peptide.id
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            let records = historyLogs
            if records.isEmpty {
                AppCard {
                    Text("Doses you log appear here, including entries without notes.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(records.prefix(historyLimit)) { log in historyRow(log) }
                }
                if records.count > historyLimit {
                    Button("Show older doses") { historyLimit += 20 }
                }
            }
        }
    }

    private func historyRow(_ log: DoseLog) -> some View {
        DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID))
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
        VStack(spacing: 3) {
            DoseRing(fraction: inMonth ? fraction : nil, lineWidth: 2.5, tint: SetupTheme.ink) {
                Text(day).font(.system(size: 11, weight: key == today ? .bold : .medium))
                    .foregroundStyle(inMonth ? (key > today ? SetupTheme.muted : SetupTheme.ink) : SetupTheme.disabled)
            }
            .frame(width: 30, height: 30)
            HStack(spacing: 2) {
                if hasSkipped && inMonth {
                    Image(systemName: "minus").font(.system(size: 7, weight: .bold)).foregroundStyle(SetupTheme.muted)
                }
                ForEach(shown.prefix(Self.maximumDots)) { PeptideDot(color: $0.displayColor, size: 5) }
                if shown.count > Self.maximumDots {
                    Text("+").font(.system(size: 8, weight: .bold)).foregroundStyle(SetupTheme.muted)
                }
            }
            .frame(height: 7)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .opacity(inMonth ? 1 : 0.35)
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
                if let dot { PeptideDot(color: dot) }
                Text(title).font(.system(.subheadline, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(selected ? SetupTheme.inverseInk : SetupTheme.ink)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(selected ? SetupTheme.ink : SetupTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? SetupTheme.ink : SetupTheme.border))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct DoseHistoryRow: View {
    var log: DoseLog
    var peptide: TrackedPeptide?
    var inCalendar = false
    @State private var editor: DoseSheet.Mode?

    var body: some View {
        Button {
            guard let peptide else { return }
            editor = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
        } label: { content }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint("Edit this dose record")
        .accessibilityIdentifier((inCalendar ? "progress.day-entry." : "progress.entry.") + log.id.uuidString)
        .sheet(item: $editor) { DoseSheet(mode: $0) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(peptide?.name ?? "Peptide").font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                Spacer()
                Text(DayIdentity.formatted(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.month(.abbreviated).day()))
                    .font(.caption).foregroundStyle(SetupTheme.muted)
            }
            Text("\(log.status == .taken ? "Taken" : "Skipped") · \(log.takenAt.formatted(date: .omitted, time: .shortened))")
                .font(.subheadline).foregroundStyle(SetupTheme.ink)
            let details = [log.scheduledTime == nil ? "Extra dose" : nil, log.amountText, log.spot?.title ?? log.site?.title].compactMap { $0 }.joined(separator: " · ")
            if !details.isEmpty { Text(details).font(.caption).foregroundStyle(SetupTheme.muted) }
            if !log.note.isEmpty {
                Text(log.note).font(.subheadline).foregroundStyle(SetupTheme.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SetupTheme.border))
        .accessibilityElement(children: .combine)
    }
}

struct WeightLogSheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now
    @State private var unit: WeightUnit = .kg
    @ScaledMetric(relativeTo: .title) private var weightSize: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Log weight").font(.headline).foregroundStyle(SetupTheme.ink)
                HStack {
                    Spacer()
                    SheetCloseButton(identifier: "progress.weight.close") { dismiss() }
                }
            }
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SetupUnitToggle(left: "kg", right: "lb", isRight: Binding(get: { unit == .lb }, set: { unit = $0 ? .lb : .kg }))
                    TextField("Weight", text: $text).keyboardType(.decimalPad)
                        .font(.system(size: weightSize, weight: .bold))
                        .padding(.horizontal, 16).frame(minHeight: 56)
                        .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityIdentifier("progress.weight.value")
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                }
                .padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            SetupPrimaryButton(title: "Save weight", enabled: parsed != nil, identifier: "progress.weight.save") {
                if let parsed, store.addWeight(value: parsed, unit: unit, date: date) { dismiss() }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(SetupTheme.surface)
        }
        .background(SetupTheme.surface)
        .alongKeyboardDismiss()
        .presentationDetents([.medium, .large])
        .onAppear { unit = store.journal.weightUnit }
    }

    private var parsed: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value > 0 else { return nil }
        return value
    }
}
