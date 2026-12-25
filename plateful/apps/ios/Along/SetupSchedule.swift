import SwiftUI

// MARK: - Days and times

struct SetupDoseTimePage: View {
    @Environment(JournalStore.self) private var store
    private var draft: SetupDraft { store.setup }

    var body: some View {
        if draft.compounds.isEmpty {
            SetupQuestionPage(title: "Set your schedule later", subtitle: "When you add your first peptide in Protocol, you can choose its days and times.") { EmptyView() }
        } else if draft.frequency == .varies {
            SetupQuestionPage(title: "When is each one scheduled?", subtitle: "Leave the days blank to set them later in Protocol.") {
                ForEach(draft.initialPeptides(startKey: store.todayKey), id: \.name) { own($0) }
            }
        } else {
            SetupQuestionPage(title: draft.frequency == .daily ? "What time of day?" : draft.frequency == .weekly ? "Which day, and when?" : "Which days, and when?",
                              subtitle: draft.compounds.joined(separator: " · ")) {
                shared
            }
        }
    }

    /// One schedule for every peptide.
    private var shared: some View {
        FormCard {
            if draft.frequency != .daily {
                VStack(alignment: .leading, spacing: 10) {
                    Text(draft.frequency == .weekly ? "Dose day" : "Dose days").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                    WeekdayPicker(selection: Binding(get: { store.setup.sharedWeekdays }, set: { store.setup.sharedWeekdays = $0 }),
                                  single: draft.frequency == .weekly, identifier: "setup.weekday")
                }
                .padding(.vertical, 16)
            }
            FormLine(title: "Dose time", first: draft.frequency == .daily) {
                Text(draft.doseTime.formatted(date: .omitted, time: .shortened)).font(.body.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Daybook.cobalt).contentTransition(.numericText())
            }
            DatePicker("Dose time", selection: Binding(get: { draft.doseTime }, set: { date in
                let time = Self.time(from: date)
                store.setup.doseHour = time.hour
                store.setup.doseMinute = time.minute
            }), displayedComponents: .hourAndMinute)
                .wheelInCard()
                .accessibilityIdentifier("setup.dose-time")
        }
    }

    private func own(_ peptide: TrackedPeptide) -> some View {
        let name = peptide.name
        let schedule = draft.peptideSchedules[name]
        return FormCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    PeptideBadge(name: name, color: peptide.displayColor, size: 36)
                    Text(name).font(.headline).foregroundStyle(Daybook.ink)
                    Spacer(minLength: 8)
                    if schedule == nil { Text("Not set").font(.subheadline).foregroundStyle(Daybook.muted) }
                }
                WeekdayPicker(selection: weekdays(for: name), identifier: "setup.weekday.\(name)")
            }
            .padding(.vertical, 14)
            if let time = schedule?.times.first {
                FormLine(title: "Dose time") {
                    DatePicker("Dose time", selection: Binding(get: { time.date(on: store.todayKey) ?? .now }, set: { date in
                        store.setup.peptideSchedules[name]?.times = [Self.time(from: date)]
                    }), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .accessibilityLabel("\(name) dose time")
                        .accessibilityIdentifier("setup.dose-time.\(name)")
                }
            }
        }
    }

    private func weekdays(for name: String) -> Binding<Set<Int>> {
        Binding(get: { store.setup.peptideSchedules[name]?.weekdays ?? [] }, set: { days in
            let time = store.setup.peptideSchedules[name]?.times.first ?? DoseTime(hour: draft.doseHour, minute: draft.doseMinute)
            store.setup.peptideSchedules[name] = days.isEmpty ? nil : .on(days, at: time)
        })
    }

    private static func time(from date: Date) -> DoseTime {
        DoseTime(hour: Calendar.current.component(.hour, from: date), minute: Calendar.current.component(.minute, from: date))
    }
}

struct WeekdayPicker: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selection: Set<Int>
    var single = false
    var identifier: String

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 5))
        layout { days }.sensoryFeedback(.selection, trigger: selection)
    }

    private var days: some View {
        let calendar = Calendar.current
        return ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { day in
            let selected = selection.contains(day)
            Button {
                if selected { selection.remove(day) }
                else if single { selection = [day] }
                else { selection.insert(day) }
            } label: {
                Text(typeSize.isAccessibilitySize ? calendar.weekdaySymbols[day - 1] : calendar.shortWeekdaySymbols[day - 1])
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(selected ? Daybook.onCobalt : Daybook.ink)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(selected ? Daybook.action : Daybook.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel(calendar.weekdaySymbols[day - 1])
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("\(identifier).\(day)")
        }
    }
}

// MARK: - Reminders

/// Shows the notification someone is about to agree to, for their own first dose.
struct SetupRemindersPage: View {
    @Environment(JournalStore.self) private var store
    var error: String?

    var body: some View {
        let scheduled = store.setup.initialPeptides(startKey: store.todayKey).filter { $0.schedule.kind != .unscheduled }
        SetupQuestionPage(title: "Want a reminder when a dose is due?", subtitle: "They follow your schedule. Log or snooze without opening the app.") {
            if let first = scheduled.first {
                NotificationPreview(source: DoseReminderSource(id: "setup", name: first.name, cadence: .daily, times: []), isPrivate: false)
            }
            FormCard {
                ForEach(Array(scheduled.enumerated()), id: \.offset) { index, peptide in
                    PeptideScheduleRow(peptide: peptide, first: index == 0)
                }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
                    .font(.footnote.weight(.medium)).foregroundStyle(Daybook.caution)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                    .accessibilityIdentifier("setup.reminders.notice")
            }
        }
    }
}

/// A peptide with its days and times, for lists inside a form card.
struct PeptideScheduleRow<Detail: View>: View {
    var peptide: TrackedPeptide
    var first: Bool
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge).padding(.leading, 52) }
            HStack(alignment: .top, spacing: 12) {
                PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(peptide.name).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(peptide.schedule.kind == .unscheduled ? "No schedule yet" : "\(peptide.schedule.summary) · \(peptide.schedule.timesSummary)")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                    detail
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
        }
    }
}

extension PeptideScheduleRow where Detail == EmptyView {
    init(peptide: TrackedPeptide, first: Bool) {
        self.init(peptide: peptide, first: first) { EmptyView() }
    }
}
