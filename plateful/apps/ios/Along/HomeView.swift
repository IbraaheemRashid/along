import StoreKit
import SwiftUI

/// Today answers one question first: what is the next dose? Everything else on
/// the selected day sits underneath it.
struct HomeView: View {
    enum QuickAdd: String, Identifiable { case weight, note; var id: String { rawValue } }

    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(AuthStore.self) private var auth
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedDay: String?
    @State private var feedback = 0
    @State private var sheet: DoseSheet.Mode?
    @State private var addPeptide: PeptideEditor.Mode?
    @State private var quickAdd: QuickAdd?
    @State private var showProfile = false
    @State private var reviewPromptTask: Task<Void, Never>?

    private var today: String { store.todayKey }
    private var day: String { selectedDay ?? today }
    private var slots: [DoseSlot] { store.slots(on: day) }
    private var isToday: Bool { day == today }
    private var isFuture: Bool { day > today }
    private var motion: Animation? { reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.14) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                DayStrip(selected: day, today: today, fraction: fraction(on:), select: pick)
                breaks
                if store.journal.protocolPeptides.isEmpty {
                    EmptyProtocolCard { addPeptide = .add }
                        .tutorialSpot(.entry, chrome: .hero)
                } else {
                    dayContent
                }
                if isToday {
                    CheckInCard()
                    if let medal = store.pinnedMedal { PinnedMedal(medal: medal) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .sheet(item: $sheet) { DoseSheet(mode: $0) }
        .sheet(item: $addPeptide) { PeptideEditor(mode: $0) }
        .sheet(item: $quickAdd) { item in
            switch item {
            case .weight: WeightLogSheet()
            case .note: NoteEditorSheet(mode: .new(peptideID: nil))
            }
        }
        .sheet(isPresented: $showProfile) { SettingsView().alongSheet() }
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: feedback)
        .onChange(of: store.todayKey) { _, _ in selectedDay = nil }
        .onChange(of: store.homeTodayRequest) { _, _ in selectedDay = nil }
        .onChange(of: store.lastTakenLogEvent) { _, _ in scheduleReviewPromptIfEligible() }
        .onDisappear { reviewPromptTask?.cancel() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(isToday ? "Today" : DayIdentity.formatted(key: day, rawDate: store.referenceDate, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .alongTitle().foregroundStyle(Daybook.ink)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("today.title")
                Text(headerDetail).font(.subheadline.weight(.medium)).foregroundStyle(Daybook.muted)
                    .accessibilityIdentifier("today.date")
            }
            Spacer(minLength: 4)
            if !isToday {
                AppCapsuleButton(title: "Today", symbol: "arrow.uturn.backward", expands: false, identifier: "today.back-to-today") { pick(today) }
                    .accessibilityLabel("Back to Today")
            }
            ProfileAvatarButton(name: auth.user?.displayName ?? store.journal.name, email: auth.user?.email) { showProfile = true }
        }
        .padding(.top, 8)
    }

    private var headerDetail: String {
        if isToday { return DayIdentity.formatted(key: today, rawDate: store.referenceDate, style: .dateTime.weekday(.wide).month(.wide).day()) }
        guard let offset = ProtocolSchedule.days(from: today, to: day) else { return "" }
        switch offset {
        case -1: return "Yesterday"
        case 1: return "Tomorrow"
        case ..<0: return "\(-offset) days ago"
        default: return "In \(offset) days"
        }
    }

    @ViewBuilder private var breaks: some View {
        let paused = store.journal.protocolPeptides.filter { $0.plannedBreak(on: day) != nil }
        if !paused.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "pause.circle.fill").foregroundStyle(Daybook.muted)
                Text("Planned break: \(paused.map(\.name).formatted(.list(type: .and)))")
                    .foregroundStyle(Daybook.ink)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Daybook.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Doses

    @ViewBuilder private var dayContent: some View {
        let slots = slots
        let scheduled = slots.filter { !$0.isExtra }
        let focus = focus(in: scheduled)
        let rest = slots.filter { $0.id != focus?.id }
        let history = siteHistory
        VStack(alignment: .leading, spacing: 12) {
            if !slots.isEmpty {
                AppSectionTitle(title: scheduled.isEmpty ? "Extra doses" : dueTitle, trailing: trailingCount(slots: slots, scheduled: scheduled))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today.summary")
            }
            if let focus {
                NextDoseHero(
                    slot: focus,
                    vial: onlyVial(for: focus),
                    fraction: store.journal.pictureVial(for: focus.peptide)?.fillFraction,
                    lastSite: lastSite(before: focus, in: history[focus.peptide.id] ?? []),
                    open: { open(focus) },
                    log: { record(focus, as: .taken) },
                    skip: { record(focus, as: .skipped) }
                )
                .id(focus.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .scale(scale: 0.94).combined(with: .opacity)))
                .tutorialSpot(.entry, chrome: .hero)
            } else if isToday, !scheduled.isEmpty {
                DayCompleteCard(date: lastAnswer(in: scheduled), dayName: headerDetail, next: upcomingDose) { pick($0) }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                    .tutorialSpot(.entry, chrome: .hero)
            } else if scheduled.isEmpty {
                RestDayCard(isToday: isToday, isFuture: isFuture, next: isToday ? upcomingDose : nil) { pick($0) }
                    .tutorialSpot(.entry, chrome: .hero)
            }
            if !rest.isEmpty { doseList(rest, history: history) }
            if isToday && needsSchedule { scheduleLink }
            if !isFuture { quickAddRow }
        }
        .animation(motion, value: slots)
    }

    private func doseList(_ rows: [DoseSlot], history: [UUID: [DoseLog]]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, slot in
                if index > 0 { Divider().overlay(Daybook.edge).padding(.leading, 70).padding(.trailing, 16) }
                DoseRow(
                    slot: slot, isToday: isToday, isFuture: isFuture,
                    lastSite: lastSite(before: slot, in: history[slot.peptide.id] ?? []),
                    open: { open(slot) },
                    log: { record(slot, as: .taken) },
                    skip: { record(slot, as: .skipped) },
                    undo: { undo(slot) }
                )
            }
        }
        .daybookCard()
    }

    /// The unanswered dose closest to now. Others stay one tap away in the list.
    private func focus(in scheduled: [DoseSlot]) -> DoseSlot? {
        guard isToday else { return nil }
        let now = max(store.referenceDate, .now)
        func distance(_ slot: DoseSlot) -> TimeInterval {
            slot.time?.date(on: slot.dayKey).map { abs($0.timeIntervalSince(now)) } ?? .greatestFiniteMagnitude
        }
        return scheduled.filter { $0.log == nil }.min { distance($0) < distance($1) }
    }

    private func onlyVial(for slot: DoseSlot) -> VaultVial? {
        store.journal.obviousVial(for: slot.peptide, on: slot.dayKey)
    }

    private func lastAnswer(in scheduled: [DoseSlot]) -> Date {
        scheduled.compactMap(\.log?.takenAt).max() ?? store.referenceDate
    }

    /// Only offered once today has nothing left to answer.
    private var upcomingDose: (slot: DoseSlot, at: Date)? {
        guard isToday,
              let next = ProtocolSchedule.nextDose(after: max(store.referenceDate, .now), peptides: store.journal.protocolPeptides, logs: store.journal.protocolLogs),
              next.slot.dayKey > today else { return nil }
        return next
    }

    private var needsSchedule: Bool {
        store.journal.protocolPeptides.contains { !$0.isPaused && $0.schedule.kind == .unscheduled }
    }

    private var scheduleLink: some View {
        Button { store.selectedTab = 1 } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.plus").font(.body.weight(.semibold))
                Text("Set a peptide schedule").font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).opacity(0.6)
            }
            .foregroundStyle(Daybook.cobalt)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(Daybook.tint, in: RoundedRectangle(cornerRadius: DaybookChrome.soft, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("today.set-schedule")
    }

    private var quickAddRow: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            QuickAddButton(title: isToday ? "Extra dose" : "Log an extra dose", symbol: "plus", identifier: "today.log-extra") { sheet = .extra(dayKey: day) }
                .accessibilityLabel("Log an extra dose")
            if isToday {
                if store.journal.showWeight {
                    QuickAddButton(title: "Weight", symbol: "scalemass", identifier: "today.add-weight") { quickAdd = .weight }
                        .accessibilityLabel("Log weight")
                }
                QuickAddButton(title: "Note", symbol: "square.and.pencil", identifier: "today.add-note") { quickAdd = .note }
                    .accessibilityLabel("Add a note")
            }
        }
    }

    // MARK: Numbers

    private var dueTitle: String {
        if isToday { return "Due today" }
        if ProtocolSchedule.key(today, adding: -1) == day { return "Yesterday" }
        if ProtocolSchedule.key(today, adding: 1) == day { return "Tomorrow" }
        return "Scheduled"
    }

    private func trailingCount(slots: [DoseSlot], scheduled: [DoseSlot]) -> String {
        if scheduled.isEmpty { return "\(slots.count)" }
        if isFuture { return "\(scheduled.count) planned" }
        let taken = scheduled.filter(\.isTaken).count, skipped = scheduled.filter(\.isSkipped).count
        return skipped == 0 ? "\(taken) of \(scheduled.count)" : "\(taken) taken, \(skipped) skipped"
    }

    private func fraction(on key: String) -> Double? {
        let due = store.slots(on: key).filter { !$0.isExtra }
        guard !due.isEmpty else { return nil }
        // Matches the Progress calendar: a skipped dose is never counted as taken.
        return Double(due.filter(\.isTaken).count) / Double(due.count)
    }

    private var siteHistory: [UUID: [DoseLog]] {
        Dictionary(grouping: store.journal.protocolLogs.filter {
            $0.status == .taken && $0.dayKey <= day && ($0.spot != nil || $0.site != nil)
        }, by: \.peptideID)
    }

    private func lastSite(before slot: DoseSlot, in records: [DoseLog]) -> String? {
        guard slot.log == nil, !isFuture else { return nil }
        let cutoff = isToday ? store.referenceDate : slot.time?.date(on: slot.dayKey)
        let previous = records.lazy.filter { log in
            log.dayKey < slot.dayKey || cutoff.map { log.takenAt <= $0 } == true
        }.max { $0.takenAt < $1.takenAt }
        guard let previous, let site = previous.spot?.shortTitle ?? previous.site?.shortTitle else { return nil }
        let date = DayIdentity.short(key: previous.dayKey, rawDate: previous.takenAt)
        return "Last site: \(site), \(date)"
    }

    // MARK: Actions

    private func pick(_ key: String) {
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.22)) { selectedDay = key == today ? nil : key }
    }

    private func open(_ slot: DoseSlot) {
        guard slot.dayKey <= today, let current = store.slots(on: slot.dayKey).first(where: { $0.id == slot.id }) else { return }
        sheet = .slot(current)
    }

    private func undo(_ slot: DoseSlot) {
        guard let log = slot.log, store.removeDose(log.id) else { return }
        store.showToast("\(slot.peptide.name) record removed") { store.saveDose(log, restoring: true) }
    }

    private func record(_ slot: DoseSlot, as status: DoseLog.Status) {
        guard slot.dayKey <= today, let current = store.slots(on: slot.dayKey).first(where: { $0.id == slot.id }) else { return }
        // A rapid second tap may still carry the unlogged row from the previous render.
        guard current.log == nil else { sheet = .slot(current); return }
        if current.dayKey != today && status == .taken { sheet = .slot(current); return }
        let moment = current.dayKey == today ? .now : current.time?.date(on: current.dayKey) ?? DayIdentity.date(for: current.dayKey) ?? .now
        let firstTakenDose = status == .taken && !store.journal.protocolLogs.contains { $0.status == .taken }
        // With two vials open, only the person knows which one it came from.
        if status == .taken, store.journal.linkableVials(for: current.peptide, on: current.dayKey).filter({ $0.state == .mixed }).count > 1 {
            sheet = .slot(current); return
        }
        let (log, vial) = store.quickEntry(for: current, status: status, at: moment)
        let message = vial.map { "\(current.peptide.name) · \($0.chipTitle)" }
            ?? "\(current.peptide.name) \(status == .taken ? "logged" : "skipped")"
        guard store.saveDose(log) else { return }
        if firstTakenDose { analytics.track(.firstLog) }
        feedback += 1
        store.showToast(message) { store.removeDose(log.id) }
        if status == .taken { scheduleReviewPromptIfEligible() }
    }

    private var adherence: ProtocolAdherence {
        ProtocolAdherence(peptides: store.journal.protocolPeptides, logs: store.journal.protocolLogs, todayKey: today)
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
            guard !Task.isCancelled, store.newMedals.isEmpty else { return }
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

/// A small, equal-weight shortcut under the day's doses.
private struct QuickAddButton: View {
    var title: String
    var symbol: String
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(Daybook.cobalt)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .daybookCard(raised: false, radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}
