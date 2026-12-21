import SwiftUI

enum VaultAmountTarget: Hashable {
    case vial(UUID), bottle(UUID)
    var id: String {
        switch self { case .vial(let id): "vial.\(id)"; case .bottle(let id): "bottle.\(id)" }
    }
}

// MARK: - Shared pieces

private struct VaultSheetHeader: View {
    var title: String
    var cancel: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(.headline).foregroundStyle(SetupTheme.ink).lineLimit(1).padding(.horizontal, 96)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel", action: cancel)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                    .padding(.horizontal, 16).frame(minHeight: 36)
                    .background(SetupTheme.tile, in: Capsule())
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("vault.sheet.cancel")
                Spacer()
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
    }
}

/// A grey form row: label on the left, control on the right. Stacks at
/// accessibility text sizes so nothing truncates.
private struct VaultRow<Control: View>: View {
    var title: String
    @ViewBuilder var control: Control
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { label; control }
            } else {
                HStack(spacing: 12) { label; Spacer(minLength: 8); control }
            }
        }
        .padding(.horizontal, 18).frame(minHeight: 56)
        .padding(.vertical, typeSize.isAccessibilitySize ? 10 : 0)
        .daybookCard(radius: 18)
    }
    private var label: some View {
        Text(title).font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
    }
}

/// "− 3 +" for whole counts.
private struct VaultCountStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var noun: String
    var identifier: String
    var body: some View {
        HStack(spacing: 8) {
            Button { value = max(range.lowerBound, value - 1) } label: {
                Label("Fewer \(noun)", systemImage: "minus")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(value <= range.lowerBound)
            .accessibilityIdentifier("\(identifier).minus")
            Text("\(value)").font(.title3.bold()).monospacedDigit().frame(minWidth: 28)
                .accessibilityIdentifier("\(identifier).value")
            Button { value = min(range.upperBound, value + 1) } label: {
                Label("More \(noun)", systemImage: "plus")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(value >= range.upperBound)
            .accessibilityIdentifier("\(identifier).plus")
        }
        .font(.body.bold()).foregroundStyle(SetupTheme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(value)")
    }
}

/// A decimal field that keeps what the person typed, comma or point.
private struct VaultNumberField: View {
    var placeholder: String
    @Binding var text: String
    var suffix: String?
    var identifier: String
    var body: some View {
        HStack(spacing: 4) {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(SetupTheme.ink)
                .frame(minWidth: 60, maxWidth: 120)
                .accessibilityIdentifier(identifier)
            if let suffix { Text(suffix).font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.muted) }
        }
    }
}

private func dayKey(_ date: Date) -> String { DayIdentity.key(for: date) ?? "" }

/// Unit choice with a checkmark on the current one.
private struct VaultUnitMenu: View {
    @Binding var unit: DoseUnit
    var identifier: String
    var body: some View {
        Menu {
            Picker("Unit", selection: $unit) { ForEach(DoseUnit.allCases) { Text($0.title).tag($0) } }
        } label: {
            Text(unit.title).font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.muted)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Unit, \(unit.title)")
        .accessibilityIdentifier(identifier)
    }
}

/// A discard date is the person's own; Along never proposes a shelf life.
private struct VaultDiscardRows: View {
    @Binding var tracked: Bool
    @Binding var date: Date
    var earliest: Date
    var identifier: String
    @Environment(\.alongReducedMotion) private var reduceMotion
    var body: some View {
        VaultRow(title: "Track discard date") {
            Toggle("Track discard date", isOn: reduceMotion ? $tracked : $tracked.animation(DaybookMotion.out(0.2)))
                .labelsHidden()
                .tint(Daybook.cobalt)
                .accessibilityIdentifier("\(identifier).toggle")
        }
        if tracked {
            VaultRow(title: "Your discard date") {
                DatePicker("Your discard date", selection: $date, in: earliest..., displayedComponents: .date).labelsHidden()
            }
            Text("For a private alert on this date, turn on Vial discard dates in Profile → Reminders.")
                .font(.footnote).foregroundStyle(Daybook.muted)
        }
    }
}

private struct VaultDetailsFields: View {
    @Binding var details: VaultDetails
    @State var expanded = false
    @State private var amount: String?
    @State private var selectedCurrency: String?

    var body: some View {
        VStack(spacing: 10) {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Lot or batch").font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                        TextField("Printed on the vial", text: $details.lot)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityIdentifier("vault.details.lot")
                        Text("Two vials with the same name stay distinct when their lots differ.")
                            .font(.caption).foregroundStyle(Daybook.muted)
                    }
                    .padding(.vertical, 8)
                    field("Source", $details.source, id: "source")
                    field("Storage location", $details.location, id: "location")
                    field("COA reference", $details.certificate, id: "certificate")
                    priceField
                    Text("Certificate of analysis references are saved as text. Along doesn’t verify them.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
                }
            } label: {
                Label("More details", systemImage: "tag")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    .frame(minHeight: 44)
            }
            .tint(Daybook.cobalt)
            .padding(.horizontal, 18).padding(.vertical, 6)
            .daybookCard(radius: 18)
            .accessibilityIdentifier("vault.details")
            // A saved lot stays in view when editing.
            .onAppear { if !details.lot.isEmpty { expanded = true } }
        }
        if !details.isValid {
            Text(details.validPrice ? "Use up to \(VaultDetails.limit) characters on one line per field." : "Use a price from 0 to 999999.99 with up to two decimal places.")
                .font(.footnote).foregroundStyle(Daybook.ink)
        }
    }

    private var currency: String {
        if let code = selectedCurrency ?? details.currency { return code }
        if let code = Locale.current.currency?.identifier, Vault.currencies.contains(code) { return code }
        return "USD"
    }

    private var priceField: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            Text("Cost per item").font(.caption.weight(.medium)).foregroundStyle(Daybook.muted).padding(.top, 8)
            HStack {
                TextField("Cost per item", text: Binding(get: {
                    amount ?? details.priceMinor.map { (Decimal($0) / 100).formatted(.number.grouping(.never).precision(.fractionLength(2))) } ?? ""
                }, set: { text in
                    amount = text
                    details.priceMinor = text.isEmpty ? nil : (Vault.priceMinor(text) ?? -1)
                    details.currency = text.isEmpty ? nil : currency
                }), prompt: Text("Optional"))
                .keyboardType(.decimalPad).frame(minHeight: 44).foregroundStyle(Daybook.ink)
                .accessibilityLabel("Cost per item").accessibilityIdentifier("vault.details.price")
                Picker("Currency", selection: Binding(get: { currency }, set: { code in
                    selectedCurrency = code
                    if details.priceMinor != nil { details.currency = code }
                })) {
                    ForEach(Vault.currencies, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("vault.details.currency")
            }
        }
    }

    private func field(_ title: String, _ text: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Daybook.muted).padding(.top, 8)
            TextField(title, text: text, prompt: Text("Optional"))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .foregroundStyle(Daybook.ink).frame(minHeight: 44)
                .accessibilityLabel(title).accessibilityIdentifier("vault.details.\(id)")
        }
    }
}

private struct VaultNoteRow: View {
    @Binding var text: String
    var identifier: String
    var body: some View {
        VaultRow(title: "Note (optional)") {
            TextField("Add a note", text: $text).multilineTextAlignment(.trailing).foregroundStyle(SetupTheme.ink)
                .accessibilityIdentifier(identifier)
        }
    }
}

// MARK: - Update amount

/// Shared by vials and bottles. Shows exactly what the person enters and
/// never subtracts doses.
struct VaultAmountSheet: View {
    var target: VaultAmountTarget
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var text = ""
    @State private var askFinish = false
    @State private var saveFeedback = 0
    @State private var stepFeedback = 0
    @State private var loaded = false
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 64
    @ScaledMetric(relativeTo: .title) private var unitSize: CGFloat = 26

    private struct Info { var name: String; var total: Double; var last: Double; var lastDate: Date?; var tint: Color; var isVial: Bool }

    private var info: Info? {
        switch target {
        case .vial(let id):
            guard let vial = store.vial(id), let total = vial.bacWaterAddedML else { return nil }
            return Info(name: vial.peptideName, total: total, last: vial.remainingML ?? 0, lastDate: vial.remainingUpdatedAt, tint: vial.displayColor.color, isVial: true)
        case .bottle(let id):
            guard let bottle = store.bottle(id) else { return nil }
            return Info(name: "BAC water · \(Vault.ml(bottle.sizeML)) ml", total: bottle.sizeML, last: bottle.remainingML ?? 0, lastDate: bottle.remainingUpdatedAt, tint: VaultArt.bacLiquid, isVial: false)
        }
    }

    private var value: Double? { Vault.parse(text) }

    var body: some View {
        if let info {
            content(info)
        } else {
            VStack(spacing: 12) { Text("This item is no longer in Vials.").foregroundStyle(SetupTheme.muted); Button("Close") { dismiss() } }
                .padding(40)
                .appBackground()
                .presentationDragIndicator(.visible)
        }
    }

    private func content(_ info: Info) -> some View {
        let inRange = value.map { $0 >= 0 && $0 <= info.total } ?? false
        let shown = min(max(value ?? info.last, 0), info.total)
        return VStack(spacing: 0) {
            VaultSheetHeader(title: info.name) { dismiss() }
            ScrollView {
                VStack(spacing: 16) {
                    Text(info.isVial ? "How much is left in this vial?" : "How much is left in this bottle?")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                    if typeSize.isAccessibilitySize {
                        VStack(spacing: 14) {
                            amountField
                            HStack(spacing: 24) {
                                stepButton("minus", label: "Less", identifier: "vault.amount.minus") { step(-0.1, info) }
                                stepButton("plus", label: "More", identifier: "vault.amount.plus") { step(0.1, info) }
                            }
                        }
                    } else {
                        HStack(spacing: 16) {
                            stepButton("minus", label: "Less", identifier: "vault.amount.minus") { step(-0.1, info) }
                            amountField
                            stepButton("plus", label: "More", identifier: "vault.amount.plus") { step(0.1, info) }
                        }
                    }
                    Text(info.isVial ? "of \(Vault.ml(info.total)) ml when mixed" : "of a \(Vault.ml(info.total)) ml bottle")
                        .font(.subheadline).foregroundStyle(SetupTheme.muted)
                    if !inRange && !text.isEmpty {
                        Text("Enter an amount from 0 to \(Vault.ml(info.total)) ml.")
                            .font(.footnote.weight(.medium)).foregroundStyle(Color.red.opacity(0.85))
                            .accessibilityIdentifier("vault.amount.range")
                    }
                    Group {
                        if info.isVial { VialDrawing(fraction: shown / info.total, tint: info.tint) }
                        else { BacBottleDrawing(fraction: shown / info.total) }
                    }
                    .frame(height: 120)
                    .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: shown)
                    Text("Tap the number to type it, or use − and + (0.1 ml)")
                        .font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
                    VaultRow(title: "Last entry") {
                        HStack(spacing: 4) {
                            Text("\(Vault.ml(info.last)) ml").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                            if let date = info.lastDate {
                                Text("· \(date.formatted(.dateTime.month(.abbreviated).day()))").font(.subheadline).foregroundStyle(SetupTheme.muted)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                .padding(.horizontal, 22).padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 10) {
                SetupPrimaryButton(title: "Save", enabled: inRange, identifier: "vault.amount.save") {
                    guard let value, inRange else { return }
                    if value == 0 { askFinish = true }
                    else if save(value) {
                        saveFeedback += 1
                        dismiss()
                    }
                }
                Text("Along shows exactly what you enter. It doesn’t subtract doses for you.")
                    .font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .sensoryFeedback(.selection, trigger: stepFeedback)
        .alongSheet(detents: [.fraction(0.75), .large])
        .interactiveDismissDisabled(loaded && text != Vault.ml(info.last))
        .onAppear {
            guard !loaded else { return }
            loaded = true
            text = Vault.ml(info.last)
        }
        .confirmationDialog(info.isVial ? "Is this vial finished?" : "Is this bottle finished?", isPresented: $askFinish, titleVisibility: .visible) {
            Button("Mark as finished") {
                if save(0) && finish() {
                    saveFeedback += 1
                    store.showToast("Moved to Used up")
                    dismiss()
                }
            }
            .accessibilityIdentifier("vault.amount.finish")
            Button("Save 0 ml") {
                if save(0) {
                    saveFeedback += 1
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You entered 0 ml. You can move it to Used up, or keep it here at 0 ml.")
        }
    }

    private var amountField: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .focused($focused)
                .font(.system(size: amountSize, weight: .bold).monospacedDigit()).tracking(-2)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .multilineTextAlignment(.center)
                .frame(minWidth: 64, maxWidth: 150)
                .foregroundStyle(SetupTheme.ink)
                .accessibilityLabel("Millilitres left")
                .accessibilityIdentifier("vault.amount.field")
            Button { focused = true } label: {
                Text("ml").font(.system(size: unitSize, weight: .bold)).foregroundStyle(SetupTheme.muted)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
    }

    private func stepButton(_ symbol: String, label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(SetupTheme.ink)
                .frame(width: 56, height: 56).background(Daybook.surface, in: Circle())
                .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.6))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel("\(label), 0.1 millilitres")
        .accessibilityIdentifier(identifier)
    }

    private func step(_ delta: Double, _ info: Info) {
        let base = min(max(value ?? info.last, 0), info.total)
        let next = min(max(((base + delta) * 10).rounded() / 10, 0), info.total)
        text = Vault.ml(next)
        stepFeedback += 1
    }

    private func save(_ ml: Double) -> Bool {
        switch target {
        case .vial(let id): store.updateRemaining(vialID: id, ml: ml)
        case .bottle(let id): store.updateRemaining(bottleID: id, ml: ml)
        }
    }

    private func finish() -> Bool {
        switch target {
        case .vial(let id): store.finishVial(id)
        case .bottle(let id): store.finishBottle(id)
        }
    }
}

// MARK: - Mix a vial

struct VaultMixSheet: View {
    var vialID: UUID
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var labelText = ""
    @State private var waterText = ""
    @State private var mixedOn = Date.now
    @State private var hasDiscard = false
    @State private var discardBy = Date.now
    @State private var note = ""
    @State private var saveFeedback = 0
    @State private var loaded = false
    @State private var confirmSave = false
    @State private var startedOn = Date.now

    var body: some View {
        if let vial = store.vial(vialID), vial.state == .unmixed {
            content(vial)
        } else {
            VStack(spacing: 12) { Text("This vial is no longer waiting to be mixed.").foregroundStyle(SetupTheme.muted); Button("Close") { dismiss() } }
                .padding(40)
                .appBackground()
                .presentationDragIndicator(.visible)
        }
    }

    private func content(_ vial: VaultVial) -> some View {
        let group = Vault.vialGroups(store.journal.vault).first { $0.contains { $0.id == vial.id } }
        let count = group?.count ?? 1
        let label = Vault.parse(labelText)
        let water = Vault.parse(waterText)
        let ready = (label.map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false) && (water.map(Vault.validML) ?? false)
        return VStack(spacing: 0) {
            VaultSheetHeader(title: "Mix a vial") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        VialDrawing(fraction: nil, tint: vial.displayColor.color).frame(width: 28, height: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                PeptideDot(color: vial.displayColor, size: 9)
                                Text(vial.peptideName).font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                            }
                            Text("Takes 1 of your \(count) unmixed \(count == 1 ? "vial" : "vials")")
                                .font(.subheadline).foregroundStyle(SetupTheme.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.bottom, 4)
                    if let details = vial.details {
                        Text(details.description).font(.footnote.weight(.medium)).foregroundStyle(Daybook.cobalt)
                    }
                    VaultRow(title: "Amount on the label") {
                        VaultNumberField(placeholder: "0", text: $labelText, suffix: vial.labelUnit.title, identifier: "vault.mix.label")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        VaultRow(title: "BAC water you added") {
                            VaultNumberField(placeholder: "Required", text: $waterText, suffix: "ml", identifier: "vault.mix.water")
                        }
                        Text("Recorded as you enter it. Along never suggests how much to add.")
                            .font(.footnote).foregroundStyle(SetupTheme.muted).padding(.horizontal, 6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VaultRow(title: "Date mixed") {
                        DatePicker("Date mixed", selection: $mixedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    VaultDiscardRows(tracked: $hasDiscard, date: $discardBy, earliest: mixedOn, identifier: "vault.mix.discard")
                    VaultNoteRow(text: $note, identifier: "vault.mix.note")
                }
                .padding(.horizontal, 22).padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            SetupPrimaryButton(title: "Mark as mixed", enabled: ready, identifier: "vault.mix.save") {
                confirmSave = true
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(loaded && (labelText != vial.labelNumber || !waterText.isEmpty || !note.isEmpty
                                               || hasDiscard || dayKey(mixedOn) != dayKey(startedOn)))
        .confirmationDialog("Mark this vial as mixed?", isPresented: $confirmSave, titleVisibility: .visible) {
            Button("Mark as mixed") {
                guard let label, let water else { return }
                if store.mixVial(vial.id, bacWaterAddedML: water, mixedKey: dayKey(mixedOn),
                                 discardByKey: hasDiscard ? dayKey(max(discardBy, mixedOn)) : nil,
                                 note: note.isEmpty ? nil : String(note.prefix(VaultLimits.noteLimit)), labelAmount: label) {
                    saveFeedback += 1
                    store.showToast("Vial marked as mixed")
                    dismiss()
                }
            }
            .accessibilityIdentifier("vault.mix.confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(vial.peptideName) · \(water.map { Vault.ml($0) } ?? "0") ml of BAC water, as you entered it.")
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            labelText = vial.labelNumber
        }
    }
}

// MARK: - Open a bottle

struct VaultOpenBottleSheet: View {
    var bottleID: UUID
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var openedOn = Date.now
    @State private var startedOn = Date.now
    @State private var hasDiscard = false
    @State private var discardBy = Date.now
    @State private var saveFeedback = 0
    @State private var confirmSave = false

    var body: some View {
        VStack(spacing: 0) {
            VaultSheetHeader(title: "Open a bottle") { dismiss() }
            if let bottle = store.bottle(bottleID), bottle.state == .unopened {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            BacBottleDrawing(fraction: nil).frame(width: 34, height: 52)
                            Text("BAC water · \(Vault.ml(bottle.sizeML)) ml").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        }
                        .accessibilityElement(children: .combine)
                        if let details = bottle.details {
                            Text(details.description).font(.footnote.weight(.medium)).foregroundStyle(Daybook.cobalt)
                        }
                        VaultRow(title: "Date opened") {
                            DatePicker("Date opened", selection: $openedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        }
                        VaultDiscardRows(tracked: $hasDiscard, date: $discardBy, earliest: openedOn, identifier: "vault.open.discard")
                    }
                    .padding(.horizontal, 22).padding(.top, 8)
                }
                SetupPrimaryButton(title: "Mark as open", identifier: "vault.open.save") {
                    confirmSave = true
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
                .confirmationDialog("Mark this bottle as open?", isPresented: $confirmSave, titleVisibility: .visible) {
                    Button("Mark as open") {
                        if store.openBottle(bottle.id, openedKey: dayKey(openedOn), discardByKey: hasDiscard ? dayKey(max(discardBy, openedOn)) : nil) {
                            saveFeedback += 1
                            store.showToast("Bottle marked as open")
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("vault.open.confirm")
                    Button("Cancel", role: .cancel) {}
                }
            } else {
                Text("This bottle is already open.").foregroundStyle(SetupTheme.muted).padding(40)
                Spacer()
            }
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.medium, .large])
        .interactiveDismissDisabled(hasDiscard || dayKey(openedOn) != dayKey(startedOn))
    }
}

// MARK: - Edit what's in use

/// Fixes typos in a mixed vial. The amount left has its own sheet.
struct VaultMixedEditSheet: View {
    var vialID: UUID
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var labelText = ""
    @State private var unit: DoseUnit = .mg
    @State private var waterText = ""
    @State private var mixedOn = Date.now
    @State private var hasDiscard = false
    @State private var discardBy = Date.now
    @State private var note = ""
    @State private var details = VaultDetails()
    @State private var baseline: Draft?
    @State private var saveFeedback = 0

    private struct Draft: Equatable {
        var label: String, unit: DoseUnit, water: String, mixed: String, discard: String?, note: String, details: VaultDetails
    }
    private var draft: Draft {
        Draft(label: labelText, unit: unit, water: waterText, mixed: dayKey(mixedOn),
              discard: hasDiscard ? dayKey(discardBy) : nil, note: note, details: details)
    }
    private var hasUnsavedChanges: Bool { baseline.map { $0 != draft } ?? false }

    var body: some View {
        let vial = store.vial(vialID)
        let label = Vault.parse(labelText)
        let water = Vault.parse(waterText)
        // The amount left is only ever what the person typed, so it can't
        // silently shrink to fit a smaller correction.
        let tooLittle: Double? = vial.flatMap { item in
            guard let left = item.remainingML, left != item.bacWaterAddedML, let water, water < left else { return nil }
            return left
        }
        let ready = (label.map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false)
            && (water.map(Vault.validML) ?? false) && tooLittle == nil
        VStack(spacing: 0) {
            VaultSheetHeader(title: "Edit vial") { dismiss() }
            if let vial, vial.state == .mixed {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            PeptideDot(color: vial.displayColor, size: 9)
                            Text(vial.peptideName).font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        }
                        .accessibilityElement(children: .combine)
                        VaultRow(title: "Amount on the label") {
                            HStack(spacing: 6) {
                                VaultNumberField(placeholder: "0", text: $labelText, suffix: nil, identifier: "vault.edit.label")
                                VaultUnitMenu(unit: $unit, identifier: "vault.edit.unit")
                            }
                        }
                        VaultRow(title: "BAC water you added") {
                            VaultNumberField(placeholder: "Required", text: $waterText, suffix: "ml", identifier: "vault.edit.water")
                        }
                        if let tooLittle {
                            Text("You entered \(Vault.ml(tooLittle)) ml left. Update the amount left first.")
                                .font(.footnote.weight(.medium)).foregroundStyle(Color.red.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        VaultRow(title: "Date mixed") {
                            DatePicker("Date mixed", selection: $mixedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        }
                        VaultDiscardRows(tracked: $hasDiscard, date: $discardBy, earliest: mixedOn, identifier: "vault.edit.discard")
                        VaultNoteRow(text: $note, identifier: "vault.edit.note")
                        VaultDetailsFields(details: $details)
                        let linked = store.journal.protocolLogs.filter { $0.vialID == vialID }.sorted { $0.takenAt > $1.takenAt }
                        if !linked.isEmpty {
                            DisclosureGroup("Linked doses (\(linked.count))") {
                                LazyVStack(alignment: .leading, spacing: 10) {
                                    ForEach(linked) { log in
                                        Text([log.dayKey, log.amountText, log.spot?.shortTitle ?? log.site?.shortTitle]
                                            .compactMap { $0 }.joined(separator: " · "))
                                            .font(.subheadline).foregroundStyle(Daybook.ink)
                                    }
                                }
                            }
                            .font(.subheadline.weight(.semibold)).tint(Daybook.cobalt)
                            .frame(minHeight: 44).padding(.horizontal, 12)
                        }
                    }
                    .padding(.horizontal, 22).padding(.top, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                SetupPrimaryButton(title: "Save changes", enabled: ready && details.isValid, identifier: "vault.edit.save") {
                    guard let label, let water, let baseline else { return }
                    guard hasUnsavedChanges else { dismiss(); return }
                    if store.updateMixedVial(id: vialID, labelAmount: label, labelUnit: unit,
                                             mixedDate: baseline.mixed == dayKey(mixedOn) ? nil : mixedOn,
                                             bacWaterML: baseline.water == waterText ? nil : water,
                                             discardDate: hasDiscard ? max(discardBy, mixedOn) : nil,
                                             note: String(note.prefix(VaultLimits.noteLimit)), details: details) {
                        saveFeedback += 1
                        store.showToast("Vial updated")
                        dismiss()
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            } else {
                Text("This vial is no longer in use.").foregroundStyle(SetupTheme.muted).padding(40)
                Spacer()
            }
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard baseline == nil, let vial = store.vial(vialID) else { return }
            labelText = vial.labelNumber; unit = vial.labelUnit
            waterText = vial.bacWaterAddedML.map { Vault.ml($0) } ?? ""
            mixedOn = vial.mixedKey.flatMap { DayIdentity.date(for: $0) }.map { min($0, .now) } ?? .now
            hasDiscard = vial.discardByKey != nil
            discardBy = vial.discardByKey.flatMap { DayIdentity.date(for: $0) } ?? mixedOn
            note = vial.note
            details = vial.details ?? VaultDetails()
            baseline = draft
        }
    }
}

/// Fixes the dates and note of an open bottle.
struct VaultBottleEditSheet: View {
    var bottleID: UUID
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var openedOn = Date.now
    @State private var hasDiscard = false
    @State private var discardBy = Date.now
    @State private var note = ""
    @State private var details = VaultDetails()
    @State private var baseline: Draft?
    @State private var saveFeedback = 0

    private struct Draft: Equatable { var opened: String, discard: String?, note: String, details: VaultDetails }
    private var draft: Draft { Draft(opened: dayKey(openedOn), discard: hasDiscard ? dayKey(discardBy) : nil, note: note, details: details) }
    private var hasUnsavedChanges: Bool { baseline.map { $0 != draft } ?? false }

    var body: some View {
        VStack(spacing: 0) {
            VaultSheetHeader(title: "Edit bottle") { dismiss() }
            if let bottle = store.bottle(bottleID), bottle.state == .open {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("BAC water · \(Vault.ml(bottle.sizeML)) ml").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        VaultRow(title: "Date opened") {
                            DatePicker("Date opened", selection: $openedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        }
                        VaultDiscardRows(tracked: $hasDiscard, date: $discardBy, earliest: openedOn, identifier: "vault.edit.discard")
                        VaultNoteRow(text: $note, identifier: "vault.edit.note")
                        VaultDetailsFields(details: $details)
                    }
                    .padding(.horizontal, 22).padding(.top, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                SetupPrimaryButton(title: "Save changes", enabled: details.isValid, identifier: "vault.edit.save") {
                    guard let baseline else { return }
                    guard hasUnsavedChanges else { dismiss(); return }
                    if store.updateOpenBottle(id: bottleID, openedDate: baseline.opened == dayKey(openedOn) ? nil : openedOn,
                                              discardDate: hasDiscard ? max(discardBy, openedOn) : nil,
                                              note: String(note.prefix(VaultLimits.noteLimit)), details: details) {
                        saveFeedback += 1
                        store.showToast("Bottle updated")
                        dismiss()
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            } else {
                Text("This bottle is no longer in use.").foregroundStyle(SetupTheme.muted).padding(40)
                Spacer()
            }
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard baseline == nil, let bottle = store.bottle(bottleID) else { return }
            openedOn = bottle.openedKey.flatMap { DayIdentity.date(for: $0) }.map { min($0, .now) } ?? .now
            hasDiscard = bottle.discardByKey != nil
            discardBy = bottle.discardByKey.flatMap { DayIdentity.date(for: $0) } ?? openedOn
            note = bottle.note
            details = bottle.details ?? VaultDetails()
            baseline = draft
        }
    }
}

struct VaultStockSheet: View {
    let group: VaultStock
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var details: VaultDetails
    @State private var note: String
    private let initialDetails: VaultDetails
    private let initialNote: String
    private let title: String

    init(group: VaultStock) {
        self.group = group
        switch group {
        case .vials(let items):
            initialDetails = items.first?.details ?? VaultDetails()
            initialNote = items.first?.note ?? ""
            title = "\(items.first?.peptideName ?? "Peptide") · \(items.count) unmixed \(items.count == 1 ? "vial" : "vials")"
        case .bottles(let items):
            initialDetails = items.first?.details ?? VaultDetails()
            initialNote = items.first?.note ?? ""
            title = "BAC water · \(items.count) unopened \(items.count == 1 ? "bottle" : "bottles")"
        }
        _details = State(initialValue: initialDetails)
        _note = State(initialValue: initialNote)
    }

    var body: some View {
        VStack(spacing: 0) {
            VaultSheetHeader(title: "Edit stock") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title).font(.headline).foregroundStyle(Daybook.ink)
                    Text("Changes apply to every item in this group.").font(.footnote).foregroundStyle(Daybook.muted)
                    VaultDetailsFields(details: $details, expanded: true)
                    VaultNoteRow(text: $note, identifier: "vault.stock.note")
                    if note.count > VaultLimits.noteLimit {
                        Text("Use up to \(VaultLimits.noteLimit) characters.").font(.footnote)
                    }
                }.padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            SetupPrimaryButton(title: "Save changes", enabled: details.isValid && note.count <= VaultLimits.noteLimit,
                               identifier: "vault.stock.save") {
                if store.updateStock(group, details: details, note: note) { dismiss() }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .interactiveDismissDisabled(details != initialDetails || note != initialNote)
        .alongKeyboardDismiss()
        .alongSheet(detents: [.large])
    }
}

// MARK: - Add to Vault

struct VaultAddSheet: View {
    enum Kind: Hashable { case vials, bacWater }
    var initialKind: Kind = .vials
    var onSaved: (Kind) -> Void = { _ in }
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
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
    @State private var showLibrary = false
    @State private var saveFeedback = 0

    private var current: Kind { kind ?? initialKind }
    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var hasUnsavedChanges: Bool {
        details != VaultDetails() || count != 1 || !note.isEmpty || !sizeText.isEmpty || amountText != prefillAmount || unit != prefillUnit
    }

    var body: some View {
        VStack(spacing: 0) {
            VaultSheetHeader(title: "Add a vial or bottle") { dismiss() }
            AppSegmentedPicker(options: [(Kind.vials, "Peptide vials", "vault.add.kind.vials"),
                                         (Kind.bacWater, "BAC water", "vault.add.kind.bac")],
                               selection: Binding(get: { current }, set: { kind = $0; count = 1 }))
                .padding(.horizontal, 22).padding(.bottom, 8)
            if current == .vials { vialsForm } else { bacForm }
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .sheet(isPresented: $showLibrary) { VaultPeptideSearch { choose($0) } }
        .onAppear { if peptideName == nil, let first = peptides.first { choose(first.name) } }
    }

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
        peptides.first { isSame($0.name, name) }?.displayColor
            ?? store.journal.vault.last { isSame($0.peptideName, name) }?.displayColor
            ?? .default(for: Peptide.category(for: name))
    }

    private var peptideControl: some View {
        let label = HStack(spacing: 6) {
            if let peptideName { PeptideDot(color: color(for: peptideName), size: 9) }
            Text(peptideName ?? "Choose").font(.system(.body, weight: .semibold)).foregroundStyle(SetupTheme.ink)
            Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(SetupTheme.muted)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        return Group {
            if peptides.isEmpty {
                Button { showLibrary = true } label: { label }
            } else {
                Menu {
                    Picker("Peptide", selection: Binding(get: { peptideName ?? "" }, set: { choose($0) })) {
                        ForEach(peptides) { option in Text(option.name).tag(option.name) }
                        if let peptideName, !peptides.contains(where: { $0.name == peptideName }) {
                            Text(peptideName).tag(peptideName)
                        }
                    }
                    Button("Other peptide…", systemImage: "magnifyingglass") { showLibrary = true }
                } label: { label }
            }
        }
        .accessibilityIdentifier("vault.add.peptide")
    }

    private var vialsForm: some View {
        let amount = Vault.parse(amountText)
        let ready = peptideName != nil && (amount.map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false)
        let existing = store.journal.vault.filter { vial in
            vial.state == .unmixed && (peptideName.map { isSame(vial.peptideName, $0) } ?? false)
        }.count
        return Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VaultRow(title: "Peptide") { peptideControl }
                    VaultRow(title: "How many vials") {
                        VaultCountStepper(value: $count, range: 1...VaultLimits.maximumBatch, noun: "vials", identifier: "vault.add.count")
                    }
                    VaultRow(title: "Amount per vial (on label)") {
                        HStack(spacing: 6) {
                            VaultNumberField(placeholder: "0", text: $amountText, suffix: nil, identifier: "vault.add.amount")
                            VaultUnitMenu(unit: $unit, identifier: "vault.add.unit")
                        }
                    }
                    VaultRow(title: "Date added") {
                        DatePicker("Date added", selection: $addedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    VaultNoteRow(text: $note, identifier: "vault.add.note")
                    VaultDetailsFields(details: $details)
                    if let peptideName {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("You’ll have \(existing + count) unmixed \(peptideName) \(existing + count == 1 ? "vial" : "vials")")
                                .font(.system(.subheadline, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                            Text("\(existing) already saved + \(count) new").font(.footnote).foregroundStyle(SetupTheme.muted)
                        }
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("vault.add.summary")
                    }
                }
                .padding(.horizontal, 22).padding(.top, 4)
            }
            .scrollDismissesKeyboard(.interactively)
            SetupPrimaryButton(title: count == 1 ? "Add 1 vial" : "Add \(count) vials", enabled: ready && details.isValid, identifier: "vault.add.save") {
                guard let amount, let peptideName else { return }
                if store.addVials(peptideName: peptideName, count: count, labelAmount: amount, unit: unit,
                                  addedKey: dayKey(addedOn), note: String(note.prefix(VaultLimits.noteLimit)), details: details) {
                    saveFeedback += 1
                    store.showToast(count == 1 ? "1 vial added" : "\(count) vials added")
                    onSaved(.vials)
                    dismiss()
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
    }

    @ViewBuilder private var bacForm: some View {
        let size = Vault.parse(sizeText)
        let ready = size.map(Vault.validML) ?? false
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VaultRow(title: "How many bottles") {
                    VaultCountStepper(value: $count, range: 1...VaultLimits.maximumBatch, noun: "bottles", identifier: "vault.add.count")
                }
                VaultRow(title: "Size") {
                    VaultNumberField(placeholder: "0", text: $sizeText, suffix: "ml", identifier: "vault.add.size")
                }
                VaultRow(title: "Date added") {
                    DatePicker("Date added", selection: $addedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                }
                VaultNoteRow(text: $note, identifier: "vault.add.note")
                VaultDetailsFields(details: $details)
            }
            .padding(.horizontal, 22).padding(.top, 4)
        }
        .scrollDismissesKeyboard(.interactively)
        SetupPrimaryButton(title: count == 1 ? "Add 1 bottle" : "Add \(count) bottles", enabled: ready && details.isValid, identifier: "vault.add.save") {
            guard let size else { return }
            if store.addBottles(count: count, sizeML: size, addedKey: dayKey(addedOn), note: String(note.prefix(VaultLimits.noteLimit)), details: details) {
                saveFeedback += 1
                store.showToast(count == 1 ? "1 bottle added" : "\(count) bottles added")
                onSaved(.bacWater)
                dismiss()
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 12)
    }
}

// MARK: - Choose any peptide

/// The whole library plus a typed name, so the Vault never waits on a protocol.
private struct VaultPeptideSearch: View {
    var choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                if !trimmed.isEmpty && trimmed.count <= TrackedPeptide.nameLimit
                    && !Peptide.library.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                    Button("Use “\(trimmed)”") { pick(trimmed) }
                        .accessibilityIdentifier("vault.peptide.custom")
                }
                ForEach(trimmed.isEmpty ? Peptide.library : Peptide.matches(trimmed)) { peptide in
                    Button { pick(peptide.name) } label: {
                        Text(peptide.name).foregroundStyle(Daybook.ink).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("vault.peptide.\(peptide.name)")
                }
            }
            .scrollContentBackground(.hidden)
            .appBackground()
            .navigationTitle("Choose a peptide").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type a name")
            .autocorrectionDisabled()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .alongSheet(detents: [.large])
    }

    private func pick(_ name: String) {
        choose(name)
        dismiss()
    }
}

// MARK: - Used up

struct VaultUsedUpView: View {
    var kind: VaultAddSheet.Kind
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query: String

    init(kind: VaultAddSheet.Kind, query: String = "") {
        self.kind = kind
        _query = State(initialValue: query)
    }

    @State private var pendingRemoval: UUID?
    @State private var restoreFeedback = 0
    @State private var editing: UsedItem?

    private struct UsedItem: Identifiable {
        let id: UUID
        let date: Date
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(kind == .vials ? "Vials you marked as finished. Restore one if you marked it by mistake." : "Bottles you marked as finished. Restore one if you marked it by mistake.")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
                if kind == .vials {
                    let items = store.journal.vault.filter { $0.state == .finished && $0.matches(query) }.sorted { ($0.finishedKey ?? "") > ($1.finishedKey ?? "") }
                    if items.isEmpty { emptyLine }
                    archive(items, by: \.finishedKey) { vial in
                        row(id: vial.id, title: vial.peptideName, color: vial.displayColor,
                            detail: detail(last: vial.remainingML, of: vial.bacWaterAddedML,
                                           fallback: "Not mixed") + stockInfo(vial.details, note: vial.note, extra: "\(vial.labelText) label · #\(vial.shortID)")) {
                            if store.restoreVial(vial.id) { restoreFeedback += 1 }
                        }
                    }
                } else {
                    let items = store.journal.bottles.filter { $0.state == .finished && $0.matches(query) }.sorted { ($0.finishedKey ?? "") > ($1.finishedKey ?? "") }
                    if items.isEmpty { emptyLine }
                    archive(items, by: \.finishedKey) { bottle in
                        row(id: bottle.id, title: "BAC water · \(Vault.ml(bottle.sizeML)) ml", color: nil,
                            detail: detail(last: bottle.remainingML, of: bottle.sizeML, fallback: "unopened") + stockInfo(bottle.details, note: bottle.note)) {
                            if store.restoreBottle(bottle.id) { restoreFeedback += 1 }
                        }
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .searchable(text: $query, prompt: "Search used items")
        .navigationTitle("Used up").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $editing) { item in
            VaultDateCorrection(id: item.id, isVial: kind == .vials, date: item.date).alongSheet(detents: [.medium, .large])
        }
        .sensoryFeedback(.success, trigger: restoreFeedback)
        .sensoryFeedback(.warning, trigger: pendingRemoval != nil) { _, isPresented in isPresented }
        .confirmationDialog(kind == .vials ? "Remove this vial?" : "Remove this bottle?",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let id = pendingRemoval { _ = kind == .vials ? store.removeVial(id) : store.removeBottle(id) }
                pendingRemoval = nil
            }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { Text("This removes the item, cost, activity and links. Dose records are kept.") }
    }

    private var emptyLine: some View {
        Text(query.isEmpty ? "Nothing used up yet." : "No used items match this search.").font(.subheadline).foregroundStyle(SetupTheme.muted)
    }

    private func stockInfo(_ details: VaultDetails?, note: String, extra: String = "") -> String {
        [extra, details?.description, note].compactMap { $0 }.filter { !$0.isEmpty }.map { "\n\($0)" }.joined()
    }

    @ViewBuilder private func archive<Item: Identifiable, Row: View>(
        _ items: [Item], by key: KeyPath<Item, String?>, @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        let days = Dictionary(grouping: items) { $0[keyPath: key] ?? "" }
        ForEach(days.keys.sorted(by: >), id: \.self) { day in
            Section {
                ForEach(days[day] ?? [], content: row)
            } header: {
                AppSectionTitle(title: DayIdentity.formatted(key: day, rawDate: .now))
            }
        }
    }

    private func detail(last: Double?, of total: Double?, fallback: String) -> String {
        var parts: [String] = []
        if let last, let total { parts.append("last entry \(Vault.ml(last)) of \(Vault.ml(total)) ml") } else { parts.append(fallback) }
        return parts.joined(separator: " · ")
    }

    private func row(id: UUID, title: String, color: PeptideColor?, detail: String, restore: @escaping () -> Void) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return AppCard(padding: 16) {
            VStack(alignment: .leading, spacing: 0) {
                layout {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if let color { PeptideDot(color: color, size: 9) }
                            Text(title).font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                        }
                        Text(detail).font(.footnote).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    Button("Restore", action: restore)
                        .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Daybook.sage, in: Capsule())
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("vault.used.\(id.uuidString).restore")
                    Button(role: .destructive) { pendingRemoval = id } label: {
                        Image(systemName: "trash")
                            .font(.subheadline)
                            .foregroundStyle(SetupTheme.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("Remove").accessibilityIdentifier("vault.used.\(id.uuidString).remove")
                }
                Button {
                    let key = kind == .vials ? store.vial(id)?.finishedKey : store.bottle(id)?.finishedKey
                    if let key, let date = DayIdentity.date(for: key) {
                        editing = UsedItem(id: id, date: min(date, .now))
                    }
                } label: {
                    Label("Edit used-up date", systemImage: "calendar")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.cobalt)
                        .frame(minHeight: 44)
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("vault.used.\(id.uuidString).date")
            }
        }
    }
}

private struct VaultDateCorrection: View {
    let id: UUID
    let isVial: Bool
    @State var date: Date
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DatePicker("Used up on", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .frame(minHeight: 44).accessibilityIdentifier("vault.used.date")
                    if let message { Text(message).font(.footnote).foregroundStyle(Daybook.ink) }
                    SetupPrimaryButton(title: "Save date", identifier: "vault.used.date.save") {
                        guard let key = DayIdentity.key(for: date) else { return }
                        if store.editUsedUpDate(id: id, isVial: isVial, dayKey: key) {
                            dismiss()
                        } else {
                            message = store.error
                            store.error = nil
                        }
                    }
                }
                .padding(20)
            }
            .appBackground()
            .navigationTitle("Used-up date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
