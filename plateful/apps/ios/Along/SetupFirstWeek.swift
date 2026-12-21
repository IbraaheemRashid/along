import SwiftUI

/// One peptide's own schedule in setup. Every card starts unanswered: nothing
/// is copied from another peptide, and Along never suggests a frequency.
struct SetupScheduleCard: View {
    enum Mode: String, CaseIterable, Identifiable {
        case daily, days, weekly, later
        var id: String { rawValue }
        var title: String {
            switch self {
            case .daily: "Every day"
            case .days: "Specific days"
            case .weekly: "Once a week"
            case .later: "Set later"
            }
        }
    }

    let name: String
    /// Nil until the answer is complete, so a half-chosen schedule is never saved.
    @Binding var schedule: DoseSchedule?
    @State private var mode: Mode?
    @State private var days: Set<Int> = []
    @State private var time = DoseTime(hour: 8, minute: 0)

    var body: some View {
        SetupCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    PeptideDot(color: PeptideColor.default(for: Peptide.category(for: name)), size: 10)
                    Text(name).font(.headline).foregroundStyle(SetupTheme.ink)
                }
                SetupFlowLayout(spacing: 8) {
                    ForEach(Mode.allCases) { option in
                        SetupChip(title: option.title, selected: mode == option, leading: "circle",
                                  identifier: "setup.schedule.\(name).\(option.rawValue)") { choose(option) }
                    }
                }
                if mode == .days || mode == .weekly {
                    Text(mode == .weekly ? "Which day?" : "Which days?")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                    WeekdayPicker(selection: Binding(get: { days }, set: { days = $0; commit() }),
                                  single: mode == .weekly, identifier: "setup.schedule.\(name).weekday")
                }
                if let mode, mode != .later {
                    DatePicker("Time", selection: Binding(get: { date(for: time) }, set: { time = Self.doseTime(from: $0); commit() }),
                               displayedComponents: .hourAndMinute)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                        .accessibilityIdentifier("setup.schedule.\(name).time")
                }
                Text(summary)
                    .font(.caption).foregroundStyle(SetupTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("setup.schedule.\(name).summary")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.schedule.card.\(name)")
        .onAppear(perform: restore)
    }

    private var summary: String {
        switch mode {
        case nil: return "Choose how often you take \(name)."
        case .later: return "No schedule yet. Add one any time in Protocol."
        case .days where days.isEmpty: return "Choose the days you take \(name)."
        case .weekly where days.count != 1: return "Choose the day you take \(name)."
        default:
            guard let schedule, schedule.isValid else { return "" }
            return "\(schedule.summary) at \(schedule.timesSummary)"
        }
    }

    private func choose(_ option: Mode) {
        if option == .weekly && days.count > 1 { days = [] }
        mode = option
        commit()
    }

    private func commit() {
        switch mode {
        case .daily: schedule = .daily(at: time)
        case .days: schedule = days.isEmpty ? nil : .on(days, at: time)
        case .weekly: schedule = days.count == 1 ? .on(days, at: time) : nil
        case .later: schedule = .unscheduled
        case nil: schedule = nil
        }
    }

    /// Rebuilds the card from what was saved, e.g. after going Back.
    private func restore() {
        guard mode == nil, let schedule else { return }
        if let first = schedule.sortedTimes.first { time = first }
        switch schedule.kind {
        case .daily: mode = .daily
        case .weekdays:
            days = schedule.weekdays
            mode = schedule.weekdays.count == 1 ? .weekly : .days
        case .unscheduled: mode = .later
        case .interval: mode = nil
        }
    }

    private func date(for time: DoseTime) -> Date {
        Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
    }

    static func doseTime(from date: Date) -> DoseTime {
        DoseTime(hour: Calendar.current.component(.hour, from: date), minute: Calendar.current.component(.minute, from: date))
    }
}

/// One 1–5 rating with its scale words. Used by setup's baseline and the weekly check-in.
struct CheckInRatingRow: View {
    let measure: FeelingEntry.Measure
    var prompt: String?
    @Binding var rating: Int?
    var identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(prompt ?? measure.rawValue).font(.headline).foregroundStyle(SetupTheme.ink)
                Spacer(minLength: 8)
                Text(rating.flatMap(measure.word(for:)) ?? " ")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    let selected = rating == value
                    Button { rating = selected ? nil : value } label: {
                        Text("\(value)")
                            .font(.system(.body, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(selected ? Daybook.onCobalt : SetupTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(selected ? Daybook.cobalt : SetupTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Daybook.cobalt : SetupTheme.border))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .sensoryFeedback(.selection, trigger: selected)
                    .accessibilityLabel("\(value), \(measure.scale[value - 1])")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("\(identifier).\(value)")
                }
            }
            HStack {
                Text(measure.scale[0])
                Spacer()
                Text(measure.scale[4])
            }
            .font(.caption).foregroundStyle(SetupTheme.muted)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// Setup's value moment: log today's dose, or see the first week, before any price.
struct SetupFirstDoseView: View {
    @Environment(JournalStore.self) private var store
    @State private var showAlreadyTaken = false

    private var draft: SetupDraft { store.setup }

    var body: some View {
        let today = store.todayKey
        let week = draft.firstWeek(starting: today)
        let dueToday = Array(Set(week.first?.slots.map(\.peptide.name) ?? []))
            .sorted { draft.compounds.firstIndex(of: $0) ?? 0 < draft.compounds.firstIndex(of: $1) ?? 0 }
        // From the same week the card draws, so the highlighted slot matches by identity.
        let first = week.lazy.compactMap(\.slots.first).first
        SetupScrollPage {
            SetupHeading(title: dueToday.isEmpty ? "Your first week is set" : "Today’s the day",
                         subtitle: subtitle(dueToday: dueToday, first: first))
            if !dueToday.isEmpty {
                VStack(spacing: 10) {
                    ForEach(dueToday, id: \.self) { name in logRow(name, slotTime: week.first?.slots.first { $0.peptide.name == name }?.time) }
                }
                .padding(.top, SetupSpacing.section)
            }
            weekCard(week, first: first).padding(.top, SetupSpacing.section)
            let others = draft.compounds.filter { !dueToday.contains($0) }
            if !others.isEmpty {
                if showAlreadyTaken || others.contains(where: { draft.lastInjections[$0] != nil }) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Already taken today").font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                        ForEach(others, id: \.self) { logRow($0, slotTime: nil) }
                    }
                    .padding(.top, SetupSpacing.section)
                } else {
                    SetupTextButton(title: "I’ve already taken a dose today", identifier: "setup.first-dose.already") {
                        showAlreadyTaken = true
                    }
                    .padding(.top, 12)
                }
            }
        }
    }

    private func subtitle(dueToday: [String], first: DoseSlot?) -> String {
        if !dueToday.isEmpty { return "Taken it already? Log it now. It’s saved with your first week." }
        guard let first, let time = first.time else {
            return "Nothing is scheduled yet. Add a schedule any time in Protocol."
        }
        return "Your first dose: \(Self.dayName(first.dayKey, today: store.todayKey)) \(time.text)"
    }

    private func logRow(_ name: String, slotTime: DoseTime?) -> some View {
        let logged = draft.lastInjections[name] != nil
        return HStack(spacing: 12) {
            PeptideDot(color: PeptideColor.default(for: Peptide.category(for: name)), size: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline).foregroundStyle(SetupTheme.ink)
                Text(logged ? "Logged at \(draft.lastInjections[name]!.takenAt.formatted(date: .omitted, time: .shortened))"
                     : slotTime.map { "Due today at \($0.text)" } ?? "Not scheduled today")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted)
            }
            Spacer(minLength: 8)
            if logged {
                Button("Undo") { store.setup.lastInjections[name] = nil }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("setup.first-dose.undo.\(name)")
            } else {
                Button { store.setup.markTakenToday(name) } label: {
                    Label("Log it now", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Daybook.onCobalt)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Daybook.cobalt, in: Capsule())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("setup.first-dose.log.\(name)")
            }
        }
        .padding(14)
        .daybookCard()
        .sensoryFeedback(.success, trigger: logged) { _, now in now }
        .accessibilityElement(children: .contain)
    }

    private func weekCard(_ week: [(key: String, slots: [DoseSlot])], first: DoseSlot?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("YOUR NEXT 7 DAYS").font(.caption.weight(.semibold)).tracking(0.8).foregroundStyle(SetupTheme.muted)
                .padding(.bottom, 8)
            ForEach(week, id: \.key) { day in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(Self.dayName(day.key, today: store.todayKey, short: true))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                        .frame(width: 76, alignment: .leading)
                    if day.slots.isEmpty {
                        Text("Nothing scheduled").font(.subheadline).foregroundStyle(SetupTheme.muted)
                    } else {
                        SetupFlowLayout(spacing: 6) {
                            ForEach(day.slots) { slot in
                                let isFirst = slot.id == first?.id
                                Text("\(slot.peptide.name) \(slot.time?.text ?? "")")
                                    .font(.caption.weight(isFirst ? .bold : .medium))
                                    .foregroundStyle(isFirst ? Daybook.onCobalt : SetupTheme.ink)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(isFirst ? Daybook.cobalt : Daybook.paper, in: Capsule())
                                    .overlay(Capsule().strokeBorder(isFirst ? Color.clear : Daybook.edge, lineWidth: 0.6))
                                    .accessibilityLabel(isFirst ? "First dose: \(slot.peptide.name) at \(slot.time?.text ?? "")" : "\(slot.peptide.name) at \(slot.time?.text ?? "")")
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
                if day.key != week.last?.key { Divider() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(radius: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.first-week")
    }

    static func dayName(_ key: String, today: String, short: Bool = false) -> String {
        if key == today { return "Today" }
        if ProtocolSchedule.key(today, adding: 1) == key { return "Tomorrow" }
        guard let date = DayIdentity.date(for: key) else { return key }
        return date.formatted(.dateTime.weekday(short ? .abbreviated : .wide))
    }
}
