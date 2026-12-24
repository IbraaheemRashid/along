import SwiftUI

enum VaultAmountTarget: Hashable {
    case vial(UUID), bottle(UUID)
    var uuid: UUID { switch self { case .vial(let id), .bottle(let id): id } }
    var id: String { switch self { case .vial(let id): "vial.\(id)"; case .bottle(let id): "bottle.\(id)" } }
    /// Prefix of every control that belongs to this item.
    var controlID: String { switch self { case .vial(let id): "vault.vial.\(id.uuidString)"; case .bottle(let id): "vault.bottle.\(id.uuidString)" } }
    var shortID: String { String(uuid.uuidString.prefix(6)) }
}

/// Every page the Vault can push. They share one type because a page opened by
/// any other kind of link isn't on the stack's path, so whatever it pushed next
/// would land underneath it.
enum VaultRoute: Hashable {
    case item(VaultAmountTarget), activity, usedUp(VaultAddSheet.Kind, query: String)
}

extension JournalStore {
    /// Moves an item to Used up and offers to take it back.
    @discardableResult func finishVaultItem(_ target: VaultAmountTarget) -> Bool {
        switch target {
        case .vial(let id):
            guard let previous = vial(id), finishVial(id) else { return false }
            showToast("Moved to Used up") { [weak self] in _ = self?.undoFinish(previous) }
        case .bottle(let id):
            guard let previous = bottle(id), finishBottle(id) else { return false }
            showToast("Moved to Used up") { [weak self] in _ = self?.undoFinish(previous) }
        }
        return true
    }
}

// MARK: - Shared pieces

func vaultDayKey(_ date: Date) -> String { DayIdentity.key(for: date) ?? "" }

/// Shown when the item changed underneath an open sheet.
private struct VaultGoneNote: View {
    var text: String
    var close: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Text(text).font(.body).foregroundStyle(Daybook.muted).multilineTextAlignment(.center)
            AppCapsuleButton(title: "Close", expands: false, identifier: "vault.sheet.cancel", action: close)
        }
        .padding(40).alongSheet(detents: [.medium])
    }
}

/// The item a sheet is about: its picture, name and one line of context.
private struct VaultSheetSubject<Art: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var detail: String
    var tint: Color
    @ViewBuilder var art: Art
    var body: some View {
        HStack(spacing: 16) {
            if !typeSize.isAccessibilitySize {
                art.frame(height: 78).padding(.top, 12).padding(.bottom, 13).frame(width: 84).background { ShelfBackdrop(tint: tint).background(Daybook.surface) }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                Text(detail).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A discard date is the person's own; Along never proposes a shelf life.
private struct VaultDiscardLines: View {
    @Binding var tracked: Bool
    @Binding var date: Date
    var earliest: Date
    var identifier: String
    @Environment(\.alongReducedMotion) private var reduceMotion
    var body: some View {
        FormLine(title: "Discard date") {
            Toggle("Track discard date", isOn: reduceMotion ? $tracked : $tracked.animation(DaybookMotion.out(0.2)))
                .labelsHidden().tint(Daybook.action)
                .accessibilityIdentifier("\(identifier).toggle")
        }
        if tracked {
            FormLine(title: "Discard by") {
                DatePicker("Your discard date", selection: $date, in: earliest..., displayedComponents: .date).labelsHidden()
            }
        }
    }
}

private let discardHint = "Use the date you were given. Along never suggests one."

private struct VaultHint: View {
    var text: String
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
    }
}

private struct VaultProblem: View {
    var text: String
    var identifier = "vault.problem"
    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
            .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.caution)
            .padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(identifier)
    }
}

/// Lot first, because it tells two identical vials apart, then where it came
/// from and what it cost.
struct VaultDetailsFields: View {
    @Binding var details: VaultDetails
    var showsLot = true
    var isBottle = false
    @State private var amount: String?
    @State private var selectedCurrency: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormCard {
                if showsLot { VaultLotLine(lot: $details.lot, first: true, isBottle: isBottle) }
                FormTextLine(title: "Source", text: $details.source, first: !showsLot, capitals: .words, identifier: "vault.details.source")
                FormTextLine(title: "Storage", text: $details.location, identifier: "vault.details.location")
                FormTextLine(title: "COA reference", text: $details.certificate, capitals: .characters, identifier: "vault.details.certificate")
                FormLine(title: "Cost each") {
                    HStack(spacing: 6) {
                        TextField("Cost each", text: Binding(get: {
                            amount ?? details.priceMinor.map { (Decimal($0) / 100).formatted(.number.grouping(.never).precision(.fractionLength(2))) } ?? ""
                        }, set: { text in
                            amount = text
                            details.priceMinor = text.isEmpty ? nil : (Vault.priceMinor(text) ?? -1)
                            details.currency = text.isEmpty ? nil : currency
                        }), prompt: Text("Optional"))
                        .keyboardType(.decimalPad).selectsValueOnFocus().multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        .monospacedDigit().foregroundStyle(Daybook.ink).frame(minHeight: 44)
                        .accessibilityLabel("Cost each").accessibilityIdentifier("vault.details.price")
                        Menu {
                            Picker("Currency", selection: Binding(get: { currency }, set: { code in
                                selectedCurrency = code
                                if details.priceMinor != nil { details.currency = code }
                            })) {
                                ForEach(Vault.currencies, id: \.self) { Text($0).tag($0) }
                            }
                        } label: {
                            Text(currency).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                                .padding(.horizontal, 11).frame(minHeight: 34).background(Daybook.well, in: Capsule())
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Currency, \(currency)").accessibilityIdentifier("vault.details.currency")
                    }
                }
            }
            if !details.isValid {
                VaultProblem(text: details.validPrice ? "Use up to \(VaultDetails.limit) characters on one line per field."
                             : "Use a price from 0 to 999999.99 with up to two decimal places.")
            }
            VaultHint(text: "A certificate of analysis reference is saved as text. Along doesn’t verify it.")
        }
    }

    private var currency: String {
        if let code = selectedCurrency ?? details.currency { return code }
        if let code = Locale.current.currency?.identifier, Vault.currencies.contains(code) { return code }
        return "USD"
    }
}

struct VaultLotLine: View {
    @Binding var lot: String
    var first = false
    var isBottle = false
    var body: some View {
        FormTextLine(title: "Lot or batch", placeholder: "Printed on the \(isBottle ? "bottle" : "vial")", text: $lot, first: first, capitals: .characters, identifier: "vault.details.lot")
    }
}

private struct VaultNoteCard: View {
    @Binding var text: String
    var identifier: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormCard {
                TextField("Note", text: $text, prompt: Text("Add a note"), axis: .vertical)
                    .lineLimit(1...5).foregroundStyle(Daybook.ink).padding(.vertical, 16)
                    .accessibilityIdentifier(identifier)
            }
            if text.count > VaultLimits.noteLimit { VaultProblem(text: "Use up to \(VaultLimits.noteLimit) characters.") }
        }
    }
}

/// Header, scrolling form and pinned action, the same on every Vault sheet.
struct VaultSheetFrame<Content: View>: View {
    /// What the button asks first, when the change can't be undone.
    struct Question { var title: String; var detail: String; var answer: String; var identifier: String }

    var title: String
    var action: String
    var actionID: String
    var enabled: Bool
    var asks: Question?
    var cancel: () -> Void
    var save: () -> Void
    @ViewBuilder var content: Content
    @State private var asking = false

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: title, closeID: "vault.sheet.cancel", close: cancel)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24)
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SetupPrimaryButton(title: action, enabled: enabled, identifier: actionID) {
                    if asks == nil { save() } else { asking = true }
                }
                .confirmationDialog(asks?.title ?? "", isPresented: $asking, titleVisibility: .visible, presenting: asks) { question in
                    Button(question.answer, action: save).accessibilityIdentifier(question.identifier)
                    Button("Cancel", role: .cancel) {}
                } message: { Text($0.detail) }
                .alongActionBar()
            }
        }
    }
}

// MARK: - Update amount

/// Shared by vials and bottles. The person drags the level, steps it or types
/// it. Along shows exactly that and never subtracts doses.
struct VaultAmountSheet: View {
    var target: VaultAmountTarget
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @State private var askFinish = false
    @State private var saveFeedback = 0
    @State private var stepFeedback = 0
    @State private var loaded = false
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 60

    private struct Info { var name: String; var total: Double; var last: Double; var lastDate: Date?; var tint: Color; var monogram: String?; var isVial: Bool }

    private var info: Info? {
        switch target {
        case .vial(let id):
            guard let vial = store.vial(id), let total = vial.bacWaterAddedML else { return nil }
            return Info(name: vial.peptideName, total: total, last: vial.remainingML ?? 0, lastDate: vial.remainingUpdatedAt,
                        tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName), isVial: true)
        case .bottle(let id):
            guard let bottle = store.bottle(id) else { return nil }
            return Info(name: "BAC water", total: bottle.sizeML, last: bottle.remainingML ?? 0, lastDate: bottle.remainingUpdatedAt,
                        tint: VaultArt.bacCap, isVial: false)
        }
    }

    private var value: Double? { Vault.parse(text) }

    var body: some View {
        if let info {
            content(info)
        } else {
            VaultGoneNote(text: "This item is no longer in your Vault.") { dismiss() }
        }
    }

    private func content(_ info: Info) -> some View {
        let inRange = value.map { $0 >= 0 && $0 <= info.total } ?? false
        let shown = min(max(value ?? info.last, 0), info.total)
        return VStack(spacing: 0) {
            AlongSheetHeader(title: "How much is left?", closeID: "vault.sheet.cancel") { dismiss() }
            if typeSize.isAccessibilitySize {
                ScrollView { VStack(spacing: 20) { number(info, inRange: inRange); level(info, shown: shown).frame(height: 240) }.padding(20) }
                    .scrollDismissesKeyboard(.interactively)
            } else {
                VStack(spacing: 14) {
                    number(info, inRange: inRange)
                    level(info, shown: shown).frame(minHeight: 60, maxHeight: 350)
                    if !focused { lastEntry(info) }
                }
                .padding(.horizontal, 20).padding(.top, 6)
                .frame(maxHeight: .infinity)
            }
            SetupPrimaryButton(title: "Save", enabled: inRange, identifier: "vault.amount.save") {
                guard let value, inRange else { return }
                if value == 0 { askFinish = true }
                else if save(value) {
                    saveFeedback += 1
                    dismiss()
                }
            }
            .confirmationDialog(info.isVial ? "Is this vial finished?" : "Is this bottle finished?", isPresented: $askFinish, titleVisibility: .visible) {
                Button("Mark as finished") {
                    if save(0) && store.finishVaultItem(target) {
                        saveFeedback += 1
                        dismiss()
                    }
                }
                .accessibilityIdentifier("vault.amount.finish")
                Button("Keep it at 0 ml") {
                    if save(0) {
                        saveFeedback += 1
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You entered 0 ml. Move it to Used up, or keep it on the shelf.")
            }
            .alongActionBar()
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .sensoryFeedback(.selection, trigger: stepFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(loaded && text != Vault.ml(info.last))
        .onAppear {
            guard !loaded else { return }
            loaded = true
            text = Vault.ml(info.last)
        }
    }

    private func number(_ info: Info, inRange: Bool) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 7) {
                Circle().fill(info.tint).frame(width: 9, height: 9).accessibilityHidden(true)
                Text(info.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
            }
            HStack(spacing: 10) {
                stepButton("minus", label: "Less", identifier: "vault.amount.minus") { step(-0.1, info) }
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    TextField("0", text: $text)
                        .keyboardType(.decimalPad).selectsValueOnFocus()
                        .focused($focused)
                        .font(.system(size: min(amountSize, 84), weight: .bold).monospacedDigit()).tracking(-1.5)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                        .frame(minWidth: 70, maxWidth: 150)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(inRange || text.isEmpty ? Daybook.ink : Daybook.caution)
                        .accessibilityLabel("Millilitres left")
                        .accessibilityIdentifier("vault.amount.field")
                    Text("ml").font(.title2.weight(.bold)).foregroundStyle(Daybook.muted)
                        .onTapGesture { focused = true }
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
                stepButton("plus", label: "More", identifier: "vault.amount.plus") { step(0.1, info) }
            }
            if !inRange && !text.isEmpty {
                VaultProblem(text: "Enter an amount from 0 to \(Vault.ml(info.total)) ml.", identifier: "vault.amount.range")
            } else {
                Text(info.isVial ? "of \(Vault.ml(info.total)) ml when mixed" : "of a \(Vault.ml(info.total)) ml bottle")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
            }
        }
    }

    private func level(_ info: Info, shown: Double) -> some View {
        LevelControl(isVial: info.isVial, tint: info.tint, monogram: info.monogram, total: info.total, value: shown) { next in
            focused = false
            let typed = Vault.ml(next)
            guard typed != text else { return }
            text = typed
            stepFeedback += 1
        }
    }

    private func lastEntry(_ info: Info) -> some View {
        VStack(spacing: 3) {
            Text(["Last entry \(Vault.ml(info.last)) ml", info.lastDate.map { DayIdentity.short(key: nil, rawDate: $0) }]
                .compactMap { $0 }.joined(separator: ", "))
                .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
            Text("Along keeps exactly what you enter and never subtracts doses.")
                .font(.footnote).foregroundStyle(Daybook.muted).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepButton(_ symbol: String, label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .bold)).foregroundStyle(Daybook.ink)
                .frame(width: 54, height: 54).background(Daybook.surface, in: Circle())
                .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.8))
                .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .buttonRepeatBehavior(.enabled)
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
}

/// The container drawn large, with a handle on the liquid. Dragging anywhere
/// moves the level from where it is, so a stray touch never jumps it.
private struct LevelControl: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var isVial: Bool
    var tint: Color
    var monogram: String?
    var total: Double
    var value: Double
    var set: (Double) -> Void
    @State private var start: Double?

    /// Geometry shared with `VialDrawing` and `BacBottleDrawing`, in drawing units.
    private var artWidth: CGFloat { isVial ? 100 : 126 }
    private var span: CGFloat { isVial ? 128 : 124 }
    private let artHeight: CGFloat = 190
    private let floor: CGFloat = 186

    private var step: Double { total <= 10 ? 0.1 : total <= 60 ? 0.5 : 1 }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / artHeight
            let width = artWidth * scale
            let fraction = total > 0 ? value / total : 0
            let y: (Double) -> CGFloat = { (floor - span * $0) * scale }
            ZStack(alignment: .topLeading) {
                Group {
                    if isVial { VialDrawing(fraction: fraction, tint: tint, monogram: monogram) }
                    else { BacBottleDrawing(fraction: fraction) }
                }
                .frame(width: width, height: proxy.size.height)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                if proxy.size.height > 150 {
                    ForEach(0..<5) { mark in
                        let part = Double(mark) / 4
                        HStack(spacing: 6) {
                            Text(Vault.ml(total * part)).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.muted)
                            Rectangle().fill(Daybook.muted.opacity(0.5)).frame(width: 9, height: 1.5)
                        }
                        .frame(width: 90, alignment: .trailing)
                        .position(x: proxy.size.width / 2 - width / 2 - 51, y: y(part))
                    }
                    handle.position(x: proxy.size.width / 2 + width / 2 + 32, y: y(fraction))
                }
            }
            .animation(start == nil && !reduceMotion ? DaybookMotion.out(0.2) : nil, value: value)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 3).onChanged { drag in
                let origin = start ?? value
                if start == nil { start = value }
                let moved = Double(-drag.translation.height / (span * scale)) * total
                let next = min(total, max(0, origin + moved))
                set(min(total, (next / step).rounded() * step))
            }.onEnded { _ in start = nil })
        }
        .accessibilityElement()
        .accessibilityLabel(isVial ? "Level in the vial" : "Level in the bottle")
        .accessibilityValue("\(Vault.ml(value)) of \(Vault.ml(total)) millilitres")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(min(total, value + step))
            case .decrement: set(max(0, value - step))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("vault.amount.level")
    }

    private var handle: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Daybook.action).frame(width: 20, height: 2.5)
            Image(systemName: "arrow.up.and.down").font(.footnote.weight(.heavy)).foregroundStyle(Daybook.onCobalt)
                .frame(width: 44, height: 34).background(Daybook.action, in: Capsule())
                .shadow(color: Daybook.shade.opacity(0.25), radius: 5, y: 2)
        }
        .scaleEffect(start == nil ? 1 : 1.08, anchor: .leading)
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
    @State private var startedOn = Date.now

    var body: some View {
        if let vial = store.vial(vialID), vial.state == .unmixed {
            content(vial)
        } else {
            VaultGoneNote(text: "This vial is no longer waiting to be mixed.") { dismiss() }
        }
    }

    private func content(_ vial: VaultVial) -> some View {
        let count = Vault.vialGroups(store.journal.vault).first { $0.contains { $0.id == vial.id } }?.count ?? 1
        let label = Vault.parse(labelText)
        let water = Vault.parse(waterText)
        let ready = (label.map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false) && (water.map(Vault.validML) ?? false)
            && note.count <= VaultLimits.noteLimit
        let missing = (water ?? 0) <= 0 ? "Enter the BAC water you added" : (label ?? 0) <= 0 ? "Enter the label amount" : nil
        let lot = vial.details?.lot ?? ""
        return VaultSheetFrame(title: "Mix a vial", action: missing ?? "Mark as mixed", actionID: "vault.mix.save", enabled: ready,
                               asks: .init(title: "Mark this vial as mixed?",
                                           detail: "\(vial.peptideName) with \(water.map { Vault.ml($0) } ?? "0") ml of BAC water. A mixed vial can’t go back to sealed.",
                                           answer: "Mark as mixed", identifier: "vault.mix.confirm"),
                               cancel: { dismiss() }) {
            guard let label, let water else { return }
            if store.mixVial(vial.id, bacWaterAddedML: water, mixedKey: vaultDayKey(mixedOn),
                             discardByKey: hasDiscard ? vaultDayKey(max(discardBy, mixedOn)) : nil,
                             note: note, labelAmount: label) {
                saveFeedback += 1
                store.showToast("Mixed and on the shelf")
                dismiss()
            }
        } content: {
            VaultSheetSubject(title: vial.peptideName,
                              detail: [lot.isEmpty ? "\(vial.labelText) vial" : "Lot \(lot)", count == 1 ? "Your last sealed one" : "1 of \(count) sealed"].joined(separator: "\n"),
                              tint: vial.displayColor.color) {
                // Powder until the person says how much water went in.
                VialDrawing(fraction: water.map(Vault.validML) == true ? 1 : nil, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))
            }
            VStack(alignment: .leading, spacing: 8) {
                FormCard {
                    FormLine(title: "BAC water you added", first: true) {
                        FormNumberField(title: "BAC water you added", placeholder: "0", text: $waterText, suffix: "ml", identifier: "vault.mix.water")
                    }
                    FormLine(title: "Label amount") {
                        FormNumberField(title: "Label amount", text: $labelText, suffix: vial.labelUnit.title, identifier: "vault.mix.label")
                    }
                }
                VaultHint(text: "Saved as you enter it. Along never suggests how much to add.")
            }
            VStack(alignment: .leading, spacing: 8) {
                FormCard {
                    FormLine(title: "Mixed on", first: true) {
                        DatePicker("Date mixed", selection: $mixedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    VaultDiscardLines(tracked: $hasDiscard, date: $discardBy, earliest: mixedOn, identifier: "vault.mix.discard")
                }
                VaultHint(text: discardHint)
            }
            VaultNoteCard(text: $note, identifier: "vault.mix.note")
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(loaded && (labelText != vial.labelNumber || !waterText.isEmpty || note != vial.note
                                               || hasDiscard || vaultDayKey(mixedOn) != vaultDayKey(startedOn)))
        .onAppear {
            guard !loaded else { return }
            loaded = true
            labelText = vial.labelNumber
            note = vial.note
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

    var body: some View {
        if let bottle = store.bottle(bottleID), bottle.state == .unopened {
            let lot = bottle.details?.lot ?? ""
            VaultSheetFrame(title: "Open a bottle", action: "Mark as open", actionID: "vault.open.save", enabled: true,
                            asks: .init(title: "Mark this bottle as open?", detail: "An open bottle can’t go back to sealed.",
                                        answer: "Mark as open", identifier: "vault.open.confirm"),
                            cancel: { dismiss() }) {
                if store.openBottle(bottle.id, openedKey: vaultDayKey(openedOn), discardByKey: hasDiscard ? vaultDayKey(max(discardBy, openedOn)) : nil) {
                    saveFeedback += 1
                    store.showToast("Bottle open and on the shelf")
                    dismiss()
                }
            } content: {
                VaultSheetSubject(title: "BAC water", detail: ["\(Vault.ml(bottle.sizeML)) ml bottle", lot.isEmpty ? nil : "Lot \(lot)"].compactMap { $0 }.joined(separator: "\n"),
                                  tint: VaultArt.bacCap) { BacBottleDrawing(fraction: nil) }
                VStack(alignment: .leading, spacing: 8) {
                    FormCard {
                        FormLine(title: "Opened on", first: true) {
                            DatePicker("Date opened", selection: $openedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        }
                        VaultDiscardLines(tracked: $hasDiscard, date: $discardBy, earliest: openedOn, identifier: "vault.open.discard")
                    }
                    VaultHint(text: discardHint)
                }
            }
            .sensoryFeedback(.success, trigger: saveFeedback)
            .alongSheet(detents: [.medium, .large])
            .interactiveDismissDisabled(hasDiscard || vaultDayKey(openedOn) != vaultDayKey(startedOn))
        } else {
            VaultGoneNote(text: "This bottle is already open.") { dismiss() }
        }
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
        Draft(label: labelText, unit: unit, water: waterText, mixed: vaultDayKey(mixedOn),
              discard: hasDiscard ? vaultDayKey(discardBy) : nil, note: note, details: details)
    }
    private var hasUnsavedChanges: Bool { baseline.map { $0 != draft } ?? false }

    var body: some View {
        if let vial = store.vial(vialID), vial.state == .mixed {
            content(vial)
        } else {
            VaultGoneNote(text: "This vial is no longer in use.") { dismiss() }
        }
    }

    private func content(_ vial: VaultVial) -> some View {
        let label = Vault.parse(labelText)
        let water = Vault.parse(waterText)
        // The amount left is only ever what the person typed, so it can't
        // silently shrink to fit a smaller correction.
        let tooLittle: Double? = {
            guard let left = vial.remainingML, left != vial.bacWaterAddedML, let water, water < left else { return nil }
            return left
        }()
        let ready = (label.map { $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? false) && (water.map(Vault.validML) ?? false)
            && tooLittle == nil && details.isValid && note.count <= VaultLimits.noteLimit
        let missing = (label ?? 0) <= 0 ? "Enter the label amount" : (water ?? 0) <= 0 ? "Enter the BAC water you added" : nil
        return VaultSheetFrame(title: "Edit vial", action: missing ?? "Save changes", actionID: "vault.edit.save", enabled: ready, cancel: { dismiss() }) {
            save(label: label, water: water)
        } content: {
            VaultSheetSubject(title: vial.peptideName, detail: vial.stateLine, tint: vial.displayColor.color) {
                VialDrawing(fraction: vial.fillFraction, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))
            }
            VStack(alignment: .leading, spacing: 8) {
                FormCard {
                    FormLine(title: "Label amount", first: true) {
                        HStack(spacing: 6) {
                            FormNumberField(title: "Label amount", text: $labelText, identifier: "vault.edit.label")
                            FormUnitMenu(unit: $unit, identifier: "vault.edit.unit")
                        }
                    }
                    FormLine(title: "BAC water you added") {
                        FormNumberField(title: "BAC water you added", text: $waterText, suffix: "ml", identifier: "vault.edit.water")
                    }
                    FormLine(title: "Mixed on") {
                        DatePicker("Date mixed", selection: $mixedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    VaultDiscardLines(tracked: $hasDiscard, date: $discardBy, earliest: mixedOn, identifier: "vault.edit.discard")
                }
                if let tooLittle { VaultProblem(text: "You entered \(Vault.ml(tooLittle)) ml left. Update the amount left first.") }
            }
            VaultDetailsFields(details: $details)
            VaultNoteCard(text: $note, identifier: "vault.edit.note")
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
        .alongSheet(detents: [.large])
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onAppear {
            guard baseline == nil else { return }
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

    private func save(label: Double?, water: Double?) {
        guard let label, let water, let baseline else { return }
        guard hasUnsavedChanges else { dismiss(); return }
        if store.updateMixedVial(id: vialID, labelAmount: label, labelUnit: unit,
                                 mixedDate: baseline.mixed == vaultDayKey(mixedOn) ? nil : mixedOn,
                                 bacWaterML: baseline.water == waterText ? nil : water,
                                 discardDate: hasDiscard ? max(discardBy, mixedOn) : nil,
                                 note: note, details: details) {
            saveFeedback += 1
            store.showToast("Vial updated")
            dismiss()
        }
    }
}

/// Fixes the dates and details of an open bottle.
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
    private var draft: Draft { Draft(opened: vaultDayKey(openedOn), discard: hasDiscard ? vaultDayKey(discardBy) : nil, note: note, details: details) }
    private var hasUnsavedChanges: Bool { baseline.map { $0 != draft } ?? false }

    var body: some View {
        if let bottle = store.bottle(bottleID), bottle.state == .open {
            VaultSheetFrame(title: "Edit bottle", action: "Save changes", actionID: "vault.edit.save",
                            enabled: details.isValid && note.count <= VaultLimits.noteLimit, cancel: { dismiss() }, save: save) {
                VaultSheetSubject(title: "BAC water", detail: "\(Vault.ml(bottle.remainingML ?? 0)) of \(Vault.ml(bottle.sizeML)) ml left", tint: VaultArt.bacCap) {
                    BacBottleDrawing(fraction: (bottle.remainingML ?? 0) / max(bottle.sizeML, 0.01))
                }
                FormCard {
                    FormLine(title: "Opened on", first: true) {
                        DatePicker("Date opened", selection: $openedOn, in: ...Date.now, displayedComponents: .date).labelsHidden()
                    }
                    VaultDiscardLines(tracked: $hasDiscard, date: $discardBy, earliest: openedOn, identifier: "vault.edit.discard")
                }
                VaultDetailsFields(details: $details, isBottle: true)
                VaultNoteCard(text: $note, identifier: "vault.edit.note")
            }
            .sensoryFeedback(.success, trigger: saveFeedback)
            .alongSheet(detents: [.large])
            .interactiveDismissDisabled(hasUnsavedChanges)
            .onAppear {
                guard baseline == nil else { return }
                openedOn = bottle.openedKey.flatMap { DayIdentity.date(for: $0) }.map { min($0, .now) } ?? .now
                hasDiscard = bottle.discardByKey != nil
                discardBy = bottle.discardByKey.flatMap { DayIdentity.date(for: $0) } ?? openedOn
                note = bottle.note
                details = bottle.details ?? VaultDetails()
                baseline = draft
            }
        } else {
            VaultGoneNote(text: "This bottle is no longer in use.") { dismiss() }
        }
    }

    private func save() {
        guard let baseline else { return }
        guard hasUnsavedChanges else { dismiss(); return }
        if store.updateOpenBottle(id: bottleID, openedDate: baseline.opened == vaultDayKey(openedOn) ? nil : openedOn,
                                  discardDate: hasDiscard ? max(discardBy, openedOn) : nil, note: note, details: details) {
            saveFeedback += 1
            store.showToast("Bottle updated")
            dismiss()
        }
    }
}

/// Lot, source and cost for a group of identical sealed items.
struct VaultStockSheet: View {
    let group: VaultStock
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var details: VaultDetails
    @State private var note: String
    private let initialDetails: VaultDetails
    private let initialNote: String

    init(group: VaultStock) {
        self.group = group
        switch group {
        case .vials(let items): initialDetails = items.first?.details ?? VaultDetails(); initialNote = items.first?.note ?? ""
        case .bottles(let items): initialDetails = items.first?.details ?? VaultDetails(); initialNote = items.first?.note ?? ""
        }
        _details = State(initialValue: initialDetails)
        _note = State(initialValue: initialNote)
    }

    private var isBottles: Bool { if case .bottles = group { return true } else { return false } }

    var body: some View {
        VaultSheetFrame(title: "Edit details", action: "Save changes", actionID: "vault.stock.save",
                        enabled: details.isValid && note.count <= VaultLimits.noteLimit, cancel: { dismiss() }) {
            if store.updateStock(group, details: details, note: note) {
                store.showToast("Details updated")
                dismiss()
            }
        } content: {
            switch group {
            case .vials(let items):
                if let first = items.first {
                    VaultSheetSubject(title: first.peptideName, detail: items.count == 1 ? "1 sealed vial" : "\(items.count) sealed vials\nChanges apply to all of them",
                                      tint: first.displayColor.color) {
                        VialDrawing(fraction: nil, tint: first.displayColor.cap, monogram: PeptideBadge.monogram(for: first.peptideName))
                    }
                }
            case .bottles(let items):
                VaultSheetSubject(title: "BAC water", detail: items.count == 1 ? "1 sealed bottle" : "\(items.count) sealed bottles\nChanges apply to all of them",
                                  tint: VaultArt.bacCap) { BacBottleDrawing(fraction: nil) }
            }
            VaultDetailsFields(details: $details, isBottle: isBottles)
            VaultNoteCard(text: $note, identifier: "vault.stock.note")
        }
        .interactiveDismissDisabled(details != initialDetails || note != initialNote)
        .alongSheet(detents: [.large])
    }
}
