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
    @State private var showingArchive = false

    private struct HistoryDay: Identifiable { let id: String }

    private var today: String { store.todayKey }
    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var logs: [DoseLog] { store.journal.protocolLogs }
    private var filteredPeptides: [TrackedPeptide] {
        peptides.filter { selectedPeptide == nil || $0.id == selectedPeptide }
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
                    ProgressWeightView { showWeight = true }
                case .history:
                    if peptides.isEmpty && logs.isEmpty { empty } else {
                        let index = DoseHistory(logs: logs, peptideID: selectedPeptide)
                        if !peptides.isEmpty {
                            peptideChips(selection: $selectedPeptide, prefix: "progress.history.filter")
                        }
                        monthNavigation
                        recordedDays(index)
                        calendar(index)
                        adherenceCards
                    }
                case .sites:
                    if peptides.isEmpty { empty } else { sitesSection }
                case .notes:
                    ProgressNotesView()
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .appBackground()
        .accessibilityHidden(selectedDay != nil || showWeight || showingArchive)
        .sheet(isPresented: $showWeight) { WeightLogSheet() }
        .sheet(item: $selectedDay) { selection in
            NavigationStack {
                RecordedDayView(key: selection.id, peptideID: selectedPeptide)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { selectedDay = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingArchive) {
            RecordedDatesArchive(peptideID: selectedPeptide)
        }
        .onChange(of: showsWeight) { _, enabled in
            if !enabled && segment == .weight { segment = .history }
        }
        .onChange(of: peptides.map(\.id)) { _, ids in
            if let selectedPeptide, !ids.contains(selectedPeptide) { self.selectedPeptide = nil }
            if let sitesPeptide, !ids.contains(sitesPeptide) { self.sitesPeptide = nil }
        }
        .onChange(of: store.progressSegmentRequest, initial: true) { _, request in
            guard let request, let value = Segment(rawValue: request) else { return }
            segment = value
            store.progressSegmentRequest = nil
        }
    }

    private var header: some View {
        DaybookTitle(title: "Progress", motif: .chart, titleID: "progress.title")
    }

    private var empty: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nothing to chart yet").font(.headline).foregroundStyle(SetupTheme.ink)
                Text("Your calendar and dose history appear here after you add a peptide.")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted)
            }
        }
    }

    private var adherenceCards: some View {
        let matchingLogs = selectedPeptide.map { id in logs.filter { $0.peptideID == id } } ?? logs
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 8) {
            AppSectionTitle(title: "Recent adherence")
            layout {
                ForEach([7, 30], id: \.self) { count in
                    let start = ProtocolSchedule.key(today, adding: 1 - count) ?? today
                    let result = ProtocolSchedule.adherence(from: start, to: today, peptides: filteredPeptides,
                                                            logs: matchingLogs, now: store.referenceDate)
                    AdherenceCard(title: "Last \(count) days", adherence: result)
                }
            }
            Text("Doses count towards these percentages once their scheduled time arrives.")
                .font(.caption).foregroundStyle(SetupTheme.muted)
        }
        .accessibilityIdentifier("progress.adherence")
    }

    private var monthNavigation: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            AppSectionTitle(title: monthAnchor.formatted(.dateTime.month(.wide).year()))
                .accessibilityIdentifier("progress.month.title")
            HStack(spacing: 4) {
                Button { monthOffset -= 1 } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("Previous month").accessibilityIdentifier("progress.month.prev")
                Button { monthOffset = 0 } label: {
                    Text("Today").font(.subheadline.weight(.medium)).frame(minWidth: 44, minHeight: 44)
                }.accessibilityLabel("Show current month").accessibilityIdentifier("progress.month.today")
                Button { monthOffset += 1 } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                }.disabled(monthOffset >= 0).accessibilityLabel("Next month").accessibilityIdentifier("progress.month.next")
            }
        }
        .foregroundStyle(SetupTheme.ink)
    }

    private func calendar(_ index: DoseHistory) -> some View {
        let start = monthAnchor
        let calendar = historyCalendar
        let days = DayIdentity.monthGrid(containing: start, calendar: calendar)
        let month = monthKey
        let shown = filteredPeptides
        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1]).font(.caption2.weight(.semibold)).foregroundStyle(SetupTheme.muted).frame(maxWidth: .infinity)
                }
                ForEach(days, id: \.self) { key in
                    let inMonth = key.hasPrefix(month)
                    let entries = index.recordsByDay[key] ?? []
                    let takenIDs = Set(entries.lazy.filter { $0.status == .taken }.map(\.peptideID))
                    Button { selectedDay = HistoryDay(id: key) } label: {
                        DayCell(key: key, today: today, fraction: fraction(on: key, peptides: shown, entries: entries), inMonth: inMonth,
                                taken: shown.filter { takenIDs.contains($0.id) }, hasSkipped: entries.contains { $0.status == .skipped })
                    }
                    .buttonStyle(.plain)
                    .disabled(!inMonth || key > today)
                    .accessibilityIdentifier("progress.day.\(key)")
                }
            }
            calendarLegend
        }
        .padding(.horizontal, 12).padding(.vertical, 16)
        .daybookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.calendar")
    }

    @ViewBuilder private var calendarLegend: some View {
        let active = filteredPeptides.filter { !$0.isPaused || selectedPeptide == $0.id }
        if !active.isEmpty {
            SetupFlowLayout(spacing: 12) {
                ForEach(active) { peptide in
                    HStack(spacing: 6) {
                        PeptideDot(color: peptide.displayColor)
                        Text(peptide.name).font(.caption.weight(.medium)).foregroundStyle(SetupTheme.ink).lineLimit(1)
                    }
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
                .daybookCard()
            }
        }
    }

    private func peptideChips(selection: Binding<UUID?>, prefix: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
        .scrollClipDisabled()
    }

    private func recordedDays(_ index: DoseHistory) -> some View {
        let days = index.daysByMonth[monthKey] ?? []
        return AppCard(padding: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recorded days").font(.headline).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                if days.isEmpty {
                    Text(selectedPeptide == nil ? "No entries for this month." : "No entries for this peptide this month.")
                        .foregroundStyle(Daybook.muted).font(.subheadline).padding(.vertical, 12)
                }
                ForEach(days.prefix(3), id: \.self) { day in
                    Button { selectedDay = HistoryDay(id: day) } label: {
                        HStack {
                            RecordedDayLabel(key: day, logs: index.recordsByDay[day] ?? [])
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Daybook.muted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("progress.recent.\(day)")
                    Divider().accessibilityHidden(true)
                }
                if !index.months.isEmpty {
                    Button { showingArchive = true } label: {
                        Label("Browse all recorded dates", systemImage: "calendar")
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .foregroundStyle(Daybook.cobalt).accessibilityIdentifier("progress.archive")
                } else if selectedPeptide != nil {
                    Button("Show all peptides") { selectedPeptide = nil }.frame(minHeight: 44)
                }
            }
        }
    }

    private var historyCalendar: Calendar {
        var calendar = DayIdentity.calendar(in: .current)
        calendar.locale = .autoupdatingCurrent
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    private var monthAnchor: Date {
        let base = DayIdentity.date(for: today) ?? store.referenceDate
        let calendar = historyCalendar
        let start = calendar.dateInterval(of: .month, for: base)?.start ?? base
        return calendar.date(byAdding: .month, value: monthOffset, to: start) ?? start
    }

    private var monthKey: String { String((DayIdentity.key(for: monthAnchor) ?? today).prefix(7)) }

    private func fraction(on key: String, peptides: [TrackedPeptide], entries: [DoseLog]) -> Double? {
        let due = ProtocolSchedule.slots(on: key, peptides: peptides, logs: entries).filter { !$0.isExtra }
        guard !due.isEmpty, key <= today else { return nil }
        return Double(due.filter(\.isTaken).count) / Double(due.count)
    }
}

private struct RecordedDayLabel: View {
    var key: String
    var logs: [DoseLog]

    var body: some View {
        let taken = logs.filter { $0.status == .taken }.count
        let skipped = logs.count - taken
        let counts = [taken > 0 ? "\(taken) taken" : nil, skipped > 0 ? "\(skipped) skipped" : nil]
        VStack(alignment: .leading, spacing: 3) {
            Text(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
            Text(counts.compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Daybook.muted)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct RecordedDatesArchive: View {
    let peptideID: UUID?
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private enum Route: Hashable { case month(String), day(String) }

    var body: some View {
        let index = DoseHistory(logs: store.journal.protocolLogs, peptideID: peptideID)
        NavigationStack {
            List {
                Section {
                    ForEach(index.months, id: \.self) { month in
                        NavigationLink(value: Route.month(month)) {
                            let count = index.daysByMonth[month]?.count ?? 0
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title(for: month)).font(.headline)
                                Text(count == 1 ? "1 recorded day" : "\(count) recorded days")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("progress.archive.month.\(month)")
                    }
                    .listRowBackground(Daybook.surface)
                } header: {
                    if let peptideID, let peptide = store.peptide(peptideID) { Text(peptide.name) }
                }
            }
            .scrollContentBackground(.hidden).appBackground()
            .overlay { if index.months.isEmpty { ContentUnavailableView("No recorded dates", systemImage: "calendar") } }
            .navigationTitle("Recorded dates")
            .toolbar { close }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .month(let month):
                    let days = index.daysByMonth[month] ?? []
                    List(days, id: \.self) { day in
                        NavigationLink(value: Route.day(day)) {
                            RecordedDayLabel(key: day, logs: index.recordsByDay[day] ?? [])
                        }
                        .listRowBackground(Daybook.surface)
                        .accessibilityIdentifier("progress.archive.day.\(day)")
                    }
                    .scrollContentBackground(.hidden).appBackground()
                    .overlay { if days.isEmpty { ContentUnavailableView("No entries this month", systemImage: "calendar") } }
                    .navigationTitle(title(for: month))
                    .toolbar { close }
                case .day(let key):
                    RecordedDayView(key: key, peptideID: peptideID).toolbar { close }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var close: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }.accessibilityIdentifier("progress.archive.done")
        }
    }

    private func title(for month: String) -> String {
        DayIdentity.formatted(key: month + "-01", rawDate: .now, style: .dateTime.month(.wide).year())
    }
}

private struct RecordedDayView: View {
    let key: String
    let peptideID: UUID?
    @Environment(JournalStore.self) private var store

    var body: some View {
        let records = store.journal.protocolLogs.filter { $0.dayKey == key }
        let entries = DoseHistory(logs: records, peptideID: peptideID).recordsByDay[key] ?? []
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if entries.isEmpty {
                    Text("No doses recorded for this day.").foregroundStyle(SetupTheme.muted)
                }
                ForEach(entries) { log in DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) }
            }.padding(20)
        }
        .appBackground()
        .navigationTitle(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AdherenceCard: View {
    var title: String
    var adherence: Adherence
    var body: some View {
        AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                if let fraction = adherence.fraction {
                    Text("\(Int((fraction * 100).rounded()))%")
                        .font(.system(size: 34, weight: .bold)).tracking(-1).foregroundStyle(SetupTheme.ink)
                        .contentTransition(.numericText())
                } else {
                    Text("—").font(.system(size: 34, weight: .bold)).foregroundStyle(SetupTheme.muted)
                }
                Text(caption).font(.caption).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private var caption: String {
        if adherence.due == 0 { return "No doses due yet" }
        var parts = ["\(adherence.taken) logged"]
        if adherence.skipped > 0 { parts.append("\(adherence.skipped) skipped") }
        if adherence.unlogged > 0 { parts.append("\(adherence.unlogged) not logged") }
        return parts.joined(separator: " · ")
    }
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
        .contentShape(Rectangle())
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
    @State private var editor: DoseSheet.Mode?

    var body: some View {
        Button {
            guard let peptide else { return }
            editor = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
        } label: { content }
        .buttonStyle(.plain)
        .disabled(peptide == nil)
        .accessibilityHint(peptide == nil ? "" : "Edit this dose record")
        .accessibilityIdentifier("progress.day-entry." + log.id.uuidString)
        .sheet(item: $editor) { DoseSheet(mode: $0) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(peptide?.name ?? "Archived peptide").font(.headline).foregroundStyle(Daybook.ink)
                if log.isSample { Text("Sample").font(.caption).foregroundStyle(Daybook.muted) }
                Spacer()
                if peptide != nil { Image(systemName: "pencil").font(.caption).foregroundStyle(Daybook.muted).accessibilityHidden(true) }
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
        .daybookCard(raised: false, radius: 18)
        .accessibilityElement(children: .combine)
    }
}

struct WeightLogSheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now
    @State private var unit: WeightUnit = .kg

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Log weight").font(.headline).foregroundStyle(SetupTheme.ink)
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                            .frame(width: 32, height: 32).background(SetupTheme.tile, in: Circle())
                    }.frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 18) {
                SetupUnitToggle(left: "kg", right: "lb", isRight: Binding(get: { unit == .lb }, set: { unit = $0 ? .lb : .kg }))
                TextField("Weight", text: $text).keyboardType(.decimalPad)
                    .font(.system(size: 28, weight: .bold))
                    .padding(.horizontal, 16).frame(minHeight: 56)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityIdentifier("progress.weight.value")
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .labelsHidden()
            }
            .padding(22)

            Spacer()
            SetupPrimaryButton(title: "Save weight", enabled: parsed != nil, identifier: "progress.weight.save") {
                if let parsed, store.addWeight(value: parsed, unit: unit, date: date) { dismiss() }
            }
            .padding(.horizontal, 22).padding(.bottom, 12)
        }
        .background(SetupTheme.surface)
        .presentationDetents([.medium])
        .onAppear { unit = store.journal.weightUnit }
    }

    private var parsed: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value > 0 else { return nil }
        return value
    }
}
