import SwiftUI

/// One saved dose in a list. Tapping opens the record for editing.
struct DoseHistoryRow: View {
    /// What the surrounding screen already says, so the row doesn't repeat it.
    enum Style { case mixed, oneDay, onePeptide, oneVial }

    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    var log: DoseLog
    var peptide: TrackedPeptide?
    var style: Style = .mixed
    var onTap: () -> Void

    private var isTaken: Bool { log.status == .taken }
    private var time: String { log.takenAt.formatted(date: .omitted, time: .shortened) }
    private var day: String { DayIdentity.short(key: log.dayKey, rawDate: log.takenAt) }
    private var vial: VaultVial? { log.vialID.flatMap(store.vial) }
    private var site: String? { isTaken ? log.spot?.shortTitle ?? log.site?.shortTitle : nil }

    private var title: String {
        style == .onePeptide || style == .oneVial
            ? DayIdentity.short(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
            : peptide?.name ?? "Peptide"
    }
    private var detail: String {
        [isTaken ? log.amountText : "Skipped", site, style == .oneVial ? nil : vial?.lotTitle, log.scheduledTime == nil ? "Extra" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
    private var spoken: String {
        [peptide?.name ?? "Peptide", isTaken ? "Taken" : "Skipped", "\(day) at \(time)", isTaken ? log.amountText : nil, site,
         vial.map { "Vial \($0.linkTitle)" }, log.scheduledTime == nil ? "Extra dose" : nil, log.note.isEmpty ? nil : log.note]
            .compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        Button(action: onTap) {
            // Large text needs the whole width, so the date goes under the dose.
            let isLarge = typeSize.isAccessibilitySize
            let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                if !isLarge, style != .onePeptide, style != .oneVial, let peptide {
                    PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 36, dimmed: !isTaken)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(isTaken ? Daybook.ink : Daybook.muted)
                    if !detail.isEmpty { Text(detail).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted) }
                    if !log.note.isEmpty {
                        Text(log.note).font(.footnote).foregroundStyle(Daybook.ink.opacity(0.85))
                            .lineLimit(style == .oneDay ? nil : 2)
                    }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if isLarge {
                    Text(style == .mixed ? "\(day), \(time)" : time).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                } else {
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 2) {
                        if style == .mixed { Text(day).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink) }
                        Text(time).font(.footnote).foregroundStyle(Daybook.muted)
                    }
                    .monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                }
            }
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Edit this dose record")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier((style == .oneDay ? "progress.day-entry." : "progress.entry.") + log.id.uuidString)
    }
}

/// One calendar day: scheduled doses still open, then what was recorded.
struct CalendarDaySheet: View {
    let dayKey: String
    let today: String
    let selectedPeptide: UUID?
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editingDose: DoseSheet.Mode?

    private func included(_ id: UUID) -> Bool { selectedPeptide == nil || selectedPeptide == id }
    private var entries: [DoseLog] {
        store.journal.protocolLogs.filter { $0.dayKey == dayKey && included($0.peptideID) }.sorted { $0.takenAt > $1.takenAt }
    }
    private var openSlots: [DoseSlot] {
        store.slots(on: dayKey).filter { !$0.isExtra && $0.log == nil && included($0.peptide.id) }
    }

    var body: some View {
        let entries = entries, open = openSlots
        let onBreak = store.journal.protocolPeptides.filter { included($0.id) && $0.plannedBreak(on: dayKey) != nil }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !onBreak.isEmpty {
                        Label("Planned break: \(onBreak.map(\.name).formatted(.list(type: .and)))", systemImage: "pause.circle.fill")
                            .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                            .padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Daybook.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            AppSectionTitle(title: "Recorded", trailing: "\(entries.count)")
                            VStack(spacing: 0) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { index, log in
                                    if index > 0 { Divider().overlay(Daybook.edge) }
                                    DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID), style: .oneDay) {
                                        guard let peptide = store.peptide(log.peptideID) else { return }
                                        editingDose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
                                    }
                                }
                            }
                            .padding(.horizontal, 16).daybookCard()
                        }
                    }
                    if !open.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            AppSectionTitle(title: dayKey > today ? "Planned" : "Scheduled, no record", trailing: "\(open.count)")
                            VStack(spacing: 0) {
                                ForEach(Array(open.enumerated()), id: \.element.id) { index, slot in
                                    if index > 0 { Divider().overlay(Daybook.edge) }
                                    openRow(slot)
                                }
                            }
                            .padding(.horizontal, 16).daybookCard()
                        }
                    }
                    if entries.isEmpty && open.isEmpty {
                        Text(dayKey > today ? "Nothing planned for this day." : "Nothing scheduled or recorded on this day.")
                            .font(.subheadline).foregroundStyle(Daybook.muted)
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if dayKey <= today && !store.journal.protocolPeptides.isEmpty {
                    SetupPrimaryButton(title: "Log an extra dose", symbol: "plus", identifier: "progress.day.log") {
                        editingDose = .extra(dayKey: dayKey)
                    }
                    .alongActionBar()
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

    @ViewBuilder private func openRow(_ slot: DoseSlot) -> some View {
        let isFuture = dayKey > today
        let content = AdaptiveRow {
            PeptideBadge(name: slot.peptide.name, color: slot.peptide.displayColor, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.peptide.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                Text(slot.time?.text ?? "").font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            Spacer(minLength: 6)
            if !isFuture {
                Text("Add record").font(.footnote.weight(.bold)).foregroundStyle(Daybook.cobalt)
                    .padding(.horizontal, 12).frame(minHeight: 34).background(Daybook.tint, in: Capsule())
            }
        }
        .frame(minHeight: 56).contentShape(Rectangle())
        if isFuture {
            content.accessibilityElement(children: .combine)
        } else {
            Button { editingDose = .slot(slot) } label: { content }
                .buttonStyle(SetupPressStyle())
                .accessibilityHint("Record this scheduled entry")
                .accessibilityIdentifier("progress.unlogged.\(slot.id)")
        }
    }
}

/// The full logbook. The parent screen owns the dose editor.
struct DoseHistoryView: View {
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
            LazyVStack(alignment: .leading, spacing: 20) {
                if store.journal.protocolPeptides.count > 1 {
                    ProgressPeptideFilter(peptides: store.journal.protocolPeptides, selection: $filter, prefix: "progress.history.sheet.filter")
                }
                if groups.isEmpty {
                    Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No doses recorded for this filter." : "No matching doses found.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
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
                        .padding(.horizontal, 16).daybookCard()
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
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search peptide, lot, site, or note")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            filter = initialPeptide
            query = initialQuery
        }
    }
}
