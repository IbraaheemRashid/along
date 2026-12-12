import StoreKit
import SwiftUI

/// Home shows the selected day's dose records and scheduled actions.
struct HomeView: View {
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @State private var selectedDay: String?
    @State private var feedback = 0
    @State private var sheet: DoseSheet.Mode?
    @State private var showAskAlong = false
    @State private var showPeptides = false
    @State private var addPeptide: PeptideEditor.Mode?
    @State private var reviewPromptTask: Task<Void, Never>?
    @ScaledMetric(relativeTo: .largeTitle) private var summaryFigure: CGFloat = 40
    @ScaledMetric(relativeTo: .title2) private var summaryRest: CGFloat = 20

    private var today: String { store.todayKey }
    private var day: String { selectedDay ?? today }
    private var slots: [DoseSlot] { store.slots(on: day) }
    private var scheduled: [DoseSlot] { slots.filter { !$0.isExtra } }
    private var isToday: Bool { day == today }
    private var isFuture: Bool { day > today }
    private var adherence: ProtocolAdherence {
        ProtocolAdherence(
            peptides: store.journal.protocolPeptides,
            logs: store.journal.protocolLogs,
            todayKey: today
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                dayStripSection
                    .tutorialTarget(.today)
                dosesSection
                    .background {
                        if store.journal.protocolPeptides.isEmpty {
                            Color.clear.tutorialTarget(.logDose)
                        }
                    }
                if !scheduled.isEmpty { summary }
                if isToday,
                   let next = ProtocolSchedule.nextDose(after: max(store.referenceDate, .now), peptides: store.journal.protocolPeptides, logs: store.journal.protocolLogs),
                   next.slot.dayKey > today || scheduled.allSatisfy({ $0.log != nil }) {
                    nextDose(next.slot, at: next.at)
                }
                journalBridges
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.journal.protocolPeptides.isEmpty && !isFuture {
                HStack {
                    Spacer(minLength: 0)
                    Button { sheet = .extra(dayKey: day) } label: {
                        Label("Extra dose", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.onCobalt)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 48)
                            .background(Daybook.cobalt, in: Capsule())
                            .daybookLift()
                    }
                    .buttonStyle(SetupPressStyle())
                    .tutorialTarget(.logDose)
                    .accessibilityLabel("Log an extra dose")
                    .accessibilityIdentifier("today.log-extra")
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .sheet(isPresented: $showAskAlong) { AskAlongView() }
        .sheet(item: $sheet) { DoseSheet(mode: $0) }
        .sheet(isPresented: $showPeptides) { ProtocolPeptidesView() }
        .sheet(item: $addPeptide) { PeptideEditor(mode: $0) }
        .sensoryFeedback(.success, trigger: feedback)
        .onChange(of: store.todayKey) { _, _ in selectedDay = nil }
        .onChange(of: store.homeTodayRequest) { _, _ in selectedDay = nil }
        .onChange(of: store.lastTakenLogEvent) { _, _ in scheduleReviewPromptIfEligible() }
        .onDisappear { reviewPromptTask?.cancel() }
    }

    private var showsAddPeptideButton: Bool {
        !store.journal.protocolPeptides.isEmpty && store.journal.protocolPeptides.count < TrackedPeptide.limit
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            DaybookTitle(
                title: isToday ? "Today" : "Schedule",
                motif: .book,
                subtitle: DayIdentity.formatted(key: day, rawDate: store.referenceDate, style: .dateTime.weekday(.wide).day().month(.wide)),
                titleID: "today.title",
                showMotif: !showsAddPeptideButton
            )
            if showsAddPeptideButton {
                Button { addPeptide = .add } label: {
                    Label("Add a peptide", systemImage: "plus")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                        .daybookCard(radius: 22)
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("today.add-another-peptide")
                .padding(.bottom, 2)
            }
        }
        .padding(.top, 8)
    }

    private var dayStripSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DayStrip(selected: day, today: today, fraction: fraction(on:)) { picked in
                if reduceMotion {
                    selectedDay = picked == today ? nil : picked
                } else {
                    withAnimation(DaybookMotion.out(0.18)) {
                        selectedDay = picked == today ? nil : picked
                    }
                }
            }
            if !isToday {
                HStack {
                    Text(dayTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Daybook.muted)
                    Spacer(minLength: 8)
                    Button {
                        if reduceMotion {
                            selectedDay = nil
                        } else {
                            withAnimation(DaybookMotion.out(0.18)) { selectedDay = nil }
                        }
                    } label: {
                        Label("Back to Today", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(Daybook.cobalt.opacity(0.1), in: Capsule())
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("today.back-to-today")
                }
                .padding(.horizontal, 2)
            }
        }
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

    @ViewBuilder private var dosesSection: some View {
        let history = Dictionary(grouping: store.journal.protocolLogs.filter {
            $0.status == .taken && $0.dayKey <= day && ($0.spot != nil || $0.site != nil)
        }, by: \.peptideID)
        VStack(alignment: .leading, spacing: 10) {
            if store.journal.protocolPeptides.isEmpty {
                emptyProtocol
            } else {
                if !slots.isEmpty {
                    let title = isToday ? "Today’s doses" : "Doses"
                    let recordedCount = scheduled.filter { $0.log != nil }.count
                    let trailingText: String = {
                        if scheduled.isEmpty { return "\(slots.count)" }
                        if isFuture { return "\(scheduled.count) planned" }
                        return "\(recordedCount)/\(scheduled.count)"
                    }()
                    AppSectionTitle(
                        title: scheduled.isEmpty ? "Extra doses" : title,
                        trailing: trailingText
                    )
                    .monospacedDigit()
                    .padding(.bottom, 2)

                    ForEach(slots) { slot in
                        DoseRow(
                            slot: slot,
                            isToday: isToday,
                            isFuture: isFuture,
                            lastSite: lastSite(before: slot, in: history[slot.peptide.id] ?? []),
                            open: { open(slot) },
                            log: { record(slot, as: .taken) },
                            skip: { record(slot, as: .skipped) },
                            undo: { if let log = slot.log { store.removeDose(log.id) } }
                        )
                    }
                }

                if scheduled.isEmpty {
                    dayOffCard
                }

                if isToday && store.journal.protocolPeptides.contains(where: { !$0.isPaused && $0.schedule.kind == .unscheduled }) {
                    Button { showPeptides = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "calendar.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.cobalt)
                            Text("Set a peptide schedule")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.cobalt)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Daybook.cobalt.opacity(0.7))
                        }
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .daybookCard(fill: Daybook.surface, raised: false, radius: 16)
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("today.set-schedule")
                }
            }
        }
    }

    private var dayOffCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "leaf")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Daybook.ink)
                .frame(width: 40, height: 40)
                .background(Daybook.sage, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(isToday ? "No doses scheduled today." : "No doses scheduled for this day.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                    .accessibilityIdentifier("today.day-off")
                Text(isFuture ? "Your protocol has this day open." : "Rest day on your protocol. Use Extra dose if you log one.")
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }

    private var summary: some View {
        let taken = scheduled.filter(\.isTaken).count
        let skipped = scheduled.filter(\.isSkipped).count
        let recorded = taken + skipped
        let complete = !isFuture && recorded == scheduled.count
        let progressFraction = Double(recorded) / Double(scheduled.count)

        let statusCaption: String = {
            if isFuture { return "planned" }
            if complete {
                if skipped == 0 {
                    return isToday ? "All scheduled doses logged for today" : "All scheduled doses logged"
                }
                return "\(taken) taken · \(skipped) skipped"
            }
            if skipped > 0 {
                return "\(taken) taken · \(skipped) skipped"
            }
            if taken == 0 {
                return isToday ? "Ready when you are" : "\(scheduled.count) without a record"
            }
            let remaining = scheduled.count - recorded
            return "\(taken) taken · \(remaining) left"
        }()

        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(dayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(complete ? Daybook.cobalt : Daybook.muted)
                    if complete {
                        Text("Done")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Daybook.onCobalt)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Daybook.cobalt, in: Capsule())
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(isFuture ? scheduled.count : recorded)")
                        .font(.system(size: summaryFigure, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if !isFuture {
                        Text("/ \(scheduled.count)")
                            .font(.system(size: summaryRest, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Daybook.muted)
                    }
                }
                .tracking(-0.8)
                .foregroundStyle(Daybook.ink)
                Text(statusCaption)
                    .font(.subheadline)
                    .foregroundStyle(complete ? Daybook.ink.opacity(0.82) : Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if isToday && complete && progressFraction == 1.0 && adherence.isOnPlanThisWeek {
                    Label("On plan this week", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Daybook.surface.opacity(0.85), in: Capsule())
                        .overlay(Capsule().strokeBorder(Daybook.cobalt.opacity(0.22), lineWidth: 0.8))
                        .padding(.top, 4)
                        .accessibilityIdentifier("today.summary.on-plan")
                }
            }
            Spacer(minLength: 8)
            DoseRing(
                fraction: isFuture ? 0 : progressFraction,
                lineWidth: 6,
                tint: Daybook.cobalt
            ) {
                Image(systemName: complete ? "checkmark" : (isFuture ? "calendar" : "circle.dotted"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 68, height: 68)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: complete ? Daybook.sage : Daybook.surface, raised: !complete && !isFuture, radius: 22)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: complete)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.summary")
    }

    private func nextDose(_ slot: DoseSlot, at moment: Date) -> some View {
        let date = DayIdentity.formatted(key: slot.dayKey, rawDate: moment, style: .dateTime.weekday(.wide).month(.abbreviated).day())
        let time = moment.formatted(date: .omitted, time: .shortened)
        return Button {
            if slot.dayKey == today { sheet = .slot(slot) }
            else { selectedDay = slot.dayKey }
        } label: {
            NextDoseLabel(
                date: date,
                time: time,
                medicine: slot.peptide.name,
                color: slot.peptide.displayColor,
                amount: slot.peptide.amountText
            )
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.next")
    }

    private var emptyProtocol: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your protocol is empty")
                    .font(.headline)
                    .foregroundStyle(Daybook.ink)
                Text("Add each peptide with the schedule you’ve chosen. Along keeps track of every dose from there.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Add a peptide", symbol: "plus", identifier: "today.add-peptide") { addPeptide = .add }
            }
        }
    }

    /// Secondary discovery and utility bridges sit below the core daily loop so
    /// today's scheduled doses always remain above the fold.
    private var journalBridges: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Your journal")
                .padding(.top, 4)

            Button { showAskAlong = true } label: {
                HomeBridgeRow(
                    symbol: "text.bubble",
                    title: "Ask Along",
                    detail: "Questions about your records",
                    serifTitle: true
                )
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Ask Along")
            .accessibilityIdentifier("today.ask-along")

            protocolBridge

            vaultBridge

            if isToday {
                progressBridge
            }
        }
    }

    /// Direct bridge to edit peptides, days, times, and reminders without hunting in Settings.
    private var protocolBridge: some View {
        let count = store.journal.protocolPeptides.count
        let detail = count == 0
            ? "Add peptides and set your schedule."
            : "\(count) \(count == 1 ? "peptide" : "peptides") · edit schedules & reminders"
        return Button { showPeptides = true } label: {
            HomeBridgeRow(
                symbol: "list.bullet.rectangle.portrait",
                title: "Protocol",
                detail: detail
            )
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("today.protocol")
    }

    /// Vault sits on Home so the inventory tab is part of the same day, not a separate place.
    private var vaultBridge: some View {
        let vials = store.journal.vault.filter { $0.state != .finished }.count
        let bottles = store.journal.bottles.filter { $0.state != .finished }.count
        let detail: String
        if vials == 0 && bottles == 0 {
            detail = "Keep vials and BAC water with today’s doses."
        } else {
            let vialText = vials == 1 ? "1 vial" : "\(vials) vials"
            let bottleText = bottles == 1 ? "1 BAC water bottle" : "\(bottles) BAC water bottles"
            detail = "\(vialText) · \(bottleText)"
        }
        return Button { store.selectedTab = 2 } label: {
            HomeBridgeRow(
                symbol: "archivebox",
                title: "Vault",
                detail: detail
            )
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("today.vault")
    }

    /// Light bridge into Progress so Today isn’t a dead-end tracker.
    @ViewBuilder private var progressBridge: some View {
        let insight = SiteRotationInsight.build(logs: store.journal.protocolLogs)
        let weekDetail: String = {
            guard adherence.scheduledThisWeek > 0 else {
                return "Adherence and pin sites build as you log."
            }
            let pct = Int(((Double(adherence.recordedThisWeek) / Double(adherence.scheduledThisWeek)) * 100).rounded())
            return "\(adherence.recordedThisWeek)/\(adherence.scheduledThisWeek) logged this week (\(pct)%) · open Progress"
        }()
        if store.journal.protocolPeptides.isEmpty { EmptyView() }
        else {
            Button { store.selectedTab = 1 } label: {
                HomeBridgeRow(
                    symbol: insight.hasEnoughData ? "mappin.and.ellipse" : "chart.bar.xaxis",
                    title: insight.hasEnoughData ? insight.headline : "Your Progress",
                    detail: insight.hasEnoughData
                        ? "Open Progress for pin sites and the full week."
                        : weekDetail
                )
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("today.progress-bridge")
        }
    }

    private func lastSite(before slot: DoseSlot, in records: [DoseLog]) -> String? {
        guard slot.log == nil, !isFuture else { return nil }
        let cutoff = isToday ? store.referenceDate : slot.time?.date(on: slot.dayKey)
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
        let firstTakenDose = status == .taken && !store.journal.protocolLogs.contains { $0.status == .taken }
        if store.logDose(current, status: status, at: moment) {
            if firstTakenDose { analytics.track(.firstLog) }
            feedback += 1
            if status == .taken {
                store.showToast("\(current.peptide.name) logged")
                scheduleReviewPromptIfEligible()
            }
        }
    }

    private func scheduleReviewPromptIfEligible() {
        let stats = adherence
        let isSampleOrPreview = store.journal.isDesignPreview == true || store.journal.hasSampleData
        guard ReviewPromptPolicy.shouldRequestReview(
            context: .init(
                isEntitled: billing.isEntitled,
                isSampleOrPreview: isSampleOrPreview,
                takenDoses: stats.totalTakenDoses,
                distinctDays: stats.distinctLoggedDays,
                hasError: store.error != nil,
                lastPromptDate: ReviewPromptPolicy.lastPromptDate(),
                now: .now
            )
        ) else { return }

        reviewPromptTask?.cancel()
        reviewPromptTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            let latestStats = adherence
            let latestPreview = store.journal.isDesignPreview == true || store.journal.hasSampleData
            let approved = ReviewPromptPolicy.consumeIfEligible(
                isEntitled: billing.isEntitled,
                isSampleOrPreview: latestPreview,
                takenDoses: latestStats.totalTakenDoses,
                distinctDays: latestStats.distinctLoggedDays,
                hasError: store.error != nil
            )
            if approved {
                requestReview()
            }
        }
    }
}

private struct HomeBridgeRow: View {
    let symbol: String
    let title: String
    let detail: String
    var serifTitle = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Daybook.ink)
                .frame(width: 38, height: 38)
                .background(Daybook.sage, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(serifTitle ? .system(.headline, design: .serif) : .subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 18)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct NextDoseLabel: View {
    let date: String
    let time: String
    let medicine: String
    let color: PeptideColor
    let amount: String?

    var body: some View {
        HStack(spacing: 12) {
            PeptideBadge(name: medicine, color: color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Label("Next dose", systemImage: "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                Text(date)
                    .font(.headline)
                    .foregroundStyle(Daybook.ink)
                Text([time, medicine, amount].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }
}

private struct DoseRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    let slot: DoseSlot
    let isToday: Bool
    let isFuture: Bool
    let lastSite: String?
    let open: () -> Void
    let log: () -> Void
    let skip: () -> Void
    let undo: () -> Void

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
        return isFuture ? "Planned" : "Not logged"
    }

    private var rowID: String { "today.dose.\(slot.peptide.name)" }

    private var cardFill: Color {
        if slot.isTaken { return Daybook.sage }
        if slot.isSkipped { return Daybook.sage.opacity(0.72) }
        return Daybook.surface
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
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
                            Text("Edit")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.muted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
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
                        .padding(.horizontal, 15)
                        .frame(minHeight: 44)
                        .background(Daybook.cobalt, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("\(isToday ? "Log as taken" : "Add record"), \(slot.peptide.name), \(slot.time?.text ?? "")")
                .accessibilityIdentifier("\(rowID).toggle")
            } else if !isFuture, slot.isTaken {
                Button("Undo", action: undo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("Undo \(slot.peptide.name)")
                    .accessibilityIdentifier("\(rowID).toggle")
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .daybookCard(fill: cardFill, raised: slot.log == nil && !isFuture, radius: 20)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.18), value: slot.log?.status)
        .contextMenu {
            if !isFuture, slot.log == nil, !slot.isExtra {
                Button(action: skip) { Label("Skip this dose", systemImage: "forward") }
            }
        }
    }

    private var information: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                PeptideBadge(
                    name: slot.peptide.name,
                    color: slot.peptide.displayColor,
                    size: 42,
                    dimmed: slot.isSkipped
                )
                if slot.isTaken {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Daybook.cobalt)
                        .background(Circle().fill(Daybook.sage).padding(-1))
                        .offset(x: 2, y: 2)
                        .accessibilityHidden(true)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(slot.peptide.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(slot.isSkipped ? Daybook.muted : Daybook.ink)
                    statusBadge
                }
                Text(detail)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Daybook.muted)
                if let lastSite {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text(lastSite)
                            .font(.caption)
                    }
                    .foregroundStyle(Daybook.muted)
                    .padding(.top, 1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Daybook.ink)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    @ViewBuilder private var statusBadge: some View {
        if slot.isSkipped {
            Text("Skipped")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Daybook.edge, in: Capsule())
                .accessibilityHidden(true)
        } else if isFuture {
            Text("Planned")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Daybook.sage, in: Capsule())
                .accessibilityHidden(true)
        }
    }
}

/// Horizontal 7-day strip with DoseRings showing each day's recorded status at a glance.
struct DayStrip: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var minimumCellWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 38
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
            ScrollView(.horizontal) {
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
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.trailing)
            .onChange(of: selected, initial: true) { _, day in
                if reduceMotion {
                    proxy.scrollTo(day, anchor: .center)
                } else {
                    withAnimation(DaybookMotion.out(0.2)) {
                        proxy.scrollTo(day, anchor: .center)
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func cell(_ key: String) -> some View {
        let isSelected = key == selected
        let isTodayCell = key == today
        let isFuture = key > today
        let completion = fraction(key)
        let weekday = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.abbreviated))
        let number = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day())

        return Button { select(key) } label: {
            VStack(spacing: 5) {
                Text(weekday)
                    .font(.caption.weight(isSelected || isTodayCell ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Daybook.cobalt : (isTodayCell ? Daybook.ink : Daybook.muted))
                    .fixedSize()

                DoseRing(
                    fraction: completion,
                    lineWidth: isSelected ? 2.5 : 2.2,
                    tint: isFuture ? Daybook.muted.opacity(0.45) : Daybook.cobalt
                ) {
                    Text(number)
                        .font(.subheadline.weight(isTodayCell || isSelected ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Daybook.onCobalt : (isFuture ? Daybook.muted : Daybook.ink))
                        .fixedSize()
                        .frame(width: max(28, ringSize - 8), height: max(28, ringSize - 8))
                        .background(
                            isSelected ? Daybook.cobalt : (isTodayCell ? Daybook.sage : Color.clear),
                            in: Circle()
                        )
                }
                .frame(width: ringSize, height: ringSize)

                Circle()
                    .fill(Daybook.cobalt)
                    .frame(width: 4, height: 4)
                    .opacity(isTodayCell ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .animation(reduceMotion ? nil : DaybookMotion.out(0.14), value: isSelected)
        .accessibilityLabel(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(completion.map { "\(Int(($0 * 100).rounded())) percent recorded" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("today.day.\(key)")
    }
}
