import SwiftUI

/// Add or edit one peptide in the protocol. Amounts and schedules come from the
/// person; Along never proposes a dose.
struct PeptideEditor: View {
    enum Mode: Identifiable {
        case add
        case edit(TrackedPeptide)
        var id: String {
            switch self {
            case .add: "add"
            case .edit(let peptide): peptide.id.uuidString
            }
        }
    }

    var mode: Mode
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var search = ""
    @State private var amountText = ""
    @State private var unit: DoseUnit = .mg
    @State private var kind: DoseSchedule.Kind = .unscheduled
    @State private var weekdays: Set<Int> = []
    @State private var intervalDays = 2
    @State private var times: [DoseTime] = [DoseTime(hour: 8, minute: 0)]
    @State private var startDate = Date.now
    @State private var tracksBatchExpiry = false
    @State private var batchExpiryDate = Date.now
    @State private var note = ""
    @State private var isPaused = false
    @State private var allowsReminders = true
    /// Nil until the person taps a swatch, so the peptide keeps following its
    /// category default (and a renamed new peptide follows its new name).
    @State private var pickedColor: PeptideColor?
    @State private var confirmRemove = false
    @State private var saveFeedback = 0
    @State private var browsesAll = false
    @State private var showsMoreDetails = false
    @State private var initialForm: FormValues?
    @FocusState private var focused: Field?

    private enum Field { case name, search, amount, note }

    /// What saving would write, compared with the opening values to protect edits.
    private struct FormValues: Equatable {
        var name, amountText, note: String
        var unit: DoseUnit
        var kind: DoseSchedule.Kind
        var weekdays: Set<Int>
        var intervalDays: Int
        var times: [DoseTime]
        var startKey: String
        var batchExpiryKey: String?
        var isPaused, allowsReminders: Bool
        var color: PeptideColor?
    }
    private var formValues: FormValues {
        FormValues(name: name, amountText: amountText, note: note, unit: unit, kind: kind, weekdays: weekdays,
                   intervalDays: intervalDays, times: times, startKey: startKey,
                   batchExpiryKey: tracksBatchExpiry ? DayIdentity.key(for: batchExpiryDate) : nil,
                   isPaused: isPaused, allowsReminders: allowsReminders, color: pickedColor)
    }
    private var hasUnsavedChanges: Bool { initialForm.map { $0 != formValues } ?? false }

    /// A short neutral shortlist. Search always covers the whole library.
    private static let starterNames = ["Semaglutide", "Tirzepatide", "Retatrutide", "BPC-157", "TB-500", "GHK-Cu", "Ipamorelin", "CJC-1295"]
    private var starters: [Peptide] {
        Self.starterNames.compactMap { name in Peptide.library.first { $0.name == name } }
    }

    private var editing: TrackedPeptide? { if case .edit(let peptide) = mode { return peptide }; return nil }
    private var amount: Double? {
        let trimmed = amountText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return trimmed.isEmpty ? nil : Double(trimmed)
    }
    private var amountIsValid: Bool {
        amountText.trimmingCharacters(in: .whitespaces).isEmpty
            || (amount.map { $0.isFinite && $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false)
    }
    private var normalizedTimes: [DoseTime] {
        Array(Set(times)).sorted()
    }
    private var schedule: DoseSchedule {
        kind == .unscheduled ? .unscheduled : DoseSchedule(kind: kind, weekdays: kind == .weekdays ? weekdays : [], intervalDays: intervalDays, times: normalizedTimes)
    }
    @State private var effectiveDate = Date.now
    private var effectiveRange: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: .now)
        let key = editing?.previousSchedules?.last?.until ?? editing?.startKey
        let first = key.flatMap { DayIdentity.date(for: $0) }.map(Calendar.current.startOfDay(for:)) ?? today
        return min(first, today)...Date.now
    }

    private var startKey: String { DayIdentity.key(for: startDate) ?? store.todayKey }
    private var canSave: Bool {
        SetupDraft.validCompound(name.trimmingCharacters(in: .whitespacesAndNewlines))
            && amountIsValid && schedule.isValid && note.count <= TrackedPeptide.noteLimit
    }
    /// The shortlist (or whole library) when the search is empty, otherwise the matches.
    private var rawMatches: [Peptide] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return browsesAll ? Peptide.library : starters }
        return Peptide.matches(query)
    }
    /// Canonical matches that are already tracked in the person's protocol.
    private var alreadyTrackedMatches: [Peptide] {
        let tracked = store.journal.protocolPeptides
        return rawMatches.filter { option in tracked.contains { $0.name.caseInsensitiveCompare(option.name) == .orderedSame } }
    }
    /// Library matches not yet in the protocol.
    private var matches: [Peptide] {
        let tracked = store.journal.protocolPeptides
        return rawMatches.filter { option in !tracked.contains { $0.name.caseInsensitiveCompare(option.name) == .orderedSame } }
    }
    private var displayColor: PeptideColor { pickedColor ?? .default(for: Peptide.category(for: name)) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if editing == nil {
                            namePicker
                        } else {
                            nameField
                            pauseToggle
                        }
                        amountField
                        scheduleKind
                        if kind == .weekdays { weekdayPicker }
                        if kind == .interval { intervalPicker }
                        if kind != .unscheduled {
                            timesPicker
                            startPicker
                            Toggle(isOn: $allowsReminders) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Remind me about this peptide")
                                    Text("Uses your dose reminder settings.").font(.caption).foregroundStyle(SetupTheme.muted)
                                }
                            }
                            .tint(Daybook.cobalt)
                            .accessibilityIdentifier("peptide.reminders")
                        }
                        if let editing, editing.schedule != schedule || editing.isPaused != isPaused || editing.startKey != startKey {
                            DatePicker("Change applies from", selection: $effectiveDate, in: effectiveRange, displayedComponents: .date)
                                .accessibilityIdentifier("peptide.effective-date")
                        }
                        moreDetails
                        if editing != nil {
                            Button(role: .destructive) { confirmRemove = true } label: {
                                Text("Remove from protocol").font(.system(.body, weight: .medium)).frame(maxWidth: .infinity, minHeight: 44)
                            }.accessibilityIdentifier("peptide.remove")
                        }
                    }
                    .padding(.horizontal, 22).padding(.vertical, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                SetupPrimaryButton(title: editing == nil ? "Add to protocol" : "Save changes", enabled: canSave, identifier: "peptide.save", action: save)
                    .padding(.horizontal, 22).padding(.vertical, 12)
            }
            .appBackground()
            .navigationTitle(editing == nil ? "Add a peptide" : "Edit peptide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("peptide.close")
                }
            }
            .alongKeyboardDismiss()
        }
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .sensoryFeedback(.success, trigger: saveFeedback)
        .onAppear {
            guard initialForm == nil else { return }
            prefill()
            initialForm = formValues
        }
        .confirmationDialog("Remove \(name.isEmpty ? "this peptide" : name) from your protocol?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let editing, store.removePeptide(editing.id) {
                    store.showToast("Removed from protocol")
                    dismiss()
                }
            }
        } message: { Text("Its dose history is removed too. Export a backup first if you want to keep it.") }
    }

    private var moreDetails: some View {
        DisclosureGroup(isExpanded: $showsMoreDetails) {
            VStack(alignment: .leading, spacing: 22) {
                if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    colorPicker
                }
                batchExpiryField
                noteField
            }
            .padding(.top, 16)
        } label: {
            label("More details")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("peptide.more-details")
        }
        .tint(Daybook.ink)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
    }

    private var namePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Peptide")
            if name.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(SetupTheme.muted)
                    TextField("Search or type a name", text: $search).focused($focused, equals: .search)
                        .textInputAutocapitalization(.words).submitLabel(.done)
                        .onSubmit(addCustomName)
                        .accessibilityIdentifier("peptide.search")
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Label("Clear search", systemImage: "xmark.circle.fill")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(SetupTheme.muted)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 50)
                .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty && matches.isEmpty {
                    if !alreadyTrackedMatches.isEmpty {
                        let trackedNames = alreadyTrackedMatches.map(\.name).joined(separator: ", ")
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Daybook.cobalt)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Already in your protocol")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Daybook.ink)
                                Text("\(trackedNames) \(alreadyTrackedMatches.count == 1 ? "is" : "are") already tracked.")
                                    .font(.caption)
                                    .foregroundStyle(Daybook.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityIdentifier("peptide.already-tracked")
                    } else {
                        MissingPeptideActions(query: query, customIdentifier: "peptide.pick.custom", addCustom: addCustomName)
                    }
                } else {
                    let matchedViaAlias = !query.isEmpty && rawMatches.contains { peptide in
                        !peptide.name.localizedCaseInsensitiveContains(query)
                            && !peptide.category.localizedCaseInsensitiveContains(query)
                    }
                    if query.isEmpty {
                        Text(browsesAll ? "All peptides" : "Commonly tracked")
                            .font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                    }
                    SetupFlowLayout {
                        ForEach(matches) { peptide in
                            SetupChip(title: peptide.name,
                                      detail: Peptide.matchedAlias(for: peptide.name, query: query).map { "Matches \($0)" } ?? peptide.category,
                                      selected: false,
                                      identifier: "peptide.pick.\(peptide.name)") {
                                name = peptide.name; search = ""; focused = nil
                            }
                        }
                        if !query.isEmpty
                            && alreadyTrackedMatches.isEmpty
                            && !matchedViaAlias
                            && !Peptide.library.contains(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame })
                            && SetupDraft.validCompound(query) {
                            SetupChip(title: "Add “\(query)”", selected: false, identifier: "peptide.pick.custom") { addCustomName() }
                        }
                    }
                    if query.isEmpty {
                        Button(browsesAll ? "Show fewer" : "Browse all \(Peptide.library.count)") { browsesAll.toggle() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .accessibilityIdentifier("peptide.browse-all")
                    }
                }
            } else {
                HStack {
                    PeptideBadge(name: name, color: displayColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                        Text(Peptide.category(for: name)).font(.caption).foregroundStyle(SetupTheme.muted)
                    }
                    Spacer()
                    Button("Change") { name = ""; search = "" }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("peptide.change-name")
                }
                .padding(12)
                .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Name")
            HStack(spacing: 12) {
                PeptideBadge(name: name, color: displayColor)
                TextField("Peptide name", text: $name).focused($focused, equals: .name)
                    .accessibilityIdentifier("peptide.name")
            }
            .padding(.leading, 6).padding(.trailing, 16).frame(minHeight: 56)
            .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var colorPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Colour")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5), spacing: 6) {
                ForEach(PeptideColor.allCases) { swatch in
                    let selected = swatch == displayColor
                    Button { pickedColor = swatch } label: {
                        Circle().fill(swatch.color).frame(width: 36, height: 36)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 1)
                                }
                            }
                            .padding(4)
                            .overlay(Circle().strokeBorder(selected ? SetupTheme.ink : .clear, lineWidth: 2.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel(swatch.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("peptide.color.\(swatch.rawValue)")
                }
            }
            .sensoryFeedback(.selection, trigger: displayColor)
            Text("For recognising it at a glance on Today and in your calendar.")
                .font(.caption).foregroundStyle(SetupTheme.muted)
        }
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Usual amount")
            HStack(spacing: 10) {
                TextField("Optional", text: $amountText).keyboardType(.decimalPad).focused($focused, equals: .amount)
                    .font(.system(size: 22, weight: .semibold))
                    .padding(.horizontal, 16).frame(minHeight: 56)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(amountIsValid ? .clear : Color.red.opacity(0.6)))
                    .accessibilityIdentifier("peptide.amount")
                Menu {
                    Picker("Unit", selection: $unit) { ForEach(DoseUnit.allCases) { Text($0.title).tag($0) } }
                } label: {
                    HStack(spacing: 4) {
                        Text(unit.title).font(.system(.body, weight: .semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(SetupTheme.ink).padding(.horizontal, 16).frame(minHeight: 56)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .accessibilityIdentifier("peptide.unit")
            }
            Text("Optional. Enter the amount you use. Along never suggests a dose.")
                .font(.caption).foregroundStyle(SetupTheme.muted)
        }
    }

    private var scheduleKind: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Schedule")
            AlongChoice(
                options: DoseSchedule.Kind.allCases.map { value in
                    (value: value, title: shortTitle(value), identifier: "peptide.schedule.\(value.rawValue)")
                },
                selection: $kind,
                fill: Daybook.cobalt,
                activeInk: Daybook.onCobalt,
                font: .system(.caption, weight: .semibold)
            )
        }
    }

    private func shortTitle(_ kind: DoseSchedule.Kind) -> String {
        switch kind {
        case .daily: "Daily"
        case .weekdays: "Days"
        case .interval: "Interval"
        case .unscheduled: "Later"
        }
    }

    private var weekdayPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Days")
            WeekdayPicker(selection: $weekdays, identifier: "peptide.weekday")
        }
    }

    private var intervalPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Every")
            HStack {
                Stepper(value: $intervalDays, in: DoseSchedule.intervalRange) {
                    Text("\(intervalDays) days").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                }
                .accessibilityIdentifier("peptide.interval")
            }
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var timesPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                label("Dose times")
                Spacer()
                if times.count < DoseSchedule.maximumTimes {
                    Button {
                        times.append(newTime())
                    } label: {
                        Label("Add time", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("peptide.add-time")
                }
            }
            ForEach(Array(times.enumerated()), id: \.offset) { index, _ in
                HStack {
                    DatePicker("Time \(index + 1)", selection: binding(for: index), displayedComponents: .hourAndMinute)
                        .labelsHidden().accessibilityIdentifier("peptide.time.\(index)")
                    Spacer()
                    if times.count > 1 {
                        Button(role: .destructive) {
                            guard times.indices.contains(index), times.count > 1 else { return }
                            times.remove(at: index)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(SetupTheme.muted)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Remove time").accessibilityIdentifier("peptide.remove-time.\(index)")
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 52)
                .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var startPicker: some View {
        HStack {
            label("Started")
            Spacer()
            DatePicker("Started", selection: $startDate, in: ...Date.now, displayedComponents: .date)
                .labelsHidden().accessibilityIdentifier("peptide.start")
        }
    }

    private var batchExpiryField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $tracksBatchExpiry) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Track batch expiry").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    Text("Optional. Along can remind you before the date you set — never what to dose.")
                        .font(.caption).foregroundStyle(SetupTheme.muted)
                }
            }
            .tint(Daybook.cobalt)
            .accessibilityIdentifier("peptide.batch.toggle")
            if tracksBatchExpiry {
                HStack {
                    label("Expires")
                    Spacer()
                    DatePicker("Expires", selection: $batchExpiryDate, displayedComponents: .date)
                        .labelsHidden().accessibilityIdentifier("peptide.batch.expiry")
                }
                Text("Choose the printed expiry date on your vial")
                    .font(.caption).foregroundStyle(SetupTheme.muted)
            }
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Note")
            TextField("Anything to remember about this peptide", text: $note, axis: .vertical)
                .lineLimit(2...4).focused($focused, equals: .note)
                .padding(14)
                .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityIdentifier("peptide.note")
        }
    }

    private var pauseToggle: some View {
        Toggle(isOn: $isPaused) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pause peptide").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                Text("Keeps the history. Nothing is due while paused.").font(.caption).foregroundStyle(SetupTheme.muted)
            }
        }
        .tint(Daybook.cobalt)
        .accessibilityIdentifier("peptide.pause")
    }

    private func binding(for index: Int) -> Binding<Date> {
        Binding(
            get: {
                guard times.indices.contains(index) else {
                    return Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now) ?? .now
                }
                let time = times[index]
                return Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
            },
            set: { date in
                guard times.indices.contains(index) else { return }
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                times[index] = DoseTime(hour: parts.hour ?? 8, minute: parts.minute ?? 0)
            }
        )
    }

    /// A plain placeholder for the picker, not a suggested dosing interval.
    private func newTime() -> DoseTime {
        let existing = Set(times)
        return [12, 8, 16, 20, 9, 14, 18, 21, 7, 10, 15, 22].lazy.map { DoseTime(hour: $0, minute: 0) }
            .first { !existing.contains($0) } ?? DoseTime(hour: 12, minute: 0)
    }

    private func addCustomName() {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SetupDraft.validCompound(query) else { return }
        name = Peptide.library.first { $0.name.caseInsensitiveCompare(query) == .orderedSame }?.name ?? query
        search = ""; focused = nil
    }

    private func prefill() {
        guard let peptide = editing else {
            startDate = DayIdentity.date(for: store.todayKey) ?? .now
            return
        }
        name = peptide.name
        amountText = peptide.amount.map { $0.formatted(.number.precision(.fractionLength(0...3)).grouping(.never)) } ?? ""
        unit = peptide.unit
        kind = peptide.schedule.kind
        weekdays = peptide.schedule.weekdays
        intervalDays = peptide.schedule.intervalDays
        times = peptide.schedule.sortedTimes.isEmpty ? [DoseTime(hour: 8, minute: 0)] : peptide.schedule.sortedTimes
        startDate = DayIdentity.date(for: peptide.startKey) ?? .now
        if let key = peptide.batchExpiryKey, let date = DayIdentity.date(for: key) {
            tracksBatchExpiry = true
            batchExpiryDate = date
        }
        note = peptide.note
        showsMoreDetails = peptide.batchExpiryKey != nil || !peptide.note.isEmpty
        isPaused = peptide.isPaused
        allowsReminders = peptide.doseRemindersEnabled != false
        pickedColor = peptide.color
    }

    private func save() {
        times = normalizedTimes
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var peptide = editing ?? TrackedPeptide(name: trimmed, schedule: schedule, startKey: startKey)
        peptide.name = trimmed
        peptide.amount = amount
        peptide.unit = unit
        peptide.schedule = schedule
        peptide.startKey = startKey
        peptide.batchExpiryKey = tracksBatchExpiry ? DayIdentity.key(for: batchExpiryDate) : nil
        peptide.note = note
        peptide.isPaused = isPaused
        peptide.doseRemindersEnabled = allowsReminders ? nil : false
        peptide.color = pickedColor
        if store.savePeptide(peptide, effectiveFrom: DayIdentity.key(for: effectiveDate)) {
            saveFeedback += 1
            store.showToast(editing == nil ? "\(trimmed) added" : "Saved")
            dismiss()
        }
    }
}
