import SwiftUI

/// Review all planned dates together or look at a single peptide, including
/// dates outside the current month. The calendar describes the user's plan.
struct ProtocolCalendar: View {
    @Environment(JournalStore.self) private var store
    @State private var filter: UUID?
    @State private var day: String?
    @State private var edit: BreakEdit?

    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var focused: [TrackedPeptide] { peptides.filter { filter == nil || filter == $0.id } }
    private var breaks: [BreakEdit] {
        focused.flatMap { peptide in
            (peptide.plannedBreaks ?? []).map { BreakEdit(peptide: peptide, original: $0) }
        }.sorted { ($0.original?.startKey ?? "") < ($1.original?.startKey ?? "") }
    }

    var body: some View {
        let key = day ?? store.todayKey
        let periods = breaks
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack {
                    Menu {
                        Picker("Peptide", selection: $filter) {
                            Text("All peptides").tag(UUID?.none)
                            ForEach(peptides) { peptide in Text(peptide.name).tag(Optional(peptide.id)) }
                        }
                    } label: {
                        Label(filter.flatMap { store.peptide($0)?.name } ?? "All peptides", systemImage: "line.3.horizontal.decrease.circle")
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .disabled(peptides.count < 2)
                    .accessibilityIdentifier("protocol.calendar.filter")
                    Spacer(minLength: 6)
                    Button {
                        if let peptide = focused.first { edit = BreakEdit(peptide: peptide, needsSelection: focused.count > 1) }
                    } label: {
                        Label("Plan break", systemImage: "plus")
                            .font(.subheadline.bold()).foregroundStyle(Daybook.onCobalt)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Daybook.cobalt, in: Capsule())
                    }
                    .disabled(focused.isEmpty)
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("protocol.break.add")
                }
                ProtocolMonth(anchor: key, peptides: focused, start: key, end: nil) { day = $0 }
                    .id(String(key.prefix(7)))
                AppSectionTitle(title: DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).month().day().year()))
                let planned = focused.filter { $0.plannedBreak(on: key) != nil || ProtocolSchedule.isDue($0, on: key) }
                if planned.isEmpty {
                    Text("Nothing scheduled").font(.subheadline).foregroundStyle(Daybook.muted)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(planned) { item in
                            HStack(spacing: 12) {
                                PeptideDot(color: item.displayColor)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name).font(.subheadline.bold())
                                    if let period = item.plannedBreak(on: key) {
                                        Text("Planned break · \(period.dateLabel)")
                                            .font(.footnote).foregroundStyle(Daybook.muted)
                                    } else {
                                        Text(item.scheduleOn(key).schedule.timesSummary)
                                            .font(.footnote).foregroundStyle(Daybook.muted)
                                    }
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
                }
                if !periods.isEmpty {
                    AppSectionTitle(title: "Planned breaks", trailing: "\(periods.count)")
                    ForEach(periods) { item in
                        Button { edit = item } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.peptide.name).font(.subheadline.bold())
                                    Text(item.original?.dateLabel ?? "").font(.footnote).foregroundStyle(Daybook.muted)
                                }
                                Spacer(minLength: 6)
                                Image(systemName: "pencil").foregroundStyle(Daybook.cobalt)
                            }
                            .multilineTextAlignment(.leading).padding(16).daybookCard()
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityHint("Edit or remove this break")
                        .accessibilityIdentifier("protocol.break.edit.\(item.id)")
                    }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
        }
        .foregroundStyle(Daybook.ink)
        .tint(Daybook.cobalt)
        .appBackground()
        .navigationTitle("Protocol calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $edit) { item in
            BreakEditor(item: item) { id, firstDay in
                filter = id
                day = firstDay
            }.alongSheet()
        }
    }
}

private struct BreakEdit: Identifiable {
    let peptide: TrackedPeptide
    var original: PlannedBreak?
    var needsSelection = false
    var id: String { "\(peptide.id).\(original?.startKey ?? "new")" }
}

private struct BreakEditor: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: BreakEdit
    let saved: (UUID, String) -> Void
    @State private var peptideID: UUID?
    @State private var start: String?
    @State private var end: String?
    @State private var pickingEnd = false
    @State private var removing = false

    init(item: BreakEdit, saved: @escaping (UUID, String) -> Void) {
        self.item = item
        self.saved = saved
        _peptideID = State(initialValue: item.needsSelection ? nil : item.peptide.id)
        _start = State(initialValue: item.original?.startKey)
        _end = State(initialValue: item.original?.endKey)
    }

    private var peptide: TrackedPeptide? { peptideID.flatMap { store.peptide($0) } }
    private var candidate: TrackedPeptide? {
        guard let start, let end else { return nil }
        return peptide?.replacingBreak(item.original, with: PlannedBreak(startKey: start, endKey: end))
    }

    var body: some View {
        VStack(spacing: 0) {
            DaybookSheetHeader(title: item.original == nil ? "Plan break" : "Edit break", cancelIdentifier: "protocol.break.cancel") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if item.original != nil || store.journal.protocolPeptides.count == 1 {
                        Text(peptide?.name ?? item.peptide.name).font(.headline)
                    } else {
                        Picker("Peptide", selection: $peptideID) {
                            Text("Choose peptide").tag(UUID?.none)
                            ForEach(store.journal.protocolPeptides) { peptide in Text(peptide.name).tag(Optional(peptide.id)) }
                        }
                        .pickerStyle(.menu).frame(minHeight: 44)
                        .accessibilityIdentifier("protocol.break.peptide")
                    }
                    Text("Select the first and last day, including both dates. Tap the same day twice for a single day.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    HStack {
                        field("First day", value: start, last: false)
                        field("Last day", value: end, last: true)
                    }
                    ProtocolMonth(anchor: item.original?.startKey ?? store.todayKey, peptides: [peptide].compactMap { $0 }, start: start, end: end) { key in
                        if pickingEnd {
                            end = key
                        } else {
                            start = key
                            if let end, end < key { self.end = nil }
                            pickingEnd = true
                        }
                    }
                    if peptideID != nil, let start, let end, candidate == nil {
                        Text(start > end ? "The last day must be on or after the first day." : "Check for overlapping breaks or the limit of \(PlannedBreak.limit) breaks per peptide.")
                            .foregroundStyle(Daybook.cobalt).font(.footnote.weight(.medium))
                    }
                    Text("Scheduled doses and dose reminders pause on these dates. Your records stay intact and your original schedule keeps its timing.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    if item.original != nil {
                        Button("Remove break", role: .destructive) { removing = true }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("protocol.break.remove")
                            .confirmationDialog("Remove this break and show the original schedule?", isPresented: $removing, titleVisibility: .visible) {
                                Button("Remove break", role: .destructive) {
                                    if let updated = peptide?.replacingBreak(item.original, with: nil) {
                                        save(updated, message: "Break removed")
                                    }
                                }
                            }
                    }
                }.padding(.horizontal, 20).padding(.bottom, 12)
            }
            SetupPrimaryButton(title: "Save break", enabled: candidate != nil && candidate != peptide, identifier: "protocol.break.save") {
                if let candidate { save(candidate, message: "Break saved") }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
        .foregroundStyle(Daybook.ink).tint(Daybook.cobalt)
    }

    private func field(_ title: String, value: String?, last: Bool) -> some View {
        Button { pickingEnd = last } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption.bold())
                Text(value.map { DayIdentity.formatted(key: $0, rawDate: .now) } ?? "Choose date")
                    .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(10)
            .foregroundStyle(last == pickingEnd ? Daybook.onCobalt : Daybook.ink)
            .background(last == pickingEnd ? Daybook.cobalt : Daybook.surface, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(last == pickingEnd ? .isSelected : [])
        .accessibilityIdentifier(last ? "protocol.break.end" : "protocol.break.start")
    }

    private func save(_ updated: TrackedPeptide, message: String) {
        guard store.savePeptide(updated) else { return }
        saved(updated.id, start ?? store.todayKey)
        dismiss()
        store.showToast(message)
    }
}

private struct ProtocolMonth: View {
    let anchor: String
    let peptides: [TrackedPeptide]
    let start: String?
    let end: String?
    let select: (String) -> Void
    @State private var offset = 0
    @Environment(\.dynamicTypeSize) private var size
    private var calendar: Calendar { DayIdentity.calendar(in: .current) }

    var body: some View {
        let base = DayIdentity.date(for: anchor) ?? Date.now
        let month = calendar.date(byAdding: .month, value: offset, to: base) ?? base
        let days = DayIdentity.monthGrid(containing: month, calendar: calendar)
        let monthKey = DayIdentity.key(for: month)?.prefix(7)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        VStack(spacing: 8) {
            layout {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    arrow(-1)
                    Button {
                        offset = calendar.dateComponents([.month], from: calendar.dateInterval(of: .month, for: base)?.start ?? base,
                                                         to: Date.now).month ?? 0
                        select(DayIdentity.key(for: .now) ?? anchor)
                    } label: {
                        Text("Today").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }.font(.subheadline.bold())
                    arrow(1)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1])
                        .font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
                ForEach(days, id: \.self) { key in
                    if key.prefix(7) == monthKey { cell(key) }
                    else { Color.clear.frame(height: 44).accessibilityHidden(true) }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            HStack(spacing: 16) {
                Label("Scheduled", systemImage: "circle.fill")
                Label("Break", systemImage: "pause.fill")
            }
            .font(.caption.weight(.medium)).foregroundStyle(Daybook.muted)
        }
        .padding(.horizontal, 4).padding(.vertical, 10).daybookCard()
    }

    private func arrow(_ delta: Int) -> some View {
        Button { offset += delta } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right").frame(width: 44, height: 44)
        }
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
        .accessibilityIdentifier(delta < 0 ? "protocol.month.previous" : "protocol.month.next")
    }

    private func cell(_ key: String) -> some View {
        let onBreak = peptides.contains { $0.plannedBreak(on: key) != nil }
        let due = peptides.contains { ProtocolSchedule.isDue($0, on: key) }
        let edge = key == start || key == end
        let between = start.map { $0 < key } == true && end.map { key < $0 } == true
        let label = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).month().day().year())
        return Button { select(key) } label: {
            VStack(spacing: 2) {
                Text(String(Int(key.suffix(2)) ?? 0)).font(.subheadline.weight(.semibold)).monospacedDigit()
                HStack(spacing: 4) {
                    if due { Circle().frame(width: 5, height: 5) }
                    if onBreak { Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold)) }
                }
                .frame(height: 8)
            }
            .foregroundStyle(edge ? Daybook.onCobalt : Daybook.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(edge ? Daybook.cobalt : between ? Daybook.sage : .clear, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel([label, due ? "Scheduled" : nil, onBreak ? "Planned break" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(edge || between ? .isSelected : [])
        .accessibilityIdentifier("protocol.day.\(key)")
    }
}
