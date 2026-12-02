import SwiftUI

/// Home shows the selected day's dose records and scheduled actions.
struct HomeView: View {
    @Environment(JournalStore.self) private var store
    @State private var selectedDay: String?
    @State private var feedback = 0
    @State private var sheet: DoseSheet.Mode?
    @State private var showAskAlong = false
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
                Button { showAskAlong = true } label: {
                    Label("Ask Along", systemImage: "bubble.left.and.text.bubble.right")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .buttonStyle(.plain).accessibilityIdentifier("today.ask-along")
                DayStrip(selected: day, today: today, fraction: fraction(on:)) { selectedDay = $0 }
                doses
                if scheduled.isEmpty && !store.journal.protocolPeptides.isEmpty {
                    Text(isToday ? "No doses scheduled today." : "No doses scheduled for this day.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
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
                    Label("Extra dose", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.onCobalt)
                        .padding(.horizontal, 16).frame(minHeight: 48).background(Daybook.cobalt, in: Capsule())
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Log an extra dose").accessibilityIdentifier("today.log-extra")
                .padding(.trailing, 20).padding(.bottom, 16)
            }
        }
        .sheet(isPresented: $showAskAlong) { AskAlongView() }
        .sheet(item: $sheet) { DoseSheet(mode: $0) }
        .sheet(isPresented: $showPeptides) { ProtocolPeptidesView() }
        .sheet(item: $addPeptide) { PeptideEditor(mode: $0) }
        .sensoryFeedback(.success, trigger: feedback)
        .onChange(of: store.todayKey) { _, _ in selectedDay = nil }
    }

    private var header: some View {
        HStack(alignment: .center) {
            DaybookTitle(title: isToday ? "Today" : "Schedule", motif: .book,
                         subtitle: DayIdentity.formatted(key: day, rawDate: store.referenceDate, style: .dateTime.weekday(.wide).day().month(.wide)),
                         titleID: "today.title")
            if !store.journal.protocolPeptides.isEmpty && store.journal.protocolPeptides.count < TrackedPeptide.limit {
                Button { addPeptide = .add } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .frame(width: 44, height: 44)
                        .daybookCard(radius: 22)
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
                    Text(dayTitle).font(.subheadline.weight(.medium)).foregroundStyle(Daybook.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(isFuture ? scheduled.count : recorded)").font(.system(size: 44, weight: .bold)).contentTransition(.numericText())
                        if !isFuture {
                            Text("/ \(scheduled.count)").font(.system(size: 22, weight: .semibold)).foregroundStyle(Daybook.muted)
                        }
                    }.tracking(-1)
                    Text(isFuture ? "planned" : "\(taken) taken · \(skipped) skipped")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .foregroundStyle(Daybook.ink)
                Spacer()
                DoseRing(fraction: Double(recorded) / Double(scheduled.count), lineWidth: 6,
                         tint: Daybook.cobalt) {
                    Image(systemName: complete ? "checkmark" : "calendar")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 72, height: 72)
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
                Image(systemName: "clock").font(.system(size: 15, weight: .semibold)).foregroundStyle(Daybook.ink)
                    .frame(width: 36, height: 36).background(Daybook.surface, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next dose").font(.caption).foregroundStyle(Daybook.muted)
                    HStack(spacing: 6) {
                        PeptideDot(color: slot.peptide.displayColor)
                        Text([slot.peptide.name, slot.peptide.amountText].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    }
                }
                Spacer()
                Text(when).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Daybook.muted)
            }
            .padding(12)
            .daybookCard(fill: Daybook.sage, raised: false, radius: 18)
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
                Text("Your protocol is empty").font(.headline).foregroundStyle(Daybook.ink)
                Text("Add each peptide with the schedule you’ve chosen. Along keeps track of every dose from there.")
                    .font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Add a peptide", symbol: "plus", identifier: "today.add-peptide") { addPeptide = .add }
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
                    Text(isToday ? "Log dose" : "Add record")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Daybook.onCobalt)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Daybook.cobalt, in: Capsule())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("\(isToday ? "Log as taken" : "Add record"), \(slot.peptide.name), \(slot.time?.text ?? "")")
                .accessibilityIdentifier("\(rowID).toggle")
            }
        }
        .padding(.horizontal, 17).padding(.vertical, 15)
        .daybookCard(fill: slot.log == nil ? Daybook.surface : Daybook.sage, raised: slot.log == nil)
        .contextMenu {
            if !isFuture, slot.log == nil, !slot.isExtra {
                Button(action: skip) { Label("Skip this dose", systemImage: "forward") }
            }
        }
    }

    private var information: some View {
        HStack(spacing: 12) {
            PeptideDot(color: slot.peptide.displayColor, size: 9)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(slot.peptide.name).font(.body.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(Daybook.muted)
                if let lastSite {
                    Text(lastSite).font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Daybook.ink)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// Dates with scheduled doses show a small completion bar.
struct DayStrip: View {
    @ScaledMetric(relativeTo: .caption) private var minimumCellWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var numberSize: CGFloat = 36
    var selected: String
    var today: String
    var fraction: (String) -> Double?
    var select: (String) -> Void

    private var days: [String] {
        let nearby = (-27...3).compactMap { ProtocolSchedule.key(today, adding: $0) }
        return nearby.contains(selected) ? nearby : (nearby + [selected]).sorted()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { key in
                        cell(key)
                            .containerRelativeFrame(.horizontal) { width, _ in
                                max(44, minimumCellWidth, (width - 24) / 7)
                            }
                            .id(key)
                    }
                }
            }
            .defaultScrollAnchor(.trailing)
            .onChange(of: selected, initial: true) { _, day in
                proxy.scrollTo(day, anchor: .center)
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func cell(_ key: String) -> some View {
        let isSelected = key == selected, isFuture = key > today
        let completion = fraction(key)
        let weekday = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.abbreviated))
        let number = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day())
        return Button { select(key) } label: {
            VStack(spacing: 6) {
                Text(weekday).font(.caption.weight(.medium)).foregroundStyle(isSelected ? Daybook.ink : Daybook.muted)
                    .fixedSize()
                Text(number).font(.body.weight(key == today || isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Daybook.onCobalt : (isFuture ? Daybook.muted : Daybook.ink))
                    .fixedSize().frame(minWidth: numberSize, minHeight: numberSize)
                    .background(isSelected ? Daybook.cobalt : Color.clear,
                                in: RoundedRectangle(cornerRadius: numberSize * 0.36, style: .continuous))
                Capsule().fill(Daybook.cobalt.opacity(0.55))
                    .frame(width: 14, height: 3)
                    .overlay(alignment: .leading) {
                        if let value = completion {
                            Capsule().fill(Daybook.cobalt).frame(width: 14 * value, height: 3)
                        }
                    }
                    .opacity(completion == nil ? 0 : 1)
            }
            .padding(.vertical, 4).frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(completion.map { "\(Int(($0 * 100).rounded())) percent recorded" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("today.day.\(key)")
    }
}
