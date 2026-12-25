import SwiftUI

/// Log or edit one dose: what was taken, when, where and how it felt.
struct DoseSheet: View {
    enum Mode: Identifiable {
        case slot(DoseSlot)
        case extra(dayKey: String, peptideID: UUID? = nil)
        var id: String {
            switch self {
            case .slot(let slot): slot.id
            case .extra(let day, let peptide): "extra|\(day)|\(peptide?.uuidString ?? "")"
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
    @FocusState private var focus: Field?
    @ScaledMetric(relativeTo: .footnote) private var tileWidth: CGFloat = 108
    private enum Field { case amount, note }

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

    private var title: String {
        if existing != nil { return "Edit entry" }
        return isExtraMode ? "Extra dose" : "Log a dose"
    }
    private var primaryTitle: String {
        if peptide == nil { return "Choose a peptide" }
        if !amountIsValid { return "Check the amount" }
        if existing != nil { return "Save changes" }
        return status == .taken ? "Log dose" : "Mark as skipped"
    }
    private var entryDay: String {
        if let slot, !slot.isExtra { return slot.dayKey }
        return DayIdentity.key(for: takenAt) ?? store.todayKey
    }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: title, closeID: "dose.close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if slot == nil && store.journal.protocolPeptides.count > 1 { peptideChoice }
                    if let peptide { identity(peptide) }
                    if slot?.isExtra == false {
                        AlongChoice(options: [
                            (value: DoseLog.Status.taken, title: "Taken", identifier: "dose.status.taken"),
                            (value: .skipped, title: "Skipped", identifier: "dose.status.skipped"),
                        ], selection: $status)
                    }
                    if status == .taken {
                        amountCard
                        detailsCard
                        vialPicker
                    } else {
                        Text("It stays in your history as skipped, without an amount.")
                            .font(.subheadline).foregroundStyle(Daybook.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    noteSection
                    if existing != nil {
                        VStack(spacing: 10) {
                            Button("Delete this record", role: .destructive) { confirmDelete = true }
                                .font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                                .accessibilityIdentifier("dose.delete")
                                .confirmationDialog("Delete this dose record?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                    Button("Delete", role: .destructive) { if let existing, store.removeDose(existing.id) { dismiss() } }
                                } message: { Text("This removes it from your history. It can’t be undone.") }
                            Text("Changes here never affect your schedule.").font(.footnote).foregroundStyle(Daybook.muted)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
                .animation(reduceMotion ? nil : DaybookMotion.out(0.18), value: status)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SetupPrimaryButton(title: primaryTitle, symbol: status == .taken ? "checkmark" : nil, enabled: canSave,
                                   identifier: "dose.save", action: save)
                    .alongActionBar()
            }
        }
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
                peptideColor: peptide?.displayColor,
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
    }

    // MARK: Which dose

    private var peptideChoice: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Which peptide?")
            SetupFlowLayout(spacing: 8) {
                ForEach(store.journal.protocolPeptides) { item in
                    AlongChip(title: item.name, selected: peptideID == item.id, dot: item.displayColor, identifier: "dose.peptide.\(item.name)") {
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
    }

    private func identity(_ peptide: TrackedPeptide) -> some View {
        HStack(spacing: 14) {
            PeptideBadge(name: peptide.name, color: peptide.displayColor, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(peptide.name).font(.title2.weight(.bold)).tracking(-0.3).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var subtitle: String {
        func day(_ key: String) -> String {
            key == store.todayKey ? "today" : DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        switch mode {
        case .extra(let key, _):
            return "Outside your schedule, \(day(key))"
        case .slot(let slot):
            guard let time = slot.time else { return "Extra dose, \(day(slot.dayKey))" }
            return "Scheduled \(day(slot.dayKey)) at \(time.text)"
        }
    }

    // MARK: Amount, time and site

    private var amountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Amount", trailing: peptide?.amount == nil ? "Optional" : nil)
            VStack(alignment: .leading, spacing: 6) {
                AmountRow(placeholder: "Amount", text: $amountText, unit: $unit, isValid: amountIsValid, fieldID: "dose.amount", unitID: "dose.unit")
                    .focused($focus, equals: .amount)
                Text(amountHint).font(.footnote).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).daybookCard()
        }
    }

    private var amountHint: String {
        if existing != nil || entryDay != store.todayKey { return "Enter only what you recorded for this dose." }
        return peptide?.amount == nil ? "Enter what you took. Along never suggests a dose." : "Your usual amount. Change it if this dose was different."
    }

    private var detailsCard: some View {
        let hasSite = spot != nil || site != nil
        let last = lastSiteLog?.spot?.shortTitle ?? lastSiteLog?.site?.shortTitle
        return VStack(spacing: 0) {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                detailLabel("Time", symbol: "clock.fill")
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                timePicker.labelsHidden().tint(Daybook.cobalt).accessibilityIdentifier("dose.time")
            }
            .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            Divider().overlay(Daybook.edge)
            Button { showSitePicker = true } label: {
                layout {
                    detailLabel("Site", symbol: "figure.stand")
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                        Text(spot?.shortTitle ?? site?.title ?? "Choose on the body")
                            .font(.body.weight(.semibold)).foregroundStyle(hasSite ? Daybook.ink : Daybook.cobalt)
                        if let last, !hasSite { Text("Last: \(last)").font(.footnote).foregroundStyle(Daybook.muted) }
                    }
                    .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Injection site")
            .accessibilityValue(spot?.title ?? site?.title ?? "None")
            .accessibilityHint(last.map { "Last site: \($0)" } ?? "Optional")
            .accessibilityIdentifier("dose.site.choose")
        }
        .padding(.horizontal, 16).daybookCard()
    }

    private func detailLabel(_ title: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                .iconFrame(34).background(Daybook.tint, in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
        }
    }

    @ViewBuilder private var timePicker: some View {
        if let slot, !slot.isExtra {
            let range = scheduledTimeRange(for: slot.dayKey)
            DatePicker("Time taken", selection: anchoredTakenAtBinding(for: slot.dayKey, range: range), in: range, displayedComponents: .hourAndMinute)
        } else {
            DatePicker("Time taken", selection: $takenAt, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
        }
    }

    // MARK: Vial

    @ViewBuilder private var vialPicker: some View {
        if let peptide {
            let choices = store.journal.linkableVials(for: peptide, on: entryDay)
            let linked = vialID.flatMap(store.vial)
            // A saved link stays visible even if that vial can't be chosen for this day any more.
            let stacks = VialStack.group(choices + [linked].compactMap { $0 }.filter { saved in !choices.contains { $0.id == saved.id } })
            if !stacks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    AppSectionTitle(title: "From which vial?", trailing: "Optional")
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(stacks) { stack in
                                let selected = stack.vials.contains { $0.id == vialID }
                                Button { if !selected { vialID = stack.vial.id } } label: { VialTile(vial: stack.vial, count: stack.count, selected: selected) }
                                    .buttonStyle(SetupPressStyle())
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                    .accessibilityIdentifier("dose.vial.\(stack.vial.id.uuidString)")
                            }
                            Button { vialID = nil } label: { noVialTile }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityAddTraits(vialID == nil ? .isSelected : [])
                                .accessibilityIdentifier("dose.vial.none")
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden).scrollClipDisabled()
                    .padding(.horizontal, -20)
                    .sensoryFeedback(.selection, trigger: vialID)
                    Text("A link for your records. The amount left in Vault stays as you entered it.")
                        .font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 4)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dose.vial")
                .onAppear {
                    if vialID == nil, existing == nil { vialID = store.journal.obviousVial(for: peptide, on: entryDay)?.id }
                }
            }
        }
    }

    private var noVialTile: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 8) {
            Image(systemName: "circle.slash").font(.title2.weight(.medium)).foregroundStyle(Daybook.muted).frame(height: 76)
            Text("Not linked").font(.footnote.weight(.bold)).foregroundStyle(Daybook.ink).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 10).padding(.vertical, 14)
        .frame(width: min(max(tileWidth, 108), 200)).frame(minHeight: 152, alignment: .top)
        .background(Daybook.surface.opacity(0.55), in: shape)
        .overlay(shape.strokeBorder(vialID == nil ? Daybook.action : Daybook.edge, lineWidth: vialID == nil ? 2.5 : 0.8))
        .contentShape(shape)
    }

    // MARK: Note

    @ViewBuilder private var noteSection: some View {
        if showNote {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Note", trailing: note.count > DoseLog.noteLimit - 50 ? "\(note.count)/\(DoseLog.noteLimit)" : nil)
                TextField("Anything worth remembering?", text: $note, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focus, equals: .note)
                    .padding(16)
                    .daybookCard(raised: false)
                    .overlay {
                        if note.count > DoseLog.noteLimit {
                            RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous).strokeBorder(Color.red.opacity(0.65), lineWidth: 1.5)
                        }
                    }
                    .accessibilityIdentifier("dose.note")
                    .onAppear {
                        guard focusNoteOnAppear else { return }
                        focusNoteOnAppear = false
                        focus = .note
                    }
            }
        } else {
            // Shares the field's identifier: this is the note control while folded.
            Button {
                focusNoteOnAppear = true
                showNote = true
            } label: {
                Label("Add a note", systemImage: "square.and.pencil")
                    .font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Daybook.tint, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("dose.note")
        }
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
        case .extra(let day, let chosen):
            let choices = store.journal.protocolPeptides
            let onlyPeptide = choices.first { $0.id == chosen } ?? (choices.count == 1 ? choices.first : nil)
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
