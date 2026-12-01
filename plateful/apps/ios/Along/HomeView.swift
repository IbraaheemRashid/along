import SwiftUI

/// Home shows the selected day's dose records and scheduled actions.
struct HomeView: View {
    @Environment(JournalStore.self) private var store
    @State private var selectedDay: String?
    @State private var feedback = 0
    @State private var sheet: DoseSheet.Mode?
    @State private var showPeptides = false
    @State private var addPeptide: PeptideEditor.Mode?

    private var today: String { store.todayKey }
    private var day: String { selectedDay ?? today }
    private var slots: [DoseSlot] { store.slots(on: day) }
    private var scheduled: [DoseSlot] { slots.filter { !$0.isExtra } }
    private var isToday: Bool { day == today }
    private var isFuture: Bool { day > today }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                DayStrip(selected: day, today: today, fraction: fraction(on:)) { selectedDay = $0 }
                doses
                if scheduled.isEmpty && !store.journal.protocolPeptides.isEmpty {
                    Text(isToday ? "No doses scheduled today." : "No doses scheduled for this day.")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                        .accessibilityIdentifier("today.day-off")
                }
                if isToday, let next = ProtocolSchedule.nextDose(after: store.referenceDate, peptides: store.journal.protocolPeptides, logs: store.journal.protocolLogs) {
                    nextDose(next.slot, at: next.at)
                }
                if isToday && store.journal.protocolPeptides.contains(where: { !$0.isPaused && $0.schedule.kind == .unscheduled }) {
                    Button("Set a peptide schedule") { showPeptides = true }
                        .accessibilityIdentifier("today.set-schedule")
                }
                if !scheduled.isEmpty { summary }
            }
            .padding(.horizontal, 20).padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .overlay(alignment: .bottomTrailing) {
            if !store.journal.protocolPeptides.isEmpty && !isFuture {
                Button { sheet = .extra(dayKey: day) } label: {
                    Label("Extra dose", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.inverseInk)
                        .padding(.horizontal, 16).frame(minHeight: 48).background(SetupTheme.ink, in: Capsule())
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Log an extra dose").accessibilityIdentifier("today.log-extra")
                .padding(.trailing, 20).padding(.bottom, 16)
            }
        }
        .sheet(item: $sheet) { DoseSheet(mode: $0) }
        .sheet(isPresented: $showPeptides) { ProtocolPeptidesView() }
        .sheet(item: $addPeptide) { PeptideEditor(mode: $0) }
        .sensoryFeedback(.success, trigger: feedback)
        .onChange(of: store.todayKey) { _, _ in selectedDay = nil }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DayIdentity.formatted(key: today, rawDate: store.referenceDate, style: .dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline.weight(.medium)).foregroundStyle(SetupTheme.muted)
                    .accessibilityIdentifier("today.date")
                Text("Home").font(.system(size: 30, weight: .bold)).tracking(-0.6).foregroundStyle(SetupTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today.title")
            }
            Spacer(minLength: 12)
            if !store.journal.protocolPeptides.isEmpty && store.journal.protocolPeptides.count < TrackedPeptide.limit {
                Button { addPeptide = .add } label: {
                    Label("Peptide", systemImage: "plus").font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(SetupTheme.ink)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(SetupTheme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(SetupTheme.border))
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Add a peptide")
                .accessibilityIdentifier("today.add-another-peptide")
                .padding(.bottom, 2)
            }
        }
        .padding(.top, 8)
    }

    private func fraction(on key: String) -> Double? {
        let due = store.slots(on: key).filter { !$0.isExtra }
        guard !due.isEmpty else { return nil }
        return Double(due.filter { $0.log != nil }.count) / Double(due.count)
    }

    private var dayTitle: String {
        if isToday { return "Today" }
        if ProtocolSchedule.key(today, adding: -1) == day { return "Yesterday" }
        if ProtocolSchedule.key(today, adding: 1) == day { return "Tomorrow" }
        return DayIdentity.formatted(key: day, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.abbreviated))
    }

    private var summary: some View {
        let taken = scheduled.filter(\.isTaken).count
        let skipped = scheduled.filter(\.isSkipped).count
        let recorded = taken + skipped
        let complete = recorded == scheduled.count
        return AppCard(padding: 22) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(dayTitle).font(.subheadline.weight(.medium)).foregroundStyle(SetupTheme.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(isFuture ? scheduled.count : recorded)").font(.system(size: 44, weight: .bold)).contentTransition(.numericText())
                        if !isFuture {
                            Text("/ \(scheduled.count)").font(.system(size: 22, weight: .semibold)).foregroundStyle(SetupTheme.muted)
                        }
                    }.tracking(-1)
                    Text(isFuture ? "planned" : "\(taken) taken · \(skipped) skipped")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                }
                .foregroundStyle(SetupTheme.ink)
                Spacer()
                DoseRing(fraction: Double(recorded) / Double(scheduled.count), lineWidth: 9,
                         tint: complete ? SetupTheme.success : SetupTheme.ink) {
                    Image(systemName: complete ? "checkmark" : "syringe")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(complete ? SetupTheme.success : SetupTheme.ink)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 96, height: 96)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.summary")
    }

    private func nextDose(_ slot: DoseSlot, at moment: Date) -> some View {
        let calendar = Calendar.current
        let when = calendar.isDateInToday(moment) ? moment.formatted(date: .omitted, time: .shortened)
            : moment.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        return Button {
            if slot.dayKey == today { sheet = .slot(slot) }
            else { selectedDay = slot.dayKey }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "clock").font(.system(size: 15, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    .frame(width: 36, height: 36).background(SetupTheme.surface, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next dose").font(.caption).foregroundStyle(SetupTheme.muted)
                    HStack(spacing: 6) {
                        PeptideDot(color: slot.peptide.displayColor)
                        Text([slot.peptide.name, slot.peptide.amountText].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                    }
                }
                Spacer()
                Text(when).font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(SetupTheme.muted)
            }
            .padding(12)
            .background(SetupTheme.iconTile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.next")
    }

    @ViewBuilder private var doses: some View {
        let history = Dictionary(grouping: store.journal.protocolLogs.filter {
            $0.status == .taken && $0.dayKey <= day && ($0.spot != nil || $0.site != nil)
        }, by: \.peptideID)
        VStack(alignment: .leading, spacing: 12) {
            if store.journal.protocolPeptides.isEmpty {
                emptyProtocol
            } else if !slots.isEmpty {
                let title = isToday ? "Today’s doses" : "Doses"
                AppSectionTitle(title: scheduled.isEmpty ? "Extra doses" : title, trailing: "\(slots.count)")
                ForEach(slots) { slot in
                    DoseRow(slot: slot, isToday: isToday, isFuture: isFuture,
                            lastSite: lastSite(before: slot, in: history[slot.peptide.id] ?? []),
                            open: { open(slot) }, log: { record(slot, as: .taken) },
                            skip: { record(slot, as: .skipped) })
                }
            }
        }
    }

    private var emptyProtocol: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your protocol is empty").font(.headline).foregroundStyle(SetupTheme.ink)
                Text("Add each peptide with the schedule you’ve chosen. Along keeps track of every dose from there.")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Add a peptide", symbol: "plus", identifier: "today.add-peptide") { showPeptides = true }
            }
        }
    }

    private func lastSite(before slot: DoseSlot, in records: [DoseLog]) -> String? {
        guard slot.log == nil, !isFuture else { return nil }
        let cutoff = isToday ? Date.now : slot.time?.date(on: slot.dayKey)
        let previous = records.lazy.filter { log in
            log.dayKey < slot.dayKey || cutoff.map { log.takenAt <= $0 } == true
        }.max { $0.takenAt < $1.takenAt }
        guard let previous, let site = previous.spot?.shortTitle ?? previous.site?.shortTitle else { return nil }
        let date = DayIdentity.formatted(key: previous.dayKey, rawDate: previous.takenAt)
        return "Last recorded site: \(site) · \(date)"
    }

    private func open(_ slot: DoseSlot) {
        guard slot.dayKey <= today, let current = store.slots(on: slot.dayKey).first(where: { $0.id == slot.id }) else { return }
        sheet = .slot(current)
    }

    private func record(_ slot: DoseSlot, as status: DoseLog.Status) {
        guard slot.dayKey <= today, let current = store.slots(on: slot.dayKey).first(where: { $0.id == slot.id }) else { return }
        // A rapid second tap may still carry the unlogged row from the previous render.
        guard current.log == nil else { sheet = .slot(current); return }
        if current.dayKey != today && status == .taken { sheet = .slot(current); return }
        let moment = current.dayKey == today ? .now : current.time?.date(on: current.dayKey) ?? DayIdentity.date(for: current.dayKey) ?? .now
        if store.logDose(current, status: status, at: moment) {
            feedback += 1
            if status == .taken { store.showToast("\(current.peptide.name) logged") }
        }
    }
}

private struct DoseRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let slot: DoseSlot
    let isToday: Bool
    let isFuture: Bool
    let lastSite: String?
    let open: () -> Void
    let log: () -> Void
    let skip: () -> Void

    private var detail: String {
        var parts: [String] = []
        if let time = slot.time { parts.append(time.text) }
        if let amount = slot.log == nil ? slot.peptide.amountText : slot.log?.amountText { parts.append(amount) }
        if slot.isExtra { parts.append("Extra dose") }
        if let record = slot.log {
            if record.status == .skipped {
                parts.append("Skipped")
            } else {
                parts.append("Taken at \(record.takenAt.formatted(date: .omitted, time: .shortened))")
                if let site = record.spot?.shortTitle ?? record.site?.shortTitle { parts.append(site) }
            }
        } else if !isToday && !isFuture {
            parts.append("No record")
        }
        return parts.joined(separator: " · ")
    }

    private var stateLabel: String {
        if slot.isTaken { return "Taken" }
        if slot.isSkipped { return "Skipped" }
        return isFuture ? "Planned" : "No record"
    }

    private var rowID: String { "today.dose.\(slot.peptide.name)" }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            if isFuture {
                information
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(stateLabel)
                    .accessibilityIdentifier(rowID)
            } else {
                Button(action: open) {
                    HStack(spacing: 8) {
                        information
                        if slot.log != nil {
                            Text("Edit").font(.subheadline.weight(.semibold))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel([slot.peptide.name, detail, lastSite].compactMap { $0 }.joined(separator: ", "))
                .accessibilityValue(stateLabel)
                .accessibilityHint(slot.log == nil ? "Opens dose details and skip options" : "Opens this saved record for editing")
                .accessibilityIdentifier(rowID)
            }
            if !isFuture, slot.log == nil {
                Button(action: log) {
                    Text(isToday ? "Log as taken" : "Add record")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SetupTheme.inverseInk)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(SetupTheme.ink, in: Capsule())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("\(isToday ? "Log as taken" : "Add record"), \(slot.peptide.name), \(slot.time?.text ?? "")")
                .accessibilityIdentifier("\(rowID).toggle")
            }
        }
        .padding(14)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(slot.isTaken ? SetupTheme.ink : SetupTheme.border))
        .contextMenu {
            if !isFuture, slot.log == nil, !slot.isExtra {
                Button(action: skip) { Label("Skip this dose", systemImage: "forward") }
            }
        }
    }

    private var information: some View {
        HStack(spacing: 12) {
            PeptideBadge(name: slot.peptide.name, color: slot.peptide.displayColor, dimmed: slot.isSkipped)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(slot.peptide.name).font(.body.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(SetupTheme.muted)
                if let lastSite {
                    Text(lastSite).font(.footnote).foregroundStyle(SetupTheme.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(SetupTheme.ink)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// Scrollable strip of days with a completion ring under each date.
struct DayStrip: View {
    var selected: String
    var today: String
    var fraction: (String) -> Double?
    var select: (String) -> Void

    private var days: [String] {
        let nearby = (-27...3).compactMap { ProtocolSchedule.key(today, adding: $0) }
        return nearby.contains(selected) ? nearby : (nearby + [selected]).sorted()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { key in cell(key) }
            }
            .padding(.horizontal, 2)
        }
        .defaultScrollAnchor(.trailing)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func cell(_ key: String) -> some View {
        let isSelected = key == selected, isFuture = key > today
        let weekday = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.narrow))
        let number = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day())
        return Button { select(key) } label: {
            VStack(spacing: 6) {
                Text(weekday).font(.caption2.weight(.semibold)).foregroundStyle(isSelected ? SetupTheme.ink : SetupTheme.muted)
                DoseRing(fraction: fraction(key), lineWidth: 3, tint: isFuture ? SetupTheme.disabled : SetupTheme.ink) {
                    Text(number).font(.system(size: 14, weight: key == today ? .bold : .medium))
                        .foregroundStyle(isFuture ? SetupTheme.muted : SetupTheme.ink)
                }
                .frame(width: 34, height: 34)
            }
            .padding(.vertical, 8).frame(width: 46)
            .background(isSelected ? SetupTheme.surface : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(isSelected ? SetupTheme.border : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("today.day.\(key)")
    }
}
