import SwiftUI

/// The person's protocol: this week at a glance, then each peptide. It is the
/// Protocol tab, and can also be opened as a sheet.
struct ProtocolPeptidesView: View {
    var isTab = false
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @State private var editor: PeptideEditor.Mode?
    @State private var path: [UUID] = []

    private var active: [TrackedPeptide] { store.journal.activePeptides }
    private var paused: [TrackedPeptide] { store.journal.protocolPeptides.filter(\.isPaused) }
    private var isEmpty: Bool { store.journal.protocolPeptides.isEmpty }
    /// The empty card carries its own Add button, so the header never doubles it.
    private var canAdd: Bool { !isEmpty && store.journal.protocolPeptides.count < TrackedPeptide.limit }

    private var reminderPrompt: (title: String, detail: String)? {
        guard !isEmpty, !reminders.isScheduled else { return nil }
        if !reminders.preferences.isEnabled {
            let asked = store.journal.setupProfile?.obstacles.contains(.forgetting) == true
                || store.journal.setupProfile?.remindersRequested == true
            return ("Reminders are off", asked ? "You wanted help remembering doses." : "Turn them on to get a nudge at each dose time.")
        }
        // Reminders that are on but have nothing to schedule don't need attention.
        if store.reminderSources.isEmpty && store.journal.batchExpiryReminderSources.isEmpty { return nil }
        return ("Reminders aren’t scheduled", "Check your notification settings.")
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isTab || !isEmpty { header }
                    if isEmpty {
                        EmptyProtocolCard(identifier: "protocol.empty-add") { editor = .add }
                    } else {
                        if !active.isEmpty { ProtocolWeekGrid(peptides: active) { path.append($0) } }
                        section("Active", peptides: active)
                        section("Paused", peptides: paused)
                        if let reminderPrompt { reminderBanner(reminderPrompt) }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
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
            .navigationDestination(for: UUID.self) { PeptideDetailView(peptideID: $0) }
            .sheet(item: $editor) { PeptideEditor(mode: $0) }
        }
        .tint(Daybook.cobalt)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            if isTab {
                DaybookTitle(title: "Protocol", motif: .book, titleID: "protocol.title", showMotif: false)
            } else {
                Spacer(minLength: 0)
            }
            if !isEmpty {
                NavigationLink { ProtocolCalendar() } label: {
                    Image(systemName: "calendar").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                        .frame(width: 44, height: 44)
                        .background(Daybook.surface, in: Circle())
                        .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.7))
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Protocol calendar and planned breaks")
                .accessibilityIdentifier("protocol.calendar")
            }
            if canAdd {
                AppIconButton(title: "Add a peptide", symbol: "plus", filled: true, identifier: "protocol.add") { editor = .add }
            }
        }
        .padding(.top, 8)
    }

    private func reminderBanner(_ prompt: (title: String, detail: String)) -> some View {
        NavigationLink {
            ReminderSettingsView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "bell.badge").font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .iconFrame(42).background(Daybook.surface, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(prompt.title).font(.subheadline.weight(.bold)).foregroundStyle(Daybook.ink)
                    Text(prompt.detail).font(.footnote).foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.cobalt)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .background(Daybook.tint, in: RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("protocol.reminders")
    }

    @ViewBuilder private func section(_ title: String, peptides: [TrackedPeptide]) -> some View {
        if !peptides.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: title, trailing: "\(peptides.count)")
                ForEach(peptides) { peptide in
                    PeptideCard(peptide: peptide) { path.append(peptide.id) }
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { editor = .edit(peptide) }
                            Button(peptide.isPaused ? "Resume" : "Pause", systemImage: peptide.isPaused ? "play" : "pause") { togglePause(peptide) }
                        }
                }
            }
        }
    }

    private func togglePause(_ peptide: TrackedPeptide) {
        if store.togglePause(peptide) {
            store.showToast(peptide.isPaused ? "\(peptide.name) resumed" : "\(peptide.name) paused")
        }
    }
}

extension JournalStore {
    @discardableResult func togglePause(_ peptide: TrackedPeptide) -> Bool {
        var updated = peptide
        updated.isPaused.toggle()
        return savePeptide(updated, effectiveFrom: todayKey)
    }

    /// "Next: Tomorrow at 20:00", or today's dose while it is open. Nil when nothing is scheduled.
    func nextLine(for peptide: TrackedPeptide) -> String? {
        ProtocolSchedule.nextLine(for: peptide, logs: journal.protocolLogs, now: max(referenceDate, .now))
    }
}

/// One tracked peptide: its vial, its plan in a sentence, and when it is next due.
struct PeptideCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    var peptide: TrackedPeptide
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            // The largest text needs the whole width: no picture, and the amount goes below the name.
            let isLarge = typeSize.isAccessibilitySize
            let heading = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            HStack(spacing: 16) {
                if !isLarge {
                    VialDrawing(fraction: store.journal.pictureVial(for: peptide)?.fillFraction,
                                tint: peptide.isPaused ? Color(white: 0.6) : peptide.displayColor.cap,
                                monogram: PeptideBadge.monogram(for: peptide.name))
                        .frame(width: 38, height: 72)
                }
                VStack(alignment: .leading, spacing: 3) {
                    heading {
                        Text(peptide.name).font(.headline).foregroundStyle(Daybook.ink)
                        if let amount = peptide.amountText {
                            Text(amount).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.muted)
                        }
                    }
                    Text(peptide.schedule.sentence).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
                    if let status { status.font(.footnote.weight(.semibold)).padding(.top, 2) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !isLarge {
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 14)
            .daybookCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("protocol.peptide.\(peptide.name)")
    }

    private var status: Text? {
        if peptide.isPaused { return Text("Paused").foregroundStyle(Daybook.muted) }
        if let period = peptide.plannedBreak(on: store.todayKey) {
            return Text("On a break, \(period.dateLabel)").foregroundStyle(Daybook.muted)
        }
        if peptide.schedule.kind == .unscheduled { return Text("Add days and times").foregroundStyle(Daybook.cobalt) }
        if let line = store.nextLine(for: peptide) { return Text(line).foregroundStyle(Daybook.cobalt) }
        return nil
    }
}
