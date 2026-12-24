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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion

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
    private var starters: [Peptide] { Array(Peptide.popular.prefix(8)) }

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
    /// Named on the button until it's filled in, so a grey button always says why.
    private var missing: String? {
        if !amountIsValid { return "Check the amount" }
        guard kind != .unscheduled else { return nil }
        if kind == .weekdays, weekdays.isEmpty { return "Choose at least one day" }
        return times.isEmpty ? "Add a time" : nil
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
    private var displayColor: PeptideColor { pickedColor ?? (editing == nil ? offeredColor(for: name) : .default(for: Peptide.category(for: name))) }
    /// A new peptide doesn't open in a colour another one already has.
    private var freeColor: PeptideColor? {
        editing == nil ? .distinct(for: Peptide.category(for: name), among: store.journal.protocolPeptides.map(\.displayColor)) : nil
    }
    private func offeredColor(for name: String) -> PeptideColor {
        let category = Peptide.category(for: name)
        return .distinct(for: category, among: store.journal.protocolPeptides.map(\.displayColor)) ?? .default(for: category)
    }

    /// A new peptide starts with one question: which one?
    private var isChoosing: Bool { editing == nil && name.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: editing == nil ? "Add a peptide" : "Edit peptide", closeID: "peptide.close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if isChoosing {
                        namePicker
                    } else {
                        identity
                        amountField
                        scheduleSection
                        moreDetails
                        if editing != nil { endings }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .id(isChoosing)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !isChoosing {
                    SetupPrimaryButton(title: missing ?? (editing == nil ? "Add to protocol" : "Save changes"), enabled: canSave, identifier: "peptide.save", action: save)
                        .alongActionBar()
                }
            }
        }
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .sensoryFeedback(.success, trigger: saveFeedback)
        .onAppear {
            guard initialForm == nil else { return }
            prefill()
            initialForm = formValues
        }
    }

    // MARK: Choosing a peptide

    @ViewBuilder private var namePicker: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
            TextField("Search or type a name", text: $search).focused($focused, equals: .search)
                .textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done)
                .onSubmit(addCustomName)
                .accessibilityIdentifier("peptide.search")
            if !search.isEmpty {
                Button { search = "" } label: {
                    Label("Clear search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                        .foregroundStyle(Daybook.muted).iconFrame(44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16).padding(.trailing, search.isEmpty ? 16 : 4).frame(minHeight: 52)
        .daybookCard(raised: false, radius: DaybookChrome.search)

        if !query.isEmpty && matches.isEmpty {
            if alreadyTrackedMatches.isEmpty {
                MissingPeptideActions(query: query, customIdentifier: "peptide.pick.custom", addCustom: addCustomName)
                    .padding(.horizontal, 16).padding(.vertical, 8).daybookCard(raised: false)
            } else {
                Label("\(alreadyTrackedMatches.map(\.name).formatted(.list(type: .and))) \(alreadyTrackedMatches.count == 1 ? "is" : "are") already in your protocol.",
                      systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Daybook.tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityIdentifier("peptide.already-tracked")
            }
        } else {
            ForEach(sections(for: query), id: \.title) { section in
                VStack(alignment: .leading, spacing: 10) {
                    AppSectionTitle(title: section.title)
                    VStack(spacing: 0) {
                        ForEach(Array(section.items.enumerated()), id: \.element.id) { index, peptide in
                            if index > 0 { Divider().overlay(Daybook.edge).padding(.leading, typeSize.isAccessibilitySize ? 0 : 52) }
                            pickRow(peptide.name, detail: Peptide.matchedAlias(for: peptide.name, query: query).map { "Matches \($0)" }
                                    ?? (browsesAll && query.isEmpty ? nil : peptide.category),
                                    identifier: "peptide.pick.\(peptide.name)") {
                                name = peptide.name; search = ""; focused = nil
                            }
                        }
                        if offersCustom(query) {
                            Divider().overlay(Daybook.edge).padding(.leading, typeSize.isAccessibilitySize ? 0 : 52)
                            pickRow(query, detail: "Add with this name", identifier: "peptide.pick.custom", action: addCustomName)
                        }
                    }
                    .padding(.horizontal, 14).daybookCard()
                }
            }
            if query.isEmpty {
                AppCapsuleButton(title: browsesAll ? "Show fewer" : "Browse all \(Peptide.library.count)", primary: false, expands: true,
                                 identifier: "peptide.browse-all") { browsesAll.toggle() }
                Text("Not listed? Type its name to add it yourself.").font(.footnote).foregroundStyle(Daybook.muted)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func sections(for query: String) -> [(title: String, items: [Peptide])] {
        if !query.isEmpty { return [("Results", matches)] }
        guard browsesAll else { return [("Commonly tracked", matches)] }
        var order: [String] = []
        for peptide in matches where !order.contains(peptide.category) { order.append(peptide.category) }
        return order.map { category in (category, matches.filter { $0.category == category }) }
    }

    /// Offer the typed text as its own peptide only when it isn't another name for one in the library.
    private func offersCustom(_ query: String) -> Bool {
        let matchedViaAlias = rawMatches.contains {
            !$0.name.localizedCaseInsensitiveContains(query) && !$0.category.localizedCaseInsensitiveContains(query)
        }
        return !query.isEmpty && alreadyTrackedMatches.isEmpty && !matchedViaAlias && SetupDraft.validCompound(query)
            && !Peptide.library.contains { $0.name.caseInsensitiveCompare(query) == .orderedSame }
    }

    private func pickRow(_ title: String, detail: String?, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    PeptideBadge(name: title, color: .default(for: Peptide.category(for: title)), size: 38)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(Daybook.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "plus").font(.subheadline.weight(.bold)).foregroundStyle(Daybook.cobalt).accessibilityHidden(true)
            }
            .padding(.vertical, 9).frame(minHeight: 58).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Name and colour

    private var identity: some View {
        HStack(alignment: .center, spacing: 18) {
            if !typeSize.isAccessibilitySize {
                VialDrawing(fraction: 0.62, tint: displayColor.cap, monogram: PeptideBadge.monogram(for: name))
                    .frame(width: 62, height: 118)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: displayColor)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if editing == nil {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                            Text(Peptide.category(for: name)).font(.footnote).foregroundStyle(Daybook.muted)
                        }
                        Spacer(minLength: 0)
                        Button("Change") { name = ""; search = "" }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                            .padding(.vertical, -10)
                            .accessibilityIdentifier("peptide.change-name")
                    } else {
                        TextField("Peptide name", text: $name).focused($focused, equals: .name)
                            .font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                            .padding(.horizontal, 12).frame(minHeight: 46)
                            .background(Daybook.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityIdentifier("peptide.name")
                    }
                }
                colorPicker
            }
        }
        .padding(16).daybookCard()
    }

    private var colorPicker: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 5), spacing: 0) {
            ForEach(PeptideColor.allCases) { swatch in
                let selected = swatch == displayColor
                Button { pickedColor = swatch } label: {
                    Circle().fill(swatch.color.gradient).frame(width: 28, height: 28)
                        .padding(4)
                        .overlay(Circle().strokeBorder(selected ? swatch.color : .clear, lineWidth: 2.5))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel(swatch.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("peptide.color.\(swatch.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: displayColor)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Colour")
    }

    // MARK: Amount

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Usual amount", trailing: "Optional")
            VStack(alignment: .leading, spacing: 8) {
                AmountRow(placeholder: "Amount", text: $amountText, unit: $unit, isValid: amountIsValid, fieldID: "peptide.amount", unitID: "peptide.unit")
                    .focused($focused, equals: .amount)
                Text("Enter the amount you use. Along never suggests a dose.").font(.footnote).foregroundStyle(Daybook.muted)
            }
            .padding(16).daybookCard()
        }
    }

    // MARK: Schedule

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Schedule")
            VStack(alignment: .leading, spacing: 0) {
                kindTiles.padding(.vertical, 16)
                if kind == .weekdays {
                    WeekdayPicker(selection: $weekdays, identifier: "peptide.weekday").padding(.bottom, 16)
                }
                if kind == .interval {
                    row {
                        Stepper(value: $intervalDays, in: DoseSchedule.intervalRange) {
                            Text("Every \(intervalDays) days").font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
                        }
                        .accessibilityIdentifier("peptide.interval")
                    }
                }
                if kind != .unscheduled {
                    timesPicker
                    row {
                        Text(startKey > store.todayKey ? "Starts" : "Started").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        Spacer(minLength: 8)
                        DatePicker("Start date", selection: $startDate, in: startRange, displayedComponents: .date)
                            .labelsHidden().accessibilityIdentifier("peptide.start")
                    }
                    if let editing, editing.schedule != schedule || editing.isPaused != isPaused || editing.startKey != startKey {
                        row {
                            Text("Change applies from").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                            Spacer(minLength: 8)
                            DatePicker("Change applies from", selection: $effectiveDate, in: effectiveRange, displayedComponents: .date)
                                .labelsHidden().accessibilityIdentifier("peptide.effective-date")
                        }
                    }
                    row {
                        Toggle("Remind me at each time", isOn: $allowsReminders)
                            .font(.body.weight(.medium)).foregroundStyle(Daybook.ink).tint(Daybook.action)
                            .accessibilityIdentifier("peptide.reminders")
                    }
                }
            }
            .padding(.horizontal, 16).daybookCard()
            if let preview {
                Label(preview, systemImage: "calendar.badge.clock")
                    .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("peptide.schedule.preview")
            }
        }
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Divider().overlay(Daybook.edge)
            HStack(spacing: 8) { content() }.frame(minHeight: 56)
        }
    }

    private var kindTiles: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(DoseSchedule.Kind.allCases) { value in
                let selected = kind == value
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Button { kind = value } label: {
                    HStack(spacing: 9) {
                        Image(systemName: symbol(value)).font(.subheadline.weight(.semibold)).frame(width: 20)
                            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.cobalt).accessibilityHidden(true)
                        Text(title(value)).font(.subheadline.weight(.semibold))
                            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.75)
                            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.ink)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 50)
                    .background(selected ? Daybook.action : Daybook.well, in: shape)
                    .contentShape(shape)
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("peptide.schedule.\(value.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: kind)
    }

    private func title(_ kind: DoseSchedule.Kind) -> String {
        switch kind {
        case .daily: "Every day"
        case .weekdays: "Set weekdays"
        case .interval: "Every few days"
        case .unscheduled: "No schedule"
        }
    }

    private func symbol(_ kind: DoseSchedule.Kind) -> String {
        switch kind {
        case .daily: "sun.max.fill"
        case .weekdays: "calendar"
        case .interval: "repeat"
        case .unscheduled: "hand.tap.fill"
        }
    }

    private var timesPicker: some View {
        VStack(spacing: 0) {
            ForEach(Array(times.enumerated()), id: \.offset) { index, _ in
                row {
                    Text(times.count == 1 ? "Time" : "Time \(index + 1)").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                    Spacer(minLength: 8)
                    DatePicker("Time \(index + 1)", selection: binding(for: index), displayedComponents: .hourAndMinute)
                        .labelsHidden().accessibilityIdentifier("peptide.time.\(index)")
                    if times.count > 1 {
                        Button {
                            guard times.indices.contains(index), times.count > 1 else { return }
                            times.remove(at: index)
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(Daybook.muted)
                                .dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: 36, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove time").accessibilityIdentifier("peptide.remove-time.\(index)")
                    }
                }
            }
            if times.count < DoseSchedule.maximumTimes {
                row {
                    Button { times.append(newTime()) } label: {
                        Label("Add another time", systemImage: "plus").font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("peptide.add-time")
                }
            }
        }
    }

    /// People often set up the plan before the first day, so the start can be ahead.
    private var startRange: ClosedRange<Date> {
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        let first = calendar.date(byAdding: .year, value: -10, to: today) ?? today
        let last = calendar.date(byAdding: .year, value: 1, to: today) ?? today
        return min(first, startDate)...max(last, startDate)
    }

    /// Says back what the form means, so an interval or a later start is never a guess.
    private var preview: String? {
        if kind == .unscheduled { return "Log it whenever you like. Nothing will be marked as due." }
        guard schedule.isValid, !isPaused else { return kind == .weekdays && weekdays.isEmpty ? "Choose at least one day." : nil }
        var anchor = startKey
        if let editing, kind == .interval, editing.startKey == startKey,
           editing.schedule.kind != .interval || editing.schedule.intervalDays != intervalDays,
           let day = DayIdentity.key(for: effectiveDate), day >= startKey {
            // Saving counts a changed interval from the day the change applies.
            anchor = day
        }
        let draft = TrackedPeptide(name: name, schedule: schedule, startKey: anchor, plannedBreaks: editing?.plannedBreaks)
        guard let next = ProtocolSchedule.nextDose(after: max(store.referenceDate, .now), peptides: [draft], logs: []) else {
            return startKey > store.todayKey ? "First dose on \(DayIdentity.formatted(key: startKey, rawDate: startDate))" : nil
        }
        return "Next dose: \(ProtocolSchedule.phrase(next, today: store.todayKey))"
    }

    // MARK: More

    private var moreDetails: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(reduceMotion ? nil : DaybookMotion.out(0.2)) { showsMoreDetails.toggle() } } label: {
                HStack {
                    Text("Note and batch expiry").font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Spacer()
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted)
                        .rotationEffect(.degrees(showsMoreDetails ? 180 : 0))
                }
                .frame(minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityValue(showsMoreDetails ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("peptide.more-details")
            if showsMoreDetails {
                TextField("Anything to remember about this peptide", text: $note, axis: .vertical)
                    .lineLimit(2...5).focused($focused, equals: .note)
                    .padding(14)
                    .background(Daybook.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityIdentifier("peptide.note")
                if note.count > TrackedPeptide.noteLimit - 40 {
                    Text("\(note.count)/\(TrackedPeptide.noteLimit)").font(.caption).monospacedDigit()
                        .foregroundStyle(note.count > TrackedPeptide.noteLimit ? .red : Daybook.muted)
                }
                Toggle(isOn: $tracksBatchExpiry) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Batch expiry").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        Text("The date printed on your vial").font(.footnote).foregroundStyle(Daybook.muted)
                    }
                }
                .tint(Daybook.action).frame(minHeight: 56)
                .accessibilityIdentifier("peptide.batch.toggle")
                if tracksBatchExpiry {
                    row {
                        Text("Expires").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                        Spacer(minLength: 8)
                        DatePicker("Expires", selection: $batchExpiryDate, displayedComponents: .date)
                            .labelsHidden().accessibilityIdentifier("peptide.batch.expiry")
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.bottom, showsMoreDetails ? 12 : 0)
        .daybookCard()
    }

    private var endings: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: $isPaused) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pause peptide").font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
                    Text("Keeps the history. Nothing is due while paused.").font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .tint(Daybook.action).padding(.vertical, 10).frame(minHeight: 56)
            .accessibilityIdentifier("peptide.pause")
            row {
                Button(role: .destructive) { confirmRemove = true } label: {
                    Text("Remove from protocol").font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .accessibilityIdentifier("peptide.remove")
                .confirmationDialog("Remove \(name.isEmpty ? "this peptide" : name) from your protocol?", isPresented: $confirmRemove, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) {
                        if let editing, store.removePeptide(editing.id) {
                            store.showToast("Removed from protocol")
                            dismiss()
                        }
                    }
                } message: { Text("Its dose history is removed too. Export a backup first if you want to keep it.") }
            }
        }
        .padding(.horizontal, 16).daybookCard()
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
        peptide.color = pickedColor ?? freeColor
        if store.savePeptide(peptide, effectiveFrom: DayIdentity.key(for: effectiveDate)) {
            saveFeedback += 1
            store.showToast(editing == nil ? "\(trimmed) added" : "Saved")
            dismiss()
        }
    }
}
