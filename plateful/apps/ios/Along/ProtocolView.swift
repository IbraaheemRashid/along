import SwiftUI

/// The person's protocol. It is the Protocol tab, and can also be opened as a sheet.
struct ProtocolPeptidesView: View {
    var isTab = false
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @State private var editor: PeptideEditor.Mode?
    @State private var showPlus = false

    private var active: [TrackedPeptide] { store.journal.activePeptides.filter { !store.planPausedIDs.contains($0.id) } }
    /// Extras the free plan pauses. Worked out when read; nothing is changed or deleted.
    private var planPaused: [TrackedPeptide] { store.journal.activePeptides.filter { store.planPausedIDs.contains($0.id) } }
    private var paused: [TrackedPeptide] { store.journal.protocolPeptides.filter(\.isPaused) }
    private var isEmpty: Bool { store.journal.protocolPeptides.isEmpty }
    /// The empty card carries its own Add button, so the header never doubles it.
    private var canAdd: Bool { !isEmpty && store.journal.protocolPeptides.count < TrackedPeptide.limit }

    private var reminderPrompt: String? {
        guard !isEmpty, !reminders.isScheduled else { return nil }
        let forgotDoses = store.journal.setupProfile?.obstacles.contains(.forgetting) == true
            || store.journal.setupProfile?.remindersRequested == true
        if !reminders.preferences.isEnabled {
            return forgotDoses ? "You wanted help remembering doses · Turn on" : "Reminders are off · Turn on"
        }
        // Reminders that are on but have nothing to schedule don't need attention.
        if store.reminderSources.isEmpty && store.journal.batchExpiryReminderSources.isEmpty { return nil }
        return "Reminders aren’t scheduled · Review"
    }

    private var scheduleHint: String? {
        guard store.journal.setupProfile?.obstacles.contains(.schedules) == true else { return nil }
        let unscheduled = store.journal.protocolPeptides.filter { !$0.isPaused && $0.schedule.kind == .unscheduled }
        guard !unscheduled.isEmpty else { return nil }
        return unscheduled.count == 1
            ? "\(unscheduled[0].name) still needs days and times"
            : "\(unscheduled.count) peptides still need days and times"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isTab || !isEmpty { header }
                    if let reminderPrompt { reminderBanner(reminderPrompt) }
                    if let scheduleHint { scheduleBanner(scheduleHint) }
                    if isEmpty {
                        empty
                    } else {
                        section("Active", peptides: active)
                        planPausedSection
                        section("Paused", peptides: paused)
                    }
                    vialsLink
                }
                .padding(.horizontal, 20).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Protocol")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isTab ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                if !isTab {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .sheet(item: $editor) { PeptideEditor(mode: $0) }
            .sheet(isPresented: $showPlus) { MembershipView(canClose: true) }
        }
    }

    /// Vials and BAC water, with amounts the person enters. Along Plus.
    private var vialsLink: some View {
        let vials = store.journal.vault.filter { $0.state != .finished }.count
        let bottles = store.journal.bottles.filter { $0.state != .finished }.count
        let detail = !store.showsPlusFeatures ? "Along Plus"
            : vials + bottles == 0 ? "Vials and BAC water you have on hand"
            : [vials > 0 ? "\(vials) \(vials == 1 ? "vial" : "vials")" : nil,
               bottles > 0 ? "\(bottles) \(bottles == 1 ? "bottle" : "bottles")" : nil].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Vials")
            NavigationLink { VaultView() } label: {
                HStack(spacing: 12) {
                    SetupIconTile(icon: .symbol("testtube.2"), size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Vials").font(.headline).foregroundStyle(Daybook.ink)
                        Text(detail).font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        .foregroundStyle(Daybook.muted).accessibilityHidden(true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .daybookCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("protocol.vials")
        }
    }

    @ViewBuilder private var planPausedSection: some View {
        if !planPaused.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: AlongPlus.pausedLabel, trailing: "\(planPaused.count)")
                Button { showPlus = true } label: {
                    Text("The free plan schedules one peptide. These are kept with all their history. Along Plus resumes them.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                ForEach(planPaused) { peptide in
                    PeptideCard(peptide: peptide, planPaused: true) { showPlus = true }
                        .contextMenu {
                            Button { editor = .edit(peptide) } label: { Label("Edit", systemImage: "pencil") }
                            Button { showPlus = true } label: { Label("See Along Plus", systemImage: "sparkles") }
                        }
                }
            }
        }
    }

    /// On the free plan a second active peptide needs Plus; the paywall opens instead.
    private func addPeptide() {
        if store.canAddActivePeptide { editor = .add } else { showPlus = true }
    }

    private var header: some View {
        HStack(alignment: .center) {
            if isTab {
                DaybookTitle(title: "Protocol", motif: .book, titleID: "protocol.title", showMotif: false)
            } else {
                Spacer(minLength: 0)
            }
            if !isEmpty {
                NavigationLink { ProtocolCalendar() } label: {
                    Image(systemName: "calendar")
                        .foregroundStyle(Daybook.cobalt)
                        .frame(width: 44, height: 44)
                        .background(Daybook.surface, in: Circle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Protocol calendar and planned breaks")
                .accessibilityIdentifier("protocol.calendar")
            }
            if canAdd {
                Button { addPeptide() } label: {
                    Label("Add", systemImage: "plus").font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(Daybook.onCobalt)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Daybook.cobalt, in: Capsule())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Add a peptide")
                .accessibilityIdentifier("protocol.add")
            }
        }
        .padding(.top, 8)
    }

    private func reminderBanner(_ title: String) -> some View {
        NavigationLink {
            ReminderSettingsView(isPage: true)
        } label: {
            promptRow(title, symbol: "bell.slash")
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("protocol.reminders")
    }

    private func scheduleBanner(_ title: String) -> some View {
        Button {
            if let peptide = store.journal.protocolPeptides.first(where: { !$0.isPaused && $0.schedule.kind == .unscheduled }) {
                editor = .edit(peptide)
            }
        } label: {
            promptRow(title, symbol: "calendar")
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("protocol.schedule-hint")
    }

    private func promptRow(_ title: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(Daybook.cobalt)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 16)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func section(_ title: String, peptides: [TrackedPeptide]) -> some View {
        if !peptides.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: title, trailing: "\(peptides.count)")
                ForEach(peptides) { peptide in
                    PeptideCard(peptide: peptide, nextDue: nextDue(for: peptide)) { editor = .edit(peptide) }
                        .contextMenu {
                            Button { editor = .edit(peptide) } label: { Label("Edit", systemImage: "pencil") }
                            Button { togglePause(peptide) } label: {
                                Label(peptide.isPaused ? "Resume" : "Pause", systemImage: peptide.isPaused ? "play" : "pause")
                            }
                        }
                }
            }
        }
    }

    private func nextDue(for peptide: TrackedPeptide) -> String? {
        guard !peptide.isPaused, peptide.schedule.kind != .unscheduled,
              let next = ProtocolSchedule.nextDose(after: max(store.referenceDate, .now), peptides: [peptide], logs: store.journal.protocolLogs)
        else { return nil }
        let day = next.slot.dayKey == store.todayKey
            ? "Today"
            : DayIdentity.formatted(key: next.slot.dayKey, rawDate: next.at, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return "Next due · \(day), \(next.at.formatted(date: .omitted, time: .shortened))"
    }

    private func togglePause(_ peptide: TrackedPeptide) {
        // Resuming would make a second active peptide, which needs Plus.
        if peptide.isPaused && !store.canAddActivePeptide { showPlus = true; return }
        var updated = peptide
        updated.isPaused.toggle()
        if store.savePeptide(updated, effectiveFrom: store.todayKey) {
            store.showToast(updated.isPaused ? "\(updated.name) paused" : "\(updated.name) resumed")
        }
    }

    private var empty: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Build your protocol").font(.headline).foregroundStyle(Daybook.ink)
                Text("Add each peptide with the schedule you follow. Amounts stay blank until you enter them.")
                    .font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                SetupPrimaryButton(title: "Add a peptide", symbol: "plus", identifier: "protocol.empty-add") { editor = .add }
            }
        }
    }
}

struct PeptideCard: View {
    @Environment(JournalStore.self) private var store
    var peptide: TrackedPeptide
    var nextDue: String? = nil
    var planPaused = false
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                PeptideBadge(name: peptide.name, color: peptide.displayColor, dimmed: peptide.isPaused || planPaused)
                VStack(alignment: .leading, spacing: 3) {
                    Text(peptide.name).font(.system(.body, weight: .semibold)).foregroundStyle(Daybook.ink)
                    Text([peptide.amountText ?? "Dose not set", peptide.schedule.summary].joined(separator: " · "))
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    if planPaused {
                        Label(AlongPlus.pausedLabel, systemImage: "pause.circle")
                            .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                            .accessibilityIdentifier("protocol.plus-paused.\(peptide.name)")
                    } else if peptide.isPaused || !peptide.schedule.times.isEmpty {
                        Text(peptide.isPaused ? "Paused" : peptide.schedule.timesSummary)
                            .font(.footnote).foregroundStyle(Daybook.muted)
                    }
                    if let period = peptide.plannedBreak(on: store.todayKey) {
                        Label("On break · \(period.dateLabel)", systemImage: "pause.circle")
                            .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink)
                    }
                    if let nextDue {
                        Text(nextDue).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.cobalt)
                    }
                    if let expiry = peptide.batchExpirySummary {
                        Text(expiry)
                            .font(.caption.weight(.medium)).foregroundStyle(Daybook.ink)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Daybook.sage, in: Capsule())
                            .padding(.top, 2)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
            }
            .padding(18)
            .daybookCard(radius: 22)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("protocol.peptide.\(peptide.name)")
    }
}
