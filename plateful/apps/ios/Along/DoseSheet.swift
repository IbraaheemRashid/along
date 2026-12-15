import SwiftUI

/// Log or edit one dose: what was taken, when, where and how it felt.
struct DoseSheet: View {
    enum Mode: Identifiable {
        case slot(DoseSlot)
        case extra(dayKey: String)
        var id: String {
            switch self {
            case .slot(let slot): slot.id
            case .extra(let day): "extra|\(day)"
            }
        }
    }

    var mode: Mode
    @Environment(JournalStore.self) private var store
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var peptideID: UUID?
    @State private var vialID: UUID?
    @State private var status: DoseLog.Status = .taken
    @State private var takenAt = Date.now
    @State private var amountText = ""
    @State private var unit: DoseUnit = .mg
    @State private var site: InjectionSite?
    @State private var spot: InjectionSpot?
    @State private var showSitePicker = false
    @State private var note = ""
    @State private var confirmDelete = false
    @State private var saveFeedback = 0
    @State private var showNote = false
    @State private var focusNoteOnAppear = false
    @State private var baseline: Draft?
    @FocusState private var focused: Bool

    /// What the sheet opened with, to tell whether a swipe would lose edits.
    private struct Draft: Equatable {
        var peptideID: UUID?
        var vialID: UUID?
        var status: DoseLog.Status
        var takenAt: Date
        var amountText: String
        var unit: DoseUnit
        var site: InjectionSite?
        var spot: InjectionSpot?
        var note: String
    }
    private var draft: Draft {
        Draft(peptideID: peptideID, vialID: vialID, status: status, takenAt: takenAt, amountText: amountText, unit: unit, site: site, spot: spot, note: note)
    }
    private var hasUnsavedChanges: Bool { baseline.map { $0 != draft } ?? false }

    private var existing: DoseLog? {
        if case .slot(let slot) = mode, let log = slot.log { return store.journal.protocolLogs.first { $0.id == log.id } ?? log }
        return nil
    }
    private var slot: DoseSlot? { if case .slot(let slot) = mode { return slot }; return nil }
    private var isExtraMode: Bool { slot == nil || slot?.isExtra == true }
    private var peptide: TrackedPeptide? { peptideID.flatMap(store.peptide) }
    private var priorSites: [DoseLog] {
        guard let peptideID else { return [] }
        let excluded = existing?.id
        return store.journal.protocolLogs.filter {
            $0.peptideID == peptideID && $0.id != excluded && $0.status == .taken
                && ($0.site != nil || $0.spot != nil) && $0.takenAt < takenAt
        }
    }
    private var lastSiteLog: DoseLog? { priorSites.max { $0.takenAt < $1.takenAt } }
    private var spotHeat: SpotHeat {
        guard let peptideID else { return SpotHeat() }
        return ProtocolSchedule.spotHeat(logs: priorSites, peptideID: peptideID)
    }
    private var amount: Double? {
        let trimmed = amountText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return trimmed.isEmpty ? nil : Double(trimmed)
    }
    private var amountIsValid: Bool {
        amountText.trimmingCharacters(in: .whitespaces).isEmpty || (amount.map { $0.isFinite && $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false)
    }
    private var canSave: Bool { peptide != nil && amountIsValid && note.count <= DoseLog.noteLimit }

    private var modeEyebrow: String {
        if existing != nil { return "Edit saved entry" }
        if isExtraMode { return "Log an extra dose" }
        return "Log a dose"
    }

    private var primaryTitle: String {
        if existing != nil { return "Save changes" }
        return status == .taken ? "Log dose" : "Mark as skipped"
    }

    private var primarySymbol: String {
        if existing != nil { return "checkmark" }
        return status == .taken ? "checkmark" : "forward"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(Daybook.edge)
                .frame(height: 0.6)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if existing != nil { editScopeBanner }
                    if slot == nil { peptideCard }
                    if slot?.isExtra == false { statusChoice }
                    if status == .taken {
                        vialPicker
                        amountAndTimeCard
                        siteCard
                    }
                    noteSection
                    if existing != nil {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "trash")
                                    .font(.subheadline.weight(.semibold))
                                Text("Delete this record")
                                    .font(.system(.body, weight: .medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Daybook.edge, lineWidth: 0.6))
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("dose.delete")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .animation(reduceMotion ? nil : DaybookMotion.out(0.18), value: status)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 0) {
                Rectangle()
                    .fill(Daybook.edge)
                    .frame(height: 0.6)
                SetupPrimaryButton(
                    title: primaryTitle,
                    symbol: primarySymbol,
                    enabled: canSave,
                    identifier: "dose.save",
                    action: save
                )
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 12)
            }
            .background(Daybook.paper)
        }
        .alongKeyboardDismiss()
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .sensoryFeedback(.success, trigger: saveFeedback)
        .sensoryFeedback(.warning, trigger: confirmDelete) { _, presented in presented }
        .onAppear(perform: prefill)
        .onChange(of: entryDay) { _, day in
            guard let peptide, let vialID, existing?.dayKey != day,
                  !store.journal.linkableVials(for: peptide, on: day).contains(where: { $0.id == vialID }) else { return }
            self.vialID = nil
        }
        .fullScreenCover(isPresented: $showSitePicker) {
            InjectionSitePicker(
                peptideName: peptide?.name ?? "Dose",
                heat: spotHeat,
                lastSpot: lastSiteLog?.spot,
                initial: spot,
                onFinish: { choice in
                    spot = choice
                    if choice == nil { site = nil }
                    showSitePicker = false
                },
                onCancel: { showSitePicker = false }
            )
        }
        .confirmationDialog("Delete this dose record?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let existing, store.removeDose(existing.id) { dismiss() } }
        } message: { Text("This removes it from your history. It can’t be undone.") }
    }

    private var header: some View {
        VStack(spacing: 0) {
            DaybookSheetHeader(title: modeEyebrow, cancelIdentifier: "dose.close") { dismiss() }
            HStack(alignment: .center, spacing: 12) {
                if let peptide {
                    PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 40)
                } else {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .frame(width: 40, height: 40)
                        .background(Daybook.sage, in: Circle())
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(peptide?.name ?? (isExtraMode ? "Choose a peptide" : "Log a dose"))
                        .font(.system(.title3, weight: .bold))
                        .tracking(-0.2)
                        .foregroundStyle(Daybook.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }

    private var subtitle: String {
        switch mode {
        case .extra(let dayKey):
            let day = DayIdentity.formatted(key: dayKey, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
            return "Unscheduled · \(day)"
        case .slot(let slot):
            let day = DayIdentity.formatted(key: slot.dayKey, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
            if let time = slot.time { return "Scheduled \(day), \(time.text)" }
            return "Extra dose · \(day)"
        }
    }

    /// Distinguishes editing a saved history record from modifying recurring future schedules.
    private var editScopeBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.ink)
                .accessibilityHidden(true)
            Text("Changes this entry only, not your schedule.")
                .font(.caption)
                .foregroundStyle(Daybook.ink.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.sage, raised: false, radius: 16)
    }

    private func cardLabel(_ text: String, trailing: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.ink)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
            }
        }
    }

    private var peptideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardLabel("Peptide")
            SetupFlowLayout {
                ForEach(store.journal.protocolPeptides) { item in
                    SetupChip(title: item.name, selected: peptideID == item.id, dot: item.displayColor.color, identifier: "dose.peptide.\(item.name)") {
                        if peptideID != item.id { vialID = nil }
                        peptideID = item.id
                        amountText = item.amount.map(Self.format) ?? ""
                        unit = item.unit
                        site = nil
                        spot = nil
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }

    private var statusChoice: some View {
        AlongChoice(
            options: [
                (value: DoseLog.Status.taken, title: "Taken", identifier: "dose.status.taken"),
                (value: .skipped, title: "Skipped", identifier: "dose.status.skipped"),
            ],
            selection: $status
        )
    }

    private var amountAndTimeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                cardLabel("Amount", trailing: peptide?.amount == nil ? "Optional" : nil)
                let amountLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(spacing: 10))
                amountLayout {
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .font(.system(size: 22, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Daybook.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 54)
                        .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(amountIsValid ? Daybook.edge : Color.red.opacity(0.65), lineWidth: amountIsValid ? 0.8 : 1.5)
                        )
                        .accessibilityIdentifier("dose.amount")
                    Menu {
                        Picker("Unit", selection: $unit) { ForEach(DoseUnit.allCases) { Text($0.title).tag($0) } }
                    } label: {
                        HStack(spacing: 5) {
                            Text(unit.title)
                                .font(.system(.body, weight: .semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Daybook.muted)
                        }
                        .foregroundStyle(Daybook.ink)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 54, alignment: .leading)
                        .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Daybook.edge, lineWidth: 0.8)
                        )
                    }
                    .accessibilityIdentifier("dose.unit")
                }
                Text(existing != nil || entryDay != store.todayKey ? "Enter only what you recorded for this dose." : peptide?.amount == nil ? "Along never suggests a dose." : "From your protocol. Change it if this dose differed.")
                    .font(.caption)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Rectangle()
                .fill(Daybook.edge)
                .frame(height: 0.6)

            let timeLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            timeLayout {
                Text("Time taken")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 8)
                }
                if let scheduledSlot = slot, !scheduledSlot.isExtra {
                    let range = scheduledTimeRange(for: scheduledSlot.dayKey)
                    DatePicker(
                        "Time taken",
                        selection: anchoredTakenAtBinding(for: scheduledSlot.dayKey, range: range),
                        in: range,
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .tint(Daybook.cobalt)
                    .accessibilityIdentifier("dose.time")
                } else {
                    DatePicker("Time taken", selection: $takenAt, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .tint(Daybook.cobalt)
                        .accessibilityIdentifier("dose.time")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }

    private var entryDay: String {
        if let slot, !slot.isExtra { return slot.dayKey }
        return DayIdentity.key(for: takenAt) ?? store.todayKey
    }

    @ViewBuilder private var vialPicker: some View {
        if let peptide {
            let choices = store.journal.linkableVials(for: peptide, on: entryDay)
            let linked = vialID.flatMap(store.vial)
            if !choices.isEmpty || linked != nil {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Which vial?")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.ink)
                        Spacer(minLength: 4)
                        Text("Amounts stay as you entered them")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                    }
                    SetupFlowLayout(spacing: 8) {
                        vialChip(title: "Skip", detail: nil, selected: vialID == nil, identifier: "dose.vial.none") {
                            vialID = nil
                        }
                        if let linked, !choices.contains(where: { $0.id == linked.id }) {
                            vialChip(title: linked.chipTitle, detail: "Saved link", selected: vialID == linked.id,
                                     identifier: "dose.vial.\(linked.id.uuidString)") {
                                vialID = linked.id
                            }
                        }
                        ForEach(choices) { vial in
                            vialChip(title: vial.chipTitle,
                                     detail: vial.state == .finished ? "Used up" : (vial.state == .unmixed ? "Still sealed" : nil),
                                     selected: vialID == vial.id,
                                     identifier: "dose.vial.\(vial.id.uuidString)") {
                                vialID = vial.id
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
                .accessibilityIdentifier("dose.vial")
                .onAppear {
                    if vialID == nil, existing == nil, choices.count == 1 {
                        vialID = choices[0].id
                    }
                }
            }
        }
    }

    private func vialChip(title: String, detail: String?, selected: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? Daybook.onCobalt : Daybook.ink)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(selected ? Daybook.onCobalt.opacity(0.8) : Daybook.muted)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(minHeight: 44, alignment: .leading)
            .background(selected ? Daybook.cobalt : Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Daybook.edge, lineWidth: selected ? 0 : 0.8))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var siteCard: some View {
        let hasChoice = spot != nil || site != nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Injection site")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                Spacer(minLength: 4)
                if let last = lastSiteLog?.spot?.shortTitle ?? lastSiteLog?.site?.shortTitle {
                    Text("Last: \(last)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Daybook.ink.opacity(0.8))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Daybook.sage, in: Capsule())
                }
            }
            Button { showSitePicker = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: hasChoice ? "mappin.and.ellipse" : "figure.stand")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(hasChoice ? Daybook.cobalt : Daybook.ink)
                        .frame(width: 40, height: 40)
                        .background(hasChoice ? Daybook.cobalt.opacity(0.12) : Daybook.surface, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spot?.title ?? site?.title ?? "Choose on the body")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Daybook.ink)
                        Text(hasChoice ? "Tap to change" : "Optional · Along never picks a site")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Daybook.muted)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Daybook.ink)
                .padding(12)
                .frame(minHeight: 56)
                .background(hasChoice ? Daybook.sage : Daybook.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Daybook.edge, lineWidth: 0.8)
                )
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityValue(spot?.title ?? site?.title ?? "None")
            .accessibilityIdentifier("dose.site.choose")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }

    @ViewBuilder private var noteSection: some View {
        if showNote {
            noteCard
        } else {
            // Shares the field's identifier: this is the note control while folded.
            Button {
                focusNoteOnAppear = true
                showNote = true
            } label: {
                Label("Add note", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("dose.note")
        }
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            cardLabel("Note", trailing: note.count > DoseLog.noteLimit - 50 ? nil : "Optional")
            TextField("How are you feeling? Anything worth remembering?", text: $note, axis: .vertical)
                .lineLimit(3...6)
                .focused($focused)
                .padding(14)
                .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(note.count > DoseLog.noteLimit ? Color.red.opacity(0.65) : Daybook.edge, lineWidth: 0.8)
                )
                .accessibilityIdentifier("dose.note")
                .onAppear {
                    guard focusNoteOnAppear else { return }
                    focusNoteOnAppear = false
                    focused = true
                }
            if note.count > DoseLog.noteLimit - 50 {
                Text("\(note.count)/\(DoseLog.noteLimit)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(note.count > DoseLog.noteLimit ? .red : Daybook.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(fill: Daybook.surface, raised: false, radius: 20)
    }

    private static func format(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...3)).grouping(.never)) }

    private func scheduledTimeRange(for dayKey: String) -> ClosedRange<Date> {
        let calendar = Calendar.current
        let anchor = DayIdentity.date(for: dayKey) ?? .now
        let startOfDay = calendar.startOfDay(for: anchor)
        let endOfDay = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: startOfDay) ?? anchor
        if dayKey == store.todayKey {
            let upper = max(startOfDay, min(endOfDay, .now))
            return startOfDay...upper
        }
        return startOfDay...endOfDay
    }

    private func anchoredTakenAtBinding(for dayKey: String, range: ClosedRange<Date>) -> Binding<Date> {
        Binding(
            get: { min(max(takenAt, range.lowerBound), range.upperBound) },
            set: { picked in
                let calendar = Calendar.current
                let parts = calendar.dateComponents([.hour, .minute], from: picked)
                let anchor = DayIdentity.date(for: dayKey) ?? picked
                let combined = calendar.date(bySettingHour: parts.hour ?? 8, minute: parts.minute ?? 0, second: 0, of: anchor) ?? anchor
                takenAt = min(max(combined, range.lowerBound), range.upperBound)
            }
        )
    }

    private func prefill() {
        guard baseline == nil else { return }
        defer {
            showNote = !note.isEmpty
            baseline = draft
        }
        switch mode {
        case .slot(let slot):
            peptideID = slot.peptide.id
            if let log = existing {
                vialID = log.vialID
                status = log.status; takenAt = log.takenAt; site = log.site; spot = log.spot; note = log.note
                amountText = log.amount.map(Self.format) ?? ""; unit = log.unit
            } else {
                // Schedule revisions carry no historical amount.
                amountText = slot.dayKey == store.todayKey ? slot.peptide.amount.map(Self.format) ?? "" : ""
                unit = slot.peptide.unit
                let scheduled = slot.time?.date(on: slot.dayKey) ?? .now
                takenAt = slot.dayKey == store.todayKey ? .now : min(scheduled, .now)
            }
        case .extra(let day):
            let choices = store.journal.protocolPeptides
            let onlyPeptide = choices.count == 1 ? choices.first : nil
            peptideID = onlyPeptide?.id
            amountText = day == store.todayKey ? onlyPeptide?.amount.map(Self.format) ?? "" : ""
            unit = onlyPeptide?.unit ?? .mg
            takenAt = day == store.todayKey ? .now : min(DayIdentity.date(for: day) ?? .now, .now)
        }
    }

    private func save() {
        guard let peptideID else { return }
        let dayKey = entryDay
        var log = existing ?? DoseLog(peptideID: peptideID, dayKey: dayKey, scheduledTime: slot?.time, takenAt: takenAt)
        log.peptideID = peptideID
        log.dayKey = dayKey
        log.status = status
        let clampedTakenAt: Date
        if let slot, !slot.isExtra {
            let range = scheduledTimeRange(for: slot.dayKey)
            let calendar = Calendar.current
            let parts = calendar.dateComponents([.hour, .minute], from: takenAt)
            let anchor = DayIdentity.date(for: slot.dayKey) ?? takenAt
            let combined = calendar.date(bySettingHour: parts.hour ?? 8, minute: parts.minute ?? 0, second: 0, of: anchor) ?? anchor
            clampedTakenAt = min(max(combined, range.lowerBound), range.upperBound)
        } else {
            clampedTakenAt = min(takenAt, .now)
        }
        log.takenAt = clampedTakenAt
        log.amount = status == .taken ? amount : nil
        log.unit = unit
        log.spot = status == .taken ? spot : nil
        log.site = status == .taken ? (spot?.legacySite ?? site) : nil
        log.vialID = status == .taken ? vialID : nil
        log.note = note
        let firstTakenDose = status == .taken && !store.journal.protocolLogs.contains { $0.status == .taken }
        if store.saveDose(log) {
            saveFeedback += 1
            if firstTakenDose { analytics.track(.firstLog) }
            store.showToast(status == .taken ? "\(peptide?.name ?? "Dose") logged" : "Marked as skipped")
            dismiss()
        }
    }
}
