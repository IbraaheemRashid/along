import AppIntents
import SwiftUI

/// Every switch applies at once. The preview shows exactly what the Lock Screen will say.
struct ReminderSettingsView: View {
    @Environment(JournalStore.self) private var store
    @Environment(ReminderStore.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    /// What the switches show while iOS is asked, so a tap never feels ignored.
    @State private var pending: ReminderPreferences?

    private var sources: [DoseReminderSource] { store.reminderSources }
    private var batches: [BatchExpiryReminderSource] { store.journal.batchExpiryReminderSources }
    private var preferences: ReminderPreferences { pending ?? reminders.suggestedPreferences() }
    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides.filter { !$0.isPaused } }
    private var needsSettings: Bool { reminders.permission == .denied || reminders.permission == .quiet }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                NotificationPreview(source: previewSource, isPrivate: preferences.isPrivate)
                choices
                if preferences.enabled { schedule }
                if reminders.deliveryEnabled { siri }
            }
            .padding(20)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("Reminders").navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
        .sensoryFeedback(.selection, trigger: reminders.preferences)
    }

    // MARK: Choices

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsGroup {
                SettingsToggle(title: "Dose reminders", symbol: "bell.fill", first: true, identifier: "reminders.enabled",
                               isOn: choice(\.enabled))
                SettingsToggle(title: "Hide names and amounts", detail: "In reminders, widgets and Siri", symbol: "eye.slash.fill",
                               identifier: "reminders.private", isOn: choice(\.isPrivate))
                SettingsToggle(title: "Vault discard dates", detail: "\(DoseTime(hour: 9, minute: 0).text) on a date you entered", symbol: "cross.vial.fill",
                               identifier: "reminders.vault", isOn: choice(\.vaultDates))
                    .disabled(!preferences.enabled)
            }
            .disabled(reminders.isBusy || !reminders.deliveryEnabled)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if reminders.isBusy { ProgressView().controlSize(.mini) }
                else { Image(systemName: statusSymbol).font(.footnote.weight(.semibold)).foregroundStyle(needsSettings ? Daybook.caution : Daybook.muted).accessibilityHidden(true) }
                Text(status).font(.footnote).foregroundStyle(needsSettings ? Daybook.ink : Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reminders.status")
            }
            .padding(.horizontal, 6)
            if needsSettings {
                AppCapsuleButton(title: "Open notification settings", symbol: "gearshape.fill", expands: true, identifier: "reminders.system") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        }
    }

    private var status: String {
        // A failure needs the longer explanation; a success is already visible in the switch.
        if let message = reminders.message, !reminders.isScheduled, preferences.enabled || needsSettings { return message }
        return reminders.statusText
    }
    private var statusSymbol: String {
        needsSettings ? "exclamationmark.triangle.fill" : reminders.isScheduled ? "checkmark.circle.fill" : "info.circle"
    }

    private func choice(_ key: WritableKeyPath<ReminderPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { preferences[keyPath: key] }, set: { value in
            var next = reminders.suggestedPreferences()
            next[keyPath: key] = value
            pending = next
            Task {
                await reminders.save(next, sources: sources, batchExpiries: batches)
                pending = nil
            }
        })
    }

    private func refresh() async {
        await reminders.refresh()
        if reminders.preferences.isEnabled {
            await reminders.sync(sources: sources, batchExpiries: batches)
        }
    }

    private var siri: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Siri and Shortcuts")
            VStack(alignment: .leading, spacing: 14) {
                Text("Say “Log my dose in Along” or “What’s my next dose in Along?” Log dose also works from the Action button and in your own shortcuts.")
                    .font(.subheadline).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                ShortcutsLink()
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
        }
    }

    // MARK: Which peptides, and when

    private struct Upcoming { var peptide: [UUID: Date] = [:]; var dates: [(name: String, key: String)] = [] }

    /// The next reminder for each peptide, from the same plan iOS receives.
    private var upcoming: Upcoming {
        let now = Date.now
        var result = Upcoming()
        for plan in ReminderPlanner.schedules(for: preferences, sources: sources, batchExpiries: batches, now: now) {
            guard plan.isDose, let next = plan.nextDate(after: now),
                  let id = ReminderDestination(identifier: plan.id, deliveredAt: now)?.peptideID else { continue }
            result.peptide[id] = min(result.peptide[id] ?? next, next)
        }
        let today = store.todayKey
        result.dates = batches.filter { $0.expiryKey >= today && (!$0.isVaultDate || preferences.vaultDates) }
            .sorted { $0.expiryKey < $1.expiryKey }.map { ($0.isVaultDate ? "Vault discard date" : "\($0.name) batch date", $0.expiryKey) }
        return result
    }

    @ViewBuilder private var schedule: some View {
        let upcoming = self.upcoming
        if !peptides.isEmpty {
            SettingsGroup(title: "Remind me for") {
                ForEach(peptides) { peptide in
                    let next = upcoming.peptide[peptide.id]
                    let hasTimes = peptide.schedule.kind != .unscheduled
                    VStack(spacing: 0) {
                        if peptide.id != peptides.first?.id { Divider().overlay(Daybook.edge).padding(.leading, 50) }
                        Toggle(isOn: Binding(get: { hasTimes && peptide.doseRemindersEnabled != false }, set: { set(peptide, reminds: $0) })) {
                            HStack(spacing: 12) {
                                PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 38, dimmed: !hasTimes || peptide.doseRemindersEnabled == false)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(peptide.name).font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                                    Text(!hasTimes ? "No schedule yet" : next.map { "Next \(Self.moment($0))" } ?? peptide.schedule.summary)
                                        .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                                }
                            }
                            .padding(.vertical, 9)
                        }
                        .tint(Daybook.action)
                        .disabled(!hasTimes || reminders.isBusy)
                        .accessibilityIdentifier("reminders.peptide.\(peptide.name)")
                    }
                }
            }
        }
        if !upcoming.dates.isEmpty {
            SettingsGroup(title: "Dates you saved") {
                ForEach(Array(upcoming.dates.enumerated()), id: \.offset) { index, item in
                    FactLine(title: item.name, value: DayIdentity.formatted(key: item.key, rawDate: .now, style: .dateTime.day().month(.abbreviated).year()), first: index == 0)
                }
            }
        }
    }

    private func set(_ peptide: TrackedPeptide, reminds: Bool) {
        store.updateJournal { journal in
            guard let index = journal.peptides?.firstIndex(where: { $0.id == peptide.id }) else { return }
            // Nil is the stored form of "on", as the peptide editor writes it.
            journal.peptides?[index].doseRemindersEnabled = reminds ? nil : false
        }
    }

    private static func moment(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "today, \(time)" }
        if Calendar.current.isDateInTomorrow(date) { return "tomorrow, \(time)" }
        return "\(date.formatted(.dateTime.weekday(.wide))), \(time)"
    }

    /// The person's own next reminder, so the example is never a made-up dose.
    private var previewSource: DoseReminderSource {
        sources.first ?? DoseReminderSource(id: "example", name: "Your peptide", amountText: "your amount", cadence: .daily, times: [])
    }
}

/// A dose reminder as it appears on the Lock Screen, with its two actions.
struct NotificationPreview: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var source: DoseReminderSource
    var isPrivate: Bool

    var body: some View {
        let copy = ReminderPlanner.copy(for: source, isPrivate: isPrivate)
        let shape = RoundedRectangle(cornerRadius: DaybookChrome.hero, style: .continuous)
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 11) {
                AlongMark(size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(copy.title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                            .contentTransition(.opacity)
                        Spacer(minLength: 8)
                        if !typeSize.isAccessibilitySize { Text("now").font(.footnote).foregroundStyle(Daybook.muted) }
                    }
                    Text(copy.body).font(.subheadline).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(13)
            .background(Daybook.surface.opacity(0.94), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            HStack(spacing: 8) {
                action("Log dose", symbol: "checkmark.circle")
                action("Remind me in \(ReminderPlanner.snoozeMinutes) min", symbol: "clock")
            }
        }
        .padding(16)
        .background {
            shape.fill(LinearGradient(colors: [Color(red: 0.13, green: 0.26, blue: 0.76), Color(red: 0.08, green: 0.17, blue: 0.50)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { PostmarkWaves().stroke(.white.opacity(0.10), lineWidth: 2).clipShape(shape) }
        }
        .animation(.easeOut(duration: 0.2), value: isPrivate)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of a reminder. \(copy.title). \(copy.body) You can log the dose or ask again in \(ReminderPlanner.snoozeMinutes) minutes from the notification.")
        .accessibilityIdentifier("reminders.preview")
    }

    private func action(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink)
            .labelStyle(TightLabelStyle())
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(Daybook.surface.opacity(0.86), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
