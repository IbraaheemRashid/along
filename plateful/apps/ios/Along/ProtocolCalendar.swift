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
            VStack(alignment: .leading, spacing: 20) {
                if peptides.count > 1 { filterMenu }
                ProtocolMonth(anchor: key, peptides: focused, start: key, end: nil) { day = $0 }
                    .id(String(key.prefix(7)))
                dayPlan(key)
                if !periods.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: "Planned breaks", trailing: "\(periods.count)")
                        VStack(spacing: 0) {
                            ForEach(Array(periods.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                breakRow(item)
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 32)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Daybook.ink)
        .tint(Daybook.cobalt)
        .appBackground()
        .navigationTitle("Protocol calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Plan break") {
                    if let peptide = focused.first { edit = BreakEdit(peptide: peptide, needsSelection: focused.count > 1) }
                }
                .disabled(focused.isEmpty)
                .accessibilityIdentifier("protocol.break.add")
            }
        }
        .sheet(item: $edit) { item in
            BreakEditor(item: item) { id, firstDay in
                filter = id
                day = firstDay
            }.alongSheet()
        }
    }

    private var filterMenu: some View {
        let selected = filter.flatMap(store.peptide)
        return Menu {
            Picker("Peptide", selection: $filter) {
                Text("All peptides").tag(UUID?.none)
                ForEach(peptides) { peptide in Text(peptide.name).tag(Optional(peptide.id)) }
            }
        } label: {
            HStack(spacing: 7) {
                if let selected { PeptideDot(color: selected.displayColor, size: 9) }
                Text(selected?.name ?? "All peptides").font(.subheadline.weight(.semibold)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Daybook.ink)
            .padding(.horizontal, 14).frame(minHeight: 40)
            .background(Daybook.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Daybook.edge, lineWidth: 0.7))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Peptide filter, \(selected?.name ?? "All peptides")")
        .accessibilityIdentifier("protocol.calendar.filter")
    }

    private func dayPlan(_ key: String) -> some View {
        let planned = focused.filter { $0.plannedBreak(on: key) != nil || ProtocolSchedule.isDue($0, on: key) }
        return VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).month(.wide).day()),
                            trailing: key == store.todayKey ? "Today" : nil)
            VStack(alignment: .leading, spacing: 0) {
                if planned.isEmpty {
                    Text("Nothing planned.").font(.subheadline).foregroundStyle(Daybook.muted)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                }
                ForEach(Array(planned.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().overlay(Daybook.edge) }
                    let period = item.plannedBreak(on: key)
                    HStack(spacing: 12) {
                        PeptideBadge(name: item.name, color: item.displayColor, size: 36, dimmed: period != nil)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                            Text(period.map { "On a break, \($0.dateLabel)" } ?? item.scheduleOn(key).schedule.timesSummary)
                                .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10).frame(minHeight: 56)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16).daybookCard()
        }
    }

    private func breakRow(_ item: BreakEdit) -> some View {
        Button { edit = item } label: {
            AdaptiveRow {
                PeptideBadge(name: item.peptide.name, color: item.peptide.displayColor, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.peptide.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(item.original?.dateLabel ?? "").font(.footnote).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Text("Edit").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
            }
            .multilineTextAlignment(.leading).padding(.vertical, 10).frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint("Edit or remove this break")
        .accessibilityIdentifier("protocol.break.edit.\(item.id)")
    }
}

struct BreakEdit: Identifiable {
    let peptide: TrackedPeptide
    var original: PlannedBreak?
    var needsSelection = false
    var id: String { "\(peptide.id).\(original?.startKey ?? "new")" }
}

struct BreakEditor: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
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
    private var hasChanges: Bool {
        start != item.original?.startKey || end != item.original?.endKey || (item.needsSelection && peptideID != nil)
    }
    private var length: String? {
        guard let start, let end, let days = ProtocolSchedule.days(from: start, to: end), days >= 0 else { return nil }
        return days == 0 ? "1 day" : "\(days + 1) days"
    }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: item.original == nil ? "Plan a break" : "Edit break", closeID: "protocol.break.cancel") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    who
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                    layout {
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
                        Label(start > end ? "The last day must be on or after the first day." : "This overlaps another break, or you’ve reached the limit of \(PlannedBreak.limit).",
                              systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(Daybook.ink).font(.footnote.weight(.medium))
                    }
                    Text("Doses and reminders pause on these dates, then your schedule carries on as before. Tap one day twice for a single day off.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    if item.original != nil {
                        Button("Remove break", role: .destructive) { removing = true }
                            .font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("protocol.break.remove")
                            .confirmationDialog("Remove this break and show the original schedule?", isPresented: $removing, titleVisibility: .visible) {
                                Button("Remove break", role: .destructive) {
                                    if let updated = peptide?.replacingBreak(item.original, with: nil) {
                                        save(updated, message: "Break removed")
                                    }
                                }
                            }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SetupPrimaryButton(title: length.map { "Save break, \($0)" } ?? "Save break",
                                   enabled: candidate != nil && candidate != peptide, identifier: "protocol.break.save") {
                    if let candidate { save(candidate, message: "Break saved") }
                }
                .alongActionBar()
            }
        }
        .foregroundStyle(Daybook.ink).tint(Daybook.cobalt)
        .interactiveDismissDisabled(hasChanges)
    }

    @ViewBuilder private var who: some View {
        if item.original != nil || !item.needsSelection || store.journal.protocolPeptides.count == 1 {
            let shown = peptide ?? item.peptide
            HStack(spacing: 12) {
                PeptideBadge(name: shown.name, color: shown.displayColor, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(shown.name).font(.headline)
                    Text(shown.schedule.sentence).font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Menu {
                Picker("Peptide", selection: $peptideID) {
                    ForEach(store.journal.protocolPeptides) { peptide in Text(peptide.name).tag(Optional(peptide.id)) }
                }
            } label: {
                HStack(spacing: 12) {
                    if let peptide { PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 36) }
                    Text(peptide?.name ?? "Choose a peptide").font(.body.weight(.semibold))
                        .foregroundStyle(peptide == nil ? Daybook.cobalt : Daybook.ink)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
                .padding(.horizontal, 16).frame(minHeight: 60).daybookCard(raised: false, radius: 18)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(peptide?.name ?? "Choose a peptide")
            .accessibilityIdentifier("protocol.break.peptide")
        }
    }

    private func field(_ title: String, value: String?, last: Bool) -> some View {
        let selected = last == pickingEnd
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { pickingEnd = last } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                Text(value.map { DayIdentity.formatted(key: $0, rawDate: .now) } ?? "Choose")
                    .font(.body.weight(.semibold)).foregroundStyle(value == nil ? Daybook.muted : Daybook.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Daybook.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? Daybook.action : Daybook.edge, lineWidth: selected ? 2 : 0.7))
            .contentShape(shape)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(last ? "protocol.break.end" : "protocol.break.start")
    }

    private func save(_ updated: TrackedPeptide, message: String) {
        guard store.savePeptide(updated) else { return }
        saved(updated.id, start ?? store.todayKey)
        dismiss()
        store.showToast(message)
    }
}

/// A month of the plan: a dot in each peptide's colour on the days it is due.
struct ProtocolMonth: View {
    let anchor: String
    let peptides: [TrackedPeptide]
    let start: String?
    let end: String?
    let select: (String) -> Void
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @State private var offset = 0
    private var calendar: Calendar { DayIdentity.week }

    var body: some View {
        let base = DayIdentity.date(for: anchor) ?? Date.now
        let month = calendar.date(byAdding: .month, value: offset, to: base) ?? base
        let days = DayIdentity.monthGrid(containing: month, calendar: calendar)
        let monthKey = DayIdentity.key(for: month)?.prefix(7)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 0))
        VStack(spacing: 6) {
            layout {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    if monthKey != store.todayKey.prefix(7) || (start != store.todayKey && end == nil && start != nil) {
                        Button {
                            offset = calendar.dateComponents([.month], from: calendar.dateInterval(of: .month, for: base)?.start ?? base,
                                                             to: Date.now).month ?? 0
                            select(DayIdentity.key(for: .now) ?? anchor)
                        } label: {
                            Text("Today").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                .frame(minWidth: 52, minHeight: 44).contentShape(Rectangle())
                        }
                    }
                    arrow(-1)
                    arrow(1)
                }
            }
            .padding(.leading, 10)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[weekday - 1])
                        .font(.caption.weight(.bold)).foregroundStyle(Daybook.muted)
                        .frame(height: 24)
                        .accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { key in
                    if key.prefix(7) == monthKey { cell(key) }
                    else { Color.clear.frame(height: 48).accessibilityHidden(true) }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 12).daybookCard()
    }

    private func arrow(_ delta: Int) -> some View {
        Button { offset += delta } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.subheadline.weight(.bold)).foregroundStyle(Daybook.ink)
                .iconFrame(44).contentShape(Rectangle())
        }
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
        .accessibilityIdentifier(delta < 0 ? "protocol.month.previous" : "protocol.month.next")
    }

    private func cell(_ key: String) -> some View {
        let onBreak = peptides.filter { $0.plannedBreak(on: key) != nil }
        let due = peptides.filter { ProtocolSchedule.isDue($0, on: key) }
        let edge = key == start || key == end
        let between = start.map { $0 < key } == true && end.map { key < $0 } == true
        let isToday = key == store.todayKey
        let label = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).month().day().year())
        return Button { select(key) } label: {
            VStack(spacing: 3) {
                Text(String(Int(key.suffix(2)) ?? 0))
                    .font(.subheadline.weight(edge || isToday ? .bold : .medium)).monospacedDigit()
                    .foregroundStyle(edge ? Daybook.onCobalt : isToday ? Daybook.cobalt : Daybook.ink)
                    .iconFrame(32)
                    .background { if edge { Circle().fill(Daybook.action) } else if isToday { Circle().fill(Daybook.tint) } }
                HStack(spacing: 2.5) {
                    ForEach(due.prefix(4)) { PeptideDot(color: $0.displayColor, size: 5) }
                    if !onBreak.isEmpty {
                        Image(systemName: "pause.fill").font(.system(size: 7, weight: .black)).foregroundStyle(Daybook.muted)
                    }
                }
                .frame(height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background { if between { Rectangle().fill(Daybook.tint).frame(height: 32).offset(y: -5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel([label, due.isEmpty ? nil : "Scheduled: \(due.map(\.name).formatted(.list(type: .and)))",
                             onBreak.isEmpty ? nil : "Planned break: \(onBreak.map(\.name).formatted(.list(type: .and)))"]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(edge || between ? .isSelected : [])
        .accessibilityIdentifier("protocol.day.\(key)")
    }
}
