import SwiftUI

struct ReminderSettingsView: View {
    /// A pushed page with its own scrolling and a pinned Save button. Left off
    /// where the controls sit inside another scrolling screen.
    var isPage = false
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false
    @State private var draft = ReminderPreferences()
    @State private var loaded = false

    private var sources: [DoseReminderSource] { store.reminderSources }
    private var batches: [BatchExpiryReminderSource] { store.journal.batchExpiryReminderSources }
    private var planned: [ReminderSchedule] {
        ReminderPlanner.schedules(for: draft, sources: sources, batchExpiries: batches)
    }

    private var hasUnsavedChanges: Bool { loaded && draft != reminders.suggestedPreferences() }

    var body: some View {
        Group {
            if isPage { page }
            else {
                VStack(alignment: .leading, spacing: 16) {
                    controls
                    saveButton
                    saveMessage
                }
            }
        }
        .disabled(reminders.isBusy)
        .task {
            if !loaded {
                draft = reminders.suggestedPreferences()
                loaded = true
            }
            await reminders.refresh()
            if reminders.preferences.isEnabled {
                _ = await reminders.sync(sources: sources, batchExpiries: batches)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await reminders.refresh()
                    if reminders.preferences.isEnabled {
                        _ = await reminders.sync(sources: sources, batchExpiries: batches)
                    }
                }
            }
        }
        .onChange(of: store.journal.protocolPeptides) { _, _ in
            Task {
                if reminders.preferences.isEnabled {
                    _ = await reminders.sync(sources: sources, batchExpiries: batches)
                }
            }
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                controls
                saveMessage
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            saveButton
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Daybook.paper)
        }
        .appBackground()
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(hasUnsavedChanges)
        .toolbar {
            if hasUnsavedChanges {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { confirmDiscard = true }.accessibilityIdentifier("reminders.back")
                }
            }
        }
        .interactiveDismissDisabled(hasUnsavedChanges)
        .confirmationDialog("Discard unsaved reminder changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    private var saveButton: some View {
        SetupPrimaryButton(title: reminders.isBusy ? "Saving…" : "Save reminders", symbol: "bell",
                           enabled: !reminders.isBusy && reminders.deliveryEnabled, identifier: "reminders.save") {
            Task { await reminders.save(draft, sources: sources, batchExpiries: batches) }
        }
        .opacity(reminders.deliveryEnabled ? 1 : 0.5)
    }

    @ViewBuilder private var saveMessage: some View {
        if let message = reminders.message {
            Text(message).font(.caption).foregroundStyle(SetupTheme.muted)
                .accessibilityIdentifier("reminders.message")
        }
    }

    private var checkInTimeText: String {
        let day = Calendar.current.weekdaySymbols[max(0, min(6, draft.weeklyDay - 1))]
        let time = Calendar.current.date(bySettingHour: draft.weeklyHour, minute: draft.weeklyMinute, second: 0, of: .now)?
            .formatted(date: .omitted, time: .shortened) ?? ""
        return "One nudge on \(day)s at \(time) to rate your week."
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: $draft.enabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reminders").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    Text("Dose and batch alerts can show the name and amount.").font(.caption).foregroundStyle(SetupTheme.muted)
                }
            }
            .tint(Daybook.cobalt)
            .frame(minHeight: 44)
            .accessibilityIdentifier("reminders.enabled")

            if draft.enabled {
                Toggle(isOn: $draft.vaultDates) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Vault discard dates").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        Text("One private alert at 9 AM on each date you enter for a mixed vial or open bottle.")
                            .font(.caption).foregroundStyle(Daybook.muted)
                    }
                }
                .tint(Daybook.cobalt)
                .frame(minHeight: 44)
                .accessibilityIdentifier("reminders.vault")
                Toggle(isOn: $draft.checkIn) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Weekly check-in").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        Text(checkInTimeText)
                            .font(.caption).foregroundStyle(Daybook.muted)
                    }
                }
                .tint(Daybook.cobalt)
                .frame(minHeight: 44)
                .accessibilityIdentifier("reminders.checkin")
                let planned = self.planned
                let upcoming = batches.filter { batch in
                    planned.contains { $0.id.hasPrefix("\(ReminderPlanner.batchPrefix)\(batch.id).") }
                }
                if sources.isEmpty && upcoming.isEmpty {
                    Text("No upcoming reminders. Add a schedule or track a date in Vault.")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Will remind for").font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                        let rowLayout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                        ForEach(sources, id: \.id) { source in
                            rowLayout {
                                Text(source.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Daybook.ink)
                                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                                Text(scheduleText(for: source))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Daybook.muted)
                                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                            }
                        }
                        ForEach(upcoming, id: \.id) { batch in
                            rowLayout {
                                Text(batch.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Daybook.ink)
                                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                                Text("\(batch.isVaultDate ? "Discard" : "Batch") · \(DayIdentity.formatted(key: batch.expiryKey, rawDate: .now, style: .dateTime.month(.abbreviated).day().year()))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Daybook.muted)
                            }
                        }
                        if planned.contains(where: { !$0.repeats && $0.id.hasPrefix(ReminderPlanner.idPrefix) }) {
                            Text("Along queues upcoming doses and refreshes the list when you open the app.")
                                .font(.caption).foregroundStyle(Daybook.muted)
                        }
                        if planned.count >= ReminderPlanner.maximumSchedules {
                            Text("Showing the first \(ReminderPlanner.maximumSchedules) reminders. iOS caps pending notifications.")
                                .font(.caption).foregroundStyle(Daybook.muted)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .daybookCard(radius: 18)
                }
            }

            Label(reminders.statusText, systemImage: reminders.isScheduled ? "bell.badge" : "bell")
                .font(.subheadline).foregroundStyle(SetupTheme.ink)
                .accessibilityIdentifier("reminders.status")

            if reminders.permission == .denied || reminders.permission == .quiet {
                Button("Open iOS notification settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
        }
    }

    private func scheduleText(for source: DoseReminderSource) -> String {
        let parts = [source.amountText].compactMap { $0 } + source.times.map(timeText)
        return parts.joined(separator: " · ")
    }

    private func timeText(_ time: DoseReminderSource.Time) -> String {
        let date = Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
