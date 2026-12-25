import SwiftUI

/// Puts new vials or bottles on the shelf. The picture at the top fills as the
/// person chooses, so a wrong peptide or count is obvious before saving.
struct VaultAddSheet: View {
    enum Kind: Hashable { case vials, bacWater }
    var initialKind: Kind = .vials
    var onSaved: (Kind) -> Void = { _ in }
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var kind: Kind?
    @State private var peptideName: String?
    @State private var count = 1
    @State private var amountText = ""
    @State private var unit: DoseUnit = .mg
    @State private var prefillAmount = ""
    @State private var prefillUnit: DoseUnit = .mg
    @State private var addedOn = Date.now
    @State private var note = ""
    @State private var sizeText = ""
    @State private var details = VaultDetails()
    @State private var showsMore = false
    @State private var showLibrary = false
    @State private var saveFeedback = 0

    private var current: Kind { kind ?? initialKind }
    private var isVials: Bool { current == .vials }
    private var noun: String { isVials ? (count == 1 ? "vial" : "vials") : (count == 1 ? "bottle" : "bottles") }

    /// Tracked peptides, then any others already in the Vault, then a one-off choice.
    private var choices: [String] {
        var names: [String] = []
        for name in store.journal.protocolPeptides.map(\.name) + store.journal.vault.map(\.peptideName).sorted() + [peptideName].compactMap({ $0 })
        where !names.contains(where: { isSame($0, name) }) { names.append(name) }
        return names
    }
    private var hasUnsavedChanges: Bool {
        details != VaultDetails() || count != 1 || !note.isEmpty || !sizeText.isEmpty || amountText != prefillAmount || unit != prefillUnit
    }
    private var ready: Bool {
        guard details.isValid, note.count <= VaultLimits.noteLimit else { return false }
        if isVials { return peptideName != nil && (Vault.parse(amountText).map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false) }
        return Vault.parse(sizeText).map(Vault.validML) ?? false
    }
    /// Named on the button until it's filled in, so a grey button always says why.
    private var missing: String? {
        if !isVials { return (Vault.parse(sizeText) ?? 0) > 0 ? nil : "Enter the bottle size" }
        if peptideName == nil { return "Choose a peptide" }
        return (Vault.parse(amountText) ?? 0) > 0 ? nil : "Enter the label amount"
    }

    var body: some View {
        VaultSheetFrame(title: "Add to Vault", action: missing ?? "Add \(count) \(noun)", actionID: "vault.add.save", enabled: ready, cancel: { dismiss() }, save: save) {
            AppSegmentedPicker(options: [(Kind.vials, "Peptide vials", "vault.add.kind.vials"),
                                         (Kind.bacWater, "BAC water", "vault.add.kind.bac")],
                               selection: Binding(get: { current }, set: { kind = $0; count = 1 }))
            VStack(spacing: 10) {
                ShelfStage(count: count, isVials: isVials, name: peptideName, color: peptideName.map(color(for:)))
                summary
            }
            if isVials { peptidePicker }
            FormCard {
                if isVials {
                    FormLine(title: "Label amount", first: true) {
                        HStack(spacing: 6) {
                            FormNumberField(title: "Label amount", text: $amountText, identifier: "vault.add.amount")
                            FormUnitMenu(unit: $unit, identifier: "vault.add.unit")
                        }
                    }
                } else {
                    FormLine(title: "Bottle size", first: true) {
                        FormNumberField(title: "Bottle size", text: $sizeText, suffix: "ml", identifier: "vault.add.size")
                    }
                }
                FormLine(title: isVials ? "How many vials" : "How many bottles") {
                    FormCountStepper(value: $count, range: 1...VaultLimits.maximumBatch, noun: isVials ? "vials" : "bottles", identifier: "vault.add.count")
                }
                VaultLotLine(lot: $details.lot, isBottle: !isVials)
            }
            more
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .sheet(isPresented: $showLibrary) { VaultPeptideSearch { choose($0) } }
        .onAppear { if peptideName == nil, let first = store.journal.protocolPeptides.first { choose(first.name) } }
    }

    // MARK: Fields

    private var peptidePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            AppSectionTitle(title: "Peptide")
            SetupFlowLayout(spacing: 8) {
                ForEach(choices, id: \.self) { name in
                    AlongChip(title: name, selected: peptideName.map { isSame($0, name) } ?? false, dot: color(for: name),
                              identifier: "vault.add.peptide.\(name)") { choose(name) }
                }
                AlongChip(title: choices.isEmpty ? "Choose a peptide" : "Other", selected: false, symbol: "magnifyingglass",
                          identifier: "vault.add.peptide.other") { showLibrary = true }
            }
        }
    }

    @ViewBuilder private var summary: some View {
        if isVials, let peptideName {
            let existing = store.journal.vault.filter { $0.state == .unmixed && isSame($0.peptideName, peptideName) }.count
            Text(existing == 0 ? "\(count) new \(peptideName) \(noun)" : "\(existing) sealed \(peptideName) on the shelf, \(count) new")
                .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                .accessibilityIdentifier("vault.add.summary")
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : DaybookMotion.out(0.22)) { showsMore.toggle() }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("More details").font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                        Text("Source, storage, cost, date and note").font(.footnote).foregroundStyle(Daybook.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Daybook.cobalt)
                        .rotationEffect(.degrees(showsMore ? 180 : 0)).accessibilityHidden(true)
                }
                .padding(.horizontal, 4).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityValue(showsMore ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("vault.details")
            if showsMore {
                VaultDetailsFields(details: $details, showsLot: false)
                FormCard {
                    FormLine(title: "Added on", first: true) {
                        DatePicker("Date added", selection: $addedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                            .accessibilityIdentifier("vault.add.date")
                    }
                    FormTextLine(title: "Note", text: $note, identifier: "vault.add.note")
                }
            }
        }
    }

    // MARK: Choices

    private func isSame(_ one: String, _ other: String) -> Bool { one.caseInsensitiveCompare(other) == .orderedSame }

    /// Prefill from the person's own earlier vials of this peptide, if any.
    private func choose(_ name: String) {
        peptideName = name
        let last = store.journal.vault.last { isSame($0.peptideName, name) }
        prefillAmount = last?.labelNumber ?? ""
        prefillUnit = last?.labelUnit ?? .mg
        amountText = prefillAmount; unit = prefillUnit
    }

    private func color(for name: String) -> PeptideColor {
        store.journal.protocolPeptides.first { isSame($0.name, name) }?.displayColor
            ?? store.journal.vault.last { isSame($0.peptideName, name) }?.displayColor
            ?? .default(for: Peptide.category(for: name))
    }

    private func save() {
        let saved: Bool
        if isVials {
            guard let amount = Vault.parse(amountText), let peptideName else { return }
            saved = store.addVials(peptideName: peptideName, count: count, labelAmount: amount, unit: unit,
                                   addedKey: vaultDayKey(addedOn), note: note, details: details)
        } else {
            guard let size = Vault.parse(sizeText) else { return }
            saved = store.addBottles(count: count, sizeML: size, addedKey: vaultDayKey(addedOn), note: note, details: details)
        }
        guard saved else { return }
        saveFeedback += 1
        store.showToast("\(count) \(noun) on the shelf")
        onSaved(current)
        dismiss()
    }
}

/// The new items standing on a shelf, one drawing each up to five.
private struct ShelfStage: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var count: Int
    var isVials: Bool
    var name: String?
    var color: PeptideColor?

    var body: some View {
        let tint = isVials ? color?.cap ?? Daybook.muted : VaultArt.bacCap
        HStack(alignment: .bottom, spacing: isVials ? 8 : 2) {
            ForEach(0..<min(count, 5), id: \.self) { _ in
                Group {
                    if isVials { VialDrawing(fraction: nil, tint: tint, monogram: name.map(PeptideBadge.monogram(for:))) }
                    else { BacBottleDrawing(fraction: nil) }
                }
                .frame(height: 92)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 92)
        .padding(.top, 24).padding(.bottom, 13)
        .background { ShelfBackdrop(tint: isVials ? color?.color ?? Daybook.muted : VaultArt.bacCap).background(Daybook.surface) }
        .overlay(alignment: .topTrailing) {
            if count > 5 {
                Text("×\(count)").font(.footnote.weight(.heavy)).monospacedDigit().foregroundStyle(Daybook.onCobalt)
                    .padding(.horizontal, 9).padding(.vertical, 4).background(Daybook.action, in: Capsule()).padding(12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: count)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: name)
        .accessibilityHidden(true)
    }
}

// MARK: - Choose any peptide

/// The whole library plus a typed name, so the Vault never waits on a protocol.
private struct VaultPeptideSearch: View {
    var choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searching: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var matches: [Peptide] { trimmed.isEmpty ? Peptide.library : Peptide.matches(trimmed) }
    private var allowsTypedName: Bool {
        !trimmed.isEmpty && trimmed.count <= TrackedPeptide.nameLimit
            && !Peptide.library.contains { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Choose a peptide", closeID: "vault.peptide.cancel") { dismiss() }
            DaybookSearchField(placeholder: "Search or type a name", text: $query, identifier: "vault.peptide.search", focus: $searching)
                .padding(.horizontal, 20).padding(.vertical, 10)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if allowsTypedName {
                        row("Use “\(trimmed)”", detail: "Saved as you typed it", symbol: "plus", identifier: "vault.peptide.custom") { pick(trimmed) }
                    }
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, peptide in
                        if index > 0 || allowsTypedName { Divider().overlay(Daybook.edge) }
                        row(peptide.name, detail: Peptide.matchedAlias(for: peptide.name, query: trimmed).map { "Matches \($0)" } ?? peptide.category,
                            symbol: nil, identifier: "vault.peptide.\(peptide.name)") { pick(peptide.name) }
                    }
                }
                .padding(.horizontal, 16).daybookCard()
                .padding(.horizontal, 20).padding(.bottom, 24)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .alongSheet(detents: [.large])
    }

    private func row(_ title: String, detail: String, symbol: String?, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AdaptiveRow {
                if let symbol {
                    Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(Daybook.cobalt).iconFrame(34).background(Daybook.tint, in: Circle())
                } else {
                    PeptideBadge(name: title, color: .default(for: Peptide.category(for: title)), size: 34)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(detail).font(.footnote).foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }

    private func pick(_ name: String) {
        choose(name)
        dismiss()
    }
}
