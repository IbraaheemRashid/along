import StoreKit
import SwiftUI

/// Home shows the selected day's dose records and scheduled actions.
struct HomeView: View {
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(AuthStore.self) private var auth
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @State private var selectedDay: String?
    @State private var feedback = 0
    @State private var sheet: DoseSheet.Mode?
    @State private var addPeptide: PeptideEditor.Mode?
    @State private var showProfile = false
    @State private var showPlus = false
    @State private var reviewPromptTask: Task<Void, Never>?

    private var today: String { store.todayKey }
    private var day: String { selectedDay ?? today }
    private var slots: [DoseSlot] { store.slots(on: day) }
    private var scheduled: [DoseSlot] { slots.filter { !$0.isExtra } }
    private var isToday: Bool { day == today }
    private var isFuture: Bool { day > today }
    private var adherence: ProtocolAdherence {
        ProtocolAdherence(
            peptides: store.scheduledPeptides,
            logs: store.journal.protocolLogs,
            todayKey: today
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                dayStripSection
                ForEach(store.journal.protocolPeptides.filter { $0.plannedBreak(on: day) != nil }) { peptide in
                    Label("\(peptide.name) · Planned break", systemImage: "pause.circle")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
                dosesSection
                if isToday && !store.planPausedIDs.isEmpty { planPausedRow }
                if let next = upcomingDose {
                    nextDose(next.slot, at: next.at)
                }
                if isToday {
                    WeeklyCheckInCard()
                    if case .ready(let summary) = store.fourWeekStatus {
                        FourWeekCard(summary: summary, isExample: store.journal.hasSampleData, locked: !store.showsPlusFeatures)
                    }
                    FeelingShortcut()
                }
                if isToday, let medal = store.pinnedMedal { PinnedMedal(medal: medal) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .sheet(item: $sheet) { DoseSheet(mode: $0) }
        .sheet(item: $addPeptide) { PeptideEditor(mode: $0) }
        .sheet(isPresented: $showProfile) { SettingsView().alongSheet() }
        .sheet(isPresented: $showPlus) { MembershipView(canClose: true) }
        .sensoryFeedback(.success, trigger: feedback)
        .onChange(of: store.todayKey) { _, _ in selectedDay = nil }
        .onChange(of: store.homeTodayRequest) { _, _ in selectedDay = nil }
        .onChange(of: store.lastTakenLogEvent) { _, _ in scheduleReviewPromptIfEligible() }
        .onDisappear { reviewPromptTask?.cancel() }
    }

    /// Extras the free plan pauses. They're kept; Plus resumes them.
    private var planPausedRow: some View {
        let names = store.journal.protocolPeptides.filter { store.planPausedIDs.contains($0.id) }.map(\.name)
        return Button { showPlus = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "pause.circle").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                Text("\(FourWeekSummary.list(names)) · \(AlongPlus.pausedLabel)")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Daybook.cobalt)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .daybookCard(fill: Daybook.surface, raised: false, radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("today.plus-paused")
    }

    /// The next dose is only shown once today has nothing left to answer.
    private var upcomingDose: (slot: DoseSlot, at: Date)? {
        guard isToday, scheduled.allSatisfy({ $0.log != nil }),
              let next = ProtocolSchedule.nextDose(after: max(store.referenceDate, .now), peptides: store.scheduledPeptides, logs: store.journal.protocolLogs),
              next.slot.dayKey > today else { return nil }
        return next
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            DaybookTitle(
                title: isToday ? "Today" : DayIdentity.formatted(key: day, rawDate: store.referenceDate, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                motif: .book,
                subtitle: isToday ? DayIdentity.formatted(key: today, rawDate: store.referenceDate, style: .dateTime.weekday(.wide).month(.wide).day()) : nil,
                titleID: "today.title",
                showMotif: false
            )
            ProfileAvatarButton(
                name: auth.user?.displayName ?? store.journal.name,
                email: auth.user?.email
            ) {
                showProfile = true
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
                    Spacer(minLength: 0)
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
        // Matches the Progress calendar: a skipped dose is never counted as taken.
        return Double(due.filter(\.isTaken).count) / Double(due.count)
    }

    private var dueTitle: String {
        if isToday { return "Due today" }
        if ProtocolSchedule.key(today, adding: -1) == day { return "Yesterday" }
        if ProtocolSchedule.key(today, adding: 1) == day { return "Tomorrow" }
        return "Scheduled"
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
                    let takenCount = scheduled.filter(\.isTaken).count
                    let trailingText: String = {
                        if scheduled.isEmpty { return "\(slots.count)" }
                        if isFuture { return "\(scheduled.count) planned" }
                        return "\(takenCount) of \(scheduled.count)"
                    }()
                    AppSectionTitle(
                        title: scheduled.isEmpty ? "Extra doses" : dueTitle,
                        trailing: trailingText
                    )
                    .padding(.bottom, 2)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today.summary")

                    ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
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
                        .tutorialSpot(.entry, chrome: .doseRow, active: index == 0)
                    }
                }

                if scheduled.isEmpty {
                    dayOffCard
                }

                if isToday && store.scheduledPeptides.contains(where: { !$0.isPaused && $0.schedule.kind == .unscheduled }) {
                    Button { store.selectedTab = 1 } label: {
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

                if !isFuture {
                    extraDoseButton
                }
            }
        }
    }

    private var extraDoseButton: some View {
        Button { sheet = .extra(dayKey: day) } label: {
            Label("Log an extra dose", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.cobalt)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Daybook.cobalt.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("today.log-extra")
    }

    private var dayOffDetail: String {
        if isFuture { return "Your protocol has this day open." }
        if store.journal.setupProfile?.obstacles.contains(.tracking) == true {
            return "Rest day on your protocol. Log an extra dose below if you took something anyway."
        }
        return "Rest day on your protocol. You can still log an extra dose below."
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
                Text(dayOffDetail)
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: DaybookChrome.doseRow)
    }

    private func nextDose(_ slot: DoseSlot, at moment: Date) -> some View {
        let date = DayIdentity.formatted(key: slot.dayKey, rawDate: moment, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let time = moment.formatted(date: .omitted, time: .shortened)
        return Button { selectedDay = slot.dayKey } label: {
            HStack(spacing: 10) {
                Image(systemName: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
                Text("Next dose · \(date) · \(time) · \(slot.peptide.name)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Daybook.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .daybookCard(fill: Daybook.surface, raised: false, radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.next")
    }

    private var emptyProtocol: some View {
        let trackingHelp = store.journal.setupProfile?.obstacles.contains(.tracking) == true
        return AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your protocol is empty")
                    .font(.headline)
                    .foregroundStyle(Daybook.ink)
                Text(trackingHelp
                     ? "You said it’s easy to lose track of what you took. Add each peptide once, then log doses from Today."
                     : "Add each peptide with the schedule you’ve chosen. Along keeps track of every dose from there.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Add your first peptide", symbol: "plus", identifier: "today.add-peptide") { addPeptide = .add }
            }
        }
        .tutorialSpot(.entry, chrome: .card)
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
        if status == .taken {
            let lots = store.journal.linkableVials(for: current.peptide, on: current.dayKey)
            if lots.count > 1 {
                // Ask which lot before saving.
                sheet = .slot(current)
                return
            }
            if lots.count == 1, let only = lots.first {
                let log = DoseLog(peptideID: current.peptide.id, dayKey: current.dayKey, scheduledTime: current.time,
                                  takenAt: moment, amount: current.peptide.amount, unit: current.peptide.unit, vialID: only.id)
                if store.saveDose(log) {
                    if firstTakenDose { analytics.track(.firstLog) }
                    feedback += 1
                    store.showToast("\(current.peptide.name) · \(only.chipTitle)")
                    scheduleReviewPromptIfEligible()
                }
                return
            }
        }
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
        let amount = slot.log == nil && (isToday || isFuture) ? slot.peptide.amountText : slot.log?.amountText
        if !slot.isSkipped, let amount { parts.append(amount) }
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
        .daybookCard(fill: cardFill, raised: slot.log == nil && !isFuture, radius: DaybookChrome.doseRow)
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
                        .font(.system(.body, weight: .bold))
                        .tracking(-0.2)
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
            Text("SKIPPED")
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(Daybook.muted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Daybook.edge, in: Capsule())
                .accessibilityHidden(true)
        } else if isFuture {
            Text("PLANNED")
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(Daybook.muted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Daybook.sage, in: Capsule())
                .accessibilityHidden(true)
        }
    }
}

/// Horizontal 7-day strip with DoseRings showing each day's taken doses at a glance.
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
                Text(weekday.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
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
        .accessibilityValue(completion.map { "\(Int(($0 * 100).rounded())) percent taken" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("today.day.\(key)")
    }
}

