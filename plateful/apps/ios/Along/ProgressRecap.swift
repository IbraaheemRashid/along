import SwiftUI

/// The last seven days at a glance. Only saved records count: nothing is
/// extrapolated, and a day without an entry stays blank.
struct ProgressRecap: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let open: (ProgressScreen.Segment) -> Void
    let openDay: (String) -> Void
    let logWeight: () -> Void
    @State private var showPlan = false
    @State private var reflection = false
    private var journal: Journal { store.journal }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if journal.offersStartingWeight { startingWeight }
            WeekDoseCard(openDay: openDay)
            if !journal.protocolPeptides.isEmpty { ConsistencyCard() }
            if journal.showWeight, !journal.weights.isEmpty { weight }
            if journal.orderedFeelings.isEmpty { firstCheckIn } else { FeelingWeekCard() }
            if let profile = journal.setupProfile, profile.weeklyQuestion != nil || !profile.letter.isEmpty {
                reflection(profile)
            }
        }
        .sheet(isPresented: $showPlan) { WeightPlanView() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.recap")
    }

    // MARK: Weight

    private var startingWeight: some View {
        HStack(spacing: 4) {
            Button(action: logWeight) {
                HStack(spacing: 14) {
                    Image(systemName: "scalemass.fill").font(.title3).foregroundStyle(Daybook.cobalt)
                        .iconFrame(44).background(Daybook.tint, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add your starting weight").font(.headline).foregroundStyle(Daybook.ink)
                        Text("Your trend builds from here.").font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .multilineTextAlignment(.leading).contentShape(Rectangle())
            }
            .accessibilityIdentifier("recap.weight.add")
            Button("Dismiss weight prompt", systemImage: "xmark") {
                store.updateJournal { $0.weightPromptDismissed = true }
            }
            .labelStyle(.iconOnly).font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted)
            .iconFrame(44).contentShape(Rectangle())
            .accessibilityIdentifier("recap.weight.dismiss")
        }
        .buttonStyle(SetupPressStyle())
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 12)
        .daybookCard()
    }

    private var weight: some View {
        let entries = journal.weights.sorted { $0.displayDate < $1.displayDate }
        let unit = journal.weightUnit
        let isLarge = typeSize.isAccessibilitySize
        let summary = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        return VStack(alignment: .leading, spacing: 0) {
            Button { open(.weight) } label: {
                VStack(alignment: .leading, spacing: 14) {
                    summary {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Weight").font(.headline).foregroundStyle(Daybook.ink)
                            if let latest = entries.last {
                                BigFigure(value: unit.display(latest.kilograms).formatted(.number.precision(.fractionLength(1))),
                                          unit: unit.rawValue, size: 34)
                                Text(entries.count > 1 ? change(from: entries[0], to: latest) : "Logged \(latest.shortDate)")
                                    .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if !isLarge { Spacer(minLength: 0) }
                        if entries.count > 1 {
                            Sparkline(points: entries.suffix(30).map { ($0.displayDate.timeIntervalSinceReferenceDate, $0.kilograms) })
                                .frame(maxWidth: isLarge ? .infinity : 128).frame(height: 58)
                        }
                        if !isLarge {
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                        }
                    }
                    if let goal = store.medals.weightGoal {
                        VStack(alignment: .leading, spacing: 7) {
                            if !goal.maintaining {
                                MeterBar(fraction: goal.current, color: Daybook.action)
                                    .accessibilityElement().accessibilityLabel("Weight goal progress")
                                    .accessibilityValue("\(Int(goal.current * 100)) percent")
                            }
                            HStack {
                                Text("Start \(unit.weightLabel(goal.start))")
                                Spacer(minLength: 8)
                                Text("Goal \(unit.weightLabel(goal.target))").foregroundStyle(Daybook.ink)
                            }
                            .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                        }
                    } else if let plan = journal.activePlan, plan.kind == .range {
                        MaintenanceSummary(plan: plan)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                .multilineTextAlignment(.leading)
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("recap.weight")
            if store.medals.weightGoal?.firstKey(at: 100) != nil {
                Divider().overlay(Daybook.edge).padding(.top, 14)
                Button { showPlan = true } label: {
                    Label("Goal reached. Review your plan", systemImage: "trophy.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                }
                .accessibilityIdentifier("recap.review")
                .padding(.bottom, -10)
            }
        }
        .padding(18).daybookCard()
    }

    private func change(from first: WeightEntry, to latest: WeightEntry) -> String {
        let unit = journal.weightUnit
        let delta = unit.display(latest.kilograms - first.kilograms)
        let since = DayIdentity.short(key: first.dateKey, rawDate: first.date)
        guard abs(delta) >= 0.05 else { return "No change since \(since)" }
        return "\(abs(delta).formatted(.number.precision(.fractionLength(1)))) \(unit.rawValue) \(delta < 0 ? "lower" : "higher") since \(since)"
    }

    // MARK: Feelings and reflection

    private var firstCheckIn: some View {
        VStack(alignment: .leading, spacing: 8) {
            CheckInCard()
            if journal.setupProfile?.obstacles.contains(.response) == true {
                Text("You said this was hard to remember. A tap a day keeps the record for you.")
                    .font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 6)
            }
        }
    }

    private func reflection(_ profile: SetupDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let question = profile.weeklyQuestion {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your question this week").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
                    Text(question).font(.title3.weight(.semibold)).foregroundStyle(Daybook.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 14) {
                if profile.weeklyQuestion != nil {
                    AppCapsuleButton(title: "Write a note", symbol: "square.and.pencil", expands: false, identifier: "recap.reflect") { reflection = true }
                }
                FutureLetterButton()
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
        .sheet(isPresented: $reflection) {
            NoteEditorSheet(mode: .new(peptideID: nil), prompt: profile.weeklyQuestion)
        }
    }
}

// MARK: - The week

/// Seven days of doses, one capsule per dose in the peptide's own colour.
private struct WeekDoseCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var figure: CGFloat = 46
    var openDay: (String) -> Void

    fileprivate enum Mark: Equatable { case logged, planned, skipped, noRecord }
    fileprivate struct Dose: Identifiable {
        let id: String
        let peptide: TrackedPeptide
        let mark: Mark
    }
    private struct Day: Identifiable {
        let id: String
        let doses: [Dose]
        var logged: Int { doses.filter { $0.mark == .logged }.count }
    }

    private static let tallest: CGFloat = 120

    private var days: [Day] {
        let today = store.todayKey
        return (-6...0).compactMap { ProtocolSchedule.key(today, adding: $0) }.map { key in
            // Logged doses sit on the baseline, so the solid part of each column reads as the count.
            let order: [Mark] = [.logged, .planned, .skipped, .noRecord]
            let doses = store.slots(on: key).map { slot in
                Dose(id: slot.id, peptide: slot.peptide,
                     mark: slot.isTaken ? .logged : slot.isSkipped ? .skipped : key == today ? .planned : .noRecord)
            }
            return Day(id: key, doses: order.flatMap { mark in doses.filter { $0.mark == mark } })
        }
    }

    var body: some View {
        let days = days
        let all = days.flatMap(\.doses)
        VStack(alignment: .leading, spacing: 16) {
            headline(days)
            chart(days)
            if !all.isEmpty { key(all) }
        }
        .padding(18)
        .daybookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recap.week")
    }

    private func headline(_ days: [Day]) -> some View {
        let counts = Dictionary(grouping: days.flatMap(\.doses), by: \.mark).mapValues(\.count)
        let logged = counts[.logged] ?? 0
        let scheduled = days.reduce(0) { $0 + store.slots(on: $1.id).filter { !$0.isExtra && ($0.log != nil || isPast($0)) }.count }
        let onPlan = days.reduce(0) { $0 + store.slots(on: $1.id).filter { !$0.isExtra && $0.isTaken }.count }
        let extras = logged - onPlan
        let details = [extras > 0 ? "\(extras) extra" : nil,
                       counts[.skipped].map { "\($0) skipped" },
                       counts[.noRecord].map { "\($0) with no record" }].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 2) {
            Text("Last 7 days").font(.headline).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
            if logged == 0 && scheduled == 0 {
                Text("Doses you log stack up here, day by day.")
                    .font(.subheadline).foregroundStyle(Daybook.muted).padding(.top, 2)
            } else {
                // Large text puts the words under the figure instead of in a narrow column beside it.
                let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 7))
                line {
                    Text("\(scheduled > 0 ? onPlan : logged)")
                        .font(.system(size: figure, weight: .bold)).tracking(-1)
                        .foregroundStyle(Daybook.ink).contentTransition(.numericText())
                    Text(scheduled > 0 ? "of \(scheduled) planned doses logged" : logged == 1 ? "dose logged" : "doses logged")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
                if !details.isEmpty {
                    Text(details.joined(separator: ", ")).font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func isPast(_ slot: DoseSlot) -> Bool {
        slot.dayKey < store.todayKey || (slot.time?.date(on: slot.dayKey) ?? .distantFuture) <= max(store.referenceDate, .now)
    }

    private func chart(_ days: [Day]) -> some View {
        let most = CGFloat(max(days.map(\.doses.count).max() ?? 0, 3))
        let gap: CGFloat = most > 8 ? 2 : 3
        let unit = min(24, (Self.tallest - gap * (most - 1)) / most)
        let height = unit * most + gap * (most - 1)
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(days) { day in
                Button { openDay(day.id) } label: {
                    VStack(spacing: 8) {
                        VStack(spacing: gap) {
                            Spacer(minLength: 0)
                            ForEach(day.doses.reversed()) { DoseCapsule(mark: $0.mark, color: $0.peptide.displayColor.color).frame(height: unit) }
                            if day.doses.isEmpty {
                                Capsule().fill(Daybook.edge).frame(width: 14, height: 3)
                            }
                        }
                        .frame(width: 26, height: height)
                        VStack(spacing: 1) {
                            Text(DayIdentity.formatted(key: day.id, rawDate: .now, style: .dateTime.weekday(.narrow)))
                                .font(.caption2.weight(.bold))
                            Text(DayIdentity.formatted(key: day.id, rawDate: .now, style: .dateTime.day()))
                                .font(.footnote.weight(.bold)).monospacedDigit()
                        }
                        .foregroundStyle(day.id == store.todayKey ? Daybook.cobalt : Daybook.muted)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DayIdentity.formatted(key: day.id, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityValue(spoken(day))
                .accessibilityHint("Opens this day")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("recap.day.\(day.id)")
            }
        }
        .animation(DaybookMotion.out(0.35), value: days.map(\.logged))
    }

    private func spoken(_ day: Day) -> String {
        guard !day.doses.isEmpty else { return "Nothing planned or logged" }
        return day.doses.map { dose in
            switch dose.mark {
            case .logged: "\(dose.peptide.name) logged"
            case .planned: "\(dose.peptide.name) planned"
            case .skipped: "\(dose.peptide.name) skipped"
            case .noRecord: "\(dose.peptide.name), no record"
            }
        }.joined(separator: ", ")
    }

    /// Names every colour and mark on the chart, with the week's count for each peptide.
    private func key(_ doses: [Dose]) -> some View {
        let peptides = store.journal.protocolPeptides.filter { peptide in doses.contains { $0.peptide.id == peptide.id } }
        let marks = [Mark.planned, .skipped, .noRecord].filter { mark in doses.contains { $0.mark == mark } }
        return SetupFlowLayout(spacing: 14) {
            ForEach(peptides) { peptide in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(peptide.displayColor.color).frame(width: 14, height: 9)
                    Text(peptide.name).foregroundStyle(Daybook.ink)
                    let logged = doses.filter { $0.peptide.id == peptide.id && $0.mark == .logged }.count
                    if logged > 0 { Text("\(logged)").monospacedDigit().foregroundStyle(Daybook.muted) }
                }
            }
            ForEach(marks, id: \.self) { mark in
                HStack(spacing: 6) {
                    DoseCapsule(mark: mark, color: Daybook.muted).frame(width: 14, height: 9)
                    Text(mark == .planned ? "Still planned" : mark == .skipped ? "Skipped" : "No record").foregroundStyle(Daybook.muted)
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}

private struct DoseCapsule: View {
    @Environment(\.colorScheme) private var scheme
    var mark: WeekDoseCard.Mark
    var color: Color
    var body: some View {
        GeometryReader { proxy in
            let shape = RoundedRectangle(cornerRadius: min(6, proxy.size.height * 0.36), style: .continuous)
            switch mark {
            case .logged: shape.fill(color)
            case .planned: shape.fill(color.opacity(scheme == .dark ? 0.36 : 0.2))
            case .skipped:
                shape.fill(Daybook.well).overlay { Capsule().fill(Daybook.muted.opacity(0.7)).frame(width: proxy.size.width * 0.34, height: 1.6) }
            case .noRecord: shape.strokeBorder(Daybook.muted.opacity(0.38), lineWidth: 1)
            }
        }
    }
}

// MARK: - Thirty days per peptide

/// How many planned doses have a record, per peptide. A bare count for
/// peptides without a schedule, since there is nothing to compare with.
private struct ConsistencyCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expanded = false
    private static let collapsed = 5

    private struct Row: Identifiable {
        let peptide: TrackedPeptide
        let planned: Int
        let logged: Int
        var id: UUID { peptide.id }
        var figure: String {
            planned > 0 ? "\(logged) of \(planned)" : logged == 1 ? "1 dose" : "\(logged) doses"
        }
        /// Shown in place of the bar while there is no plan to compare with.
        var status: String {
            peptide.isPaused ? "Paused" : peptide.schedule.sortedTimes.isEmpty ? "No schedule" : "First dose still to come"
        }
    }

    private var rows: [Row] {
        let today = store.todayKey
        let start = ProtocolSchedule.key(today, adding: -29) ?? today
        let now = max(store.referenceDate, .now)
        return store.journal.protocolPeptides.compactMap { peptide in
            let logs = store.journal.protocolLogs.filter { $0.peptideID == peptide.id && $0.dayKey >= start && $0.dayKey <= today }
            let result = ProtocolSchedule.adherence(from: start, to: today, peptides: [peptide], logs: logs, now: now)
            let row = result.due > 0
                ? Row(peptide: peptide, planned: result.due, logged: result.taken)
                : Row(peptide: peptide, planned: 0, logged: logs.filter { $0.status == .taken }.count)
            // A paused peptide with nothing recent would only add an empty line.
            return peptide.isPaused && row.logged == 0 ? nil : row
        }
    }

    var body: some View {
        let rows = rows
        // Appears with the first planned or logged dose; before that it could only list zeros.
        if rows.contains(where: { $0.planned > 0 || $0.logged > 0 }) {
            VStack(alignment: .leading, spacing: 6) {
                pair {
                    Text("Last 30 days").font(.headline).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    if rows.contains(where: { $0.planned > 0 }) {
                        Text("Logged of planned").font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(rows.prefix(expanded ? rows.count : Self.collapsed)) { row in
                        NavigationLink { PeptideDetailView(peptideID: row.id) } label: { line(row) }
                            .buttonStyle(SetupPressStyle())
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(row.peptide.name), last 30 days")
                            .accessibilityValue(row.planned > 0 ? "\(row.figure) planned doses logged" : row.logged > 0 ? "\(row.figure) logged" : row.status)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("recap.peptide.\(row.peptide.name)")
                    }
                }
                if rows.count > Self.collapsed {
                    Button(expanded ? "Show fewer" : "Show all \(rows.count)") { withAnimation(DaybookMotion.out(0.25)) { expanded.toggle() } }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 10)
            .daybookCard()
        }
    }

    /// A name with its figure at the far end, or below it once large text needs the whole width.
    private var pair: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }

    private func line(_ row: Row) -> some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                PeptideBadge(name: row.peptide.name, color: row.peptide.displayColor, size: 38, dimmed: row.peptide.isPaused)
            }
            VStack(alignment: .leading, spacing: 7) {
                pair {
                    Text(row.peptide.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    if row.planned > 0 || row.logged > 0 {
                        Text(row.figure).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
                    }
                }
                if row.planned > 0 {
                    MeterBar(fraction: Double(row.logged) / Double(row.planned),
                             color: row.peptide.isPaused ? Daybook.muted : row.peptide.displayColor.color)
                } else {
                    Text(row.status).font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            if !typeSize.isAccessibilitySize {
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - Feelings

/// A week of the one measure the person follows, next to their latest check-in.
private struct FeelingWeekCard: View {
    @Environment(JournalStore.self) private var store
    @State private var draft: FeelingEntry?

    var body: some View {
        let entries = Dictionary((store.journal.feelings ?? []).map { ($0.dayKey, $0) }, uniquingKeysWith: { $1 })
        let days = (-6...0).compactMap { ProtocolSchedule.key(store.todayKey, adding: $0) }
        let measure = shownMeasure(days.compactMap { entries[$0] })
        let latest = store.journal.orderedFeelings.first { $0.dayKey <= store.todayKey }
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { FeelingHistory() } label: {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("How you felt").font(.headline).foregroundStyle(Daybook.ink)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                    }
                    if days.contains(where: { entries[$0]?.ratings[measure.rawValue] != nil }) {
                        HStack(alignment: .bottom, spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(measure.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                                Text("Last 7 days").font(.footnote).foregroundStyle(Daybook.muted)
                            }
                            Spacer(minLength: 0)
                            ForEach(days, id: \.self) { day in
                                VStack(spacing: 5) {
                                    RatingColumn(value: entries[day]?.ratings[measure.rawValue])
                                    Text(DayIdentity.formatted(key: day, rawDate: .now, style: .dateTime.weekday(.narrow)))
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(day == store.todayKey ? Daybook.cobalt : Daybook.muted)
                                }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(measure.rawValue) this week: " + days.compactMap { day in
                            entries[day]?.ratings[measure.rawValue].map { "\(DayIdentity.formatted(key: day, rawDate: .now, style: .dateTime.weekday(.wide))) \(measure.scale[$0 - 1].lowercased())" }
                        }.joined(separator: ", "))
                    }
                    if let latest {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(latest.dayKey == store.todayKey ? "Today" : DayIdentity.short(key: latest.dayKey, style: .dateTime.weekday(.wide).month(.abbreviated).day()))
                                .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted)
                            Text(latest.summary).font(.subheadline).foregroundStyle(Daybook.ink).lineLimit(3)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("recap.feelings")
            if entries[store.todayKey] == nil {
                AppCapsuleButton(title: "Check in today", symbol: "plus", identifier: "recap.check-in") { draft = FeelingEntry(dayKey: store.todayKey) }
                    .padding(.top, 16)
            }
        }
        .padding(18).daybookCard()
        .sheet(item: $draft) { FeelingEditor(entry: $0) }
    }

    /// The preferred measure, unless this week only has ratings for another one.
    private func shownMeasure(_ entries: [FeelingEntry]) -> FeelingEntry.Measure {
        let preferred = FeelingEntry.Measure.preferred(in: store.journal)
        return ([preferred] + FeelingEntry.Measure.allCases).first { measure in entries.contains { $0.ratings[measure.rawValue] != nil } } ?? preferred
    }
}

/// One day's rating as five steps, filled from the bottom. Blank when unrated.
struct RatingColumn: View {
    var value: Int?
    var body: some View {
        VStack(spacing: 2.5) {
            ForEach((1...5).reversed(), id: \.self) { step in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill((value ?? 0) >= step ? Daybook.action : value == nil ? Daybook.well.opacity(0.7) : Daybook.tint)
                    .frame(width: 18, height: 8)
            }
        }
    }
}

// MARK: - Shared figures

/// A large number with a quiet unit beside it.
struct BigFigure: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var value: String
    var unit: String
    @ScaledMetric private var size: CGFloat

    init(value: String, unit: String, size: CGFloat = 44) {
        self.value = value; self.unit = unit
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    /// At the largest text sizes a phrase needs its own line. "kg" still fits beside the number.
    private var stacks: Bool { typeSize.isAccessibilitySize && unit.contains(" ") }

    var body: some View {
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
        layout {
            Text(value).font(.system(size: size, weight: .bold)).tracking(-0.8)
                .foregroundStyle(Daybook.ink).contentTransition(.numericText())
                // A number that wraps reads as several numbers.
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.headline).foregroundStyle(Daybook.muted).lineLimit(stacks ? nil : 1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A share of a whole on a lighter track of the same colour.
struct MeterBar: View {
    var fraction: Double
    var color: Color
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { proxy in
            let share = min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                if share > 0 { Capsule().fill(color).frame(width: max(height, proxy.size.width * share)) }
            }
        }
        .frame(height: height)
        .animation(DaybookMotion.out(0.4), value: fraction)
    }
}

/// A trend without axes. The detail page carries the values.
struct Sparkline: View {
    var points: [(x: Double, y: Double)]
    var body: some View {
        GeometryReader { proxy in
            let placed = place(in: proxy.size)
            ZStack {
                Path { path in
                    path.addLines(placed)
                }
                .stroke(Daybook.action, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                if let last = placed.last {
                    Circle().fill(Daybook.action).frame(width: 9, height: 9)
                        .padding(2).background(Daybook.surface, in: Circle())
                        .position(last)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func place(in size: CGSize) -> [CGPoint] {
        guard let first = points.first, let last = points.last,
              let low = points.map(\.y).min(), let high = points.map(\.y).max() else { return [] }
        let inset: CGFloat = 7
        let width = max(last.x - first.x, 1), height = high - low
        return points.map { point in
            CGPoint(x: inset + (size.width - inset * 2) * (point.x - first.x) / width,
                    y: height < 0.001 ? size.height / 2 : inset + (size.height - inset * 2) * (high - point.y) / height)
        }
    }
}
