import SwiftUI

/// Every sheet the Vault can present, shared by the shelf and the item pages.
enum VaultSheet: Identifiable, View {
    case add(VaultAddSheet.Kind, (VaultAddSheet.Kind) -> Void)
    case update(VaultAmountTarget), mix(UUID), open(UUID), edit(VaultAmountTarget), stock(VaultStock), usedDate(VaultAmountTarget, Date)

    var id: String {
        switch self {
        case .add: "add"
        case .update(let target): "update.\(target.id)"
        case .mix(let id): "mix.\(id)"
        case .open(let id): "open.\(id)"
        case .edit(let target): "edit.\(target.id)"
        case .stock: "stock"
        case .usedDate(let target, _): "date.\(target.id)"
        }
    }

    var body: some View {
        switch self {
        case .add(let kind, let saved): VaultAddSheet(initialKind: kind, onSaved: saved)
        case .update(let target): VaultAmountSheet(target: target)
        case .mix(let id): VaultMixSheet(vialID: id)
        case .open(let id): VaultOpenBottleSheet(bottleID: id)
        case .edit(.vial(let id)): VaultMixedEditSheet(vialID: id)
        case .edit(.bottle(let id)): VaultBottleEditSheet(bottleID: id)
        case .stock(let group): VaultStockSheet(group: group)
        case .usedDate(let target, let date): VaultDateCorrection(target: target, date: date)
        }
    }
}

/// One vial or bottle: what's in it, what the label says, the doses the person
/// linked to it and when it changed. Everything here was typed in; nothing is
/// worked out from the doses.
struct VaultItemView: View {
    let target: VaultAmountTarget
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: VaultSheet?
    @State private var dose: DoseSheet.Mode?
    @State private var question: Question?
    @State private var showsAllDoses = false
    @State private var feedback = 0

    private enum Question { case finish, takeOut, remove }

    private struct Facts {
        var isVial: Bool
        var details: VaultDetails?
        var note: String
        var isSample: Bool
        var finished: String?
        /// Interchangeable sealed items on the same card. 1 for anything opened.
        var count: Int
    }

    var body: some View {
        Group {
            switch target {
            case .vial(let id):
                if let vial = store.vial(id) { page(vial) } else { gone }
            case .bottle(let id):
                if let bottle = store.bottle(id) { page(bottle) } else { gone }
            }
        }
        .appBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $sheet) { $0 }
        .sheet(item: $dose) { DoseSheet(mode: $0) }
        .sensoryFeedback(.success, trigger: feedback)
    }

    /// Deleted from here or from another page: there is nothing left to show.
    private var gone: some View { Color.clear.onAppear { dismiss() } }

    // MARK: Vial

    private func page(_ vial: VaultVial) -> some View {
        let group = Vault.vialGroups(store.journal.vault).first { $0.contains { $0.id == vial.id } } ?? [vial]
        let facts = Facts(isVial: true, details: vial.details, note: vial.note, isSample: vial.isSample,
                          finished: vial.finishedKey, count: vial.state == .unmixed ? group.count : 1)
        let linked = store.journal.protocolLogs.filter { $0.vialID == vial.id }.sorted { $0.takenAt > $1.takenAt }
        return layout(facts, title: "Vial details") {
            DetailHero(rgb: vial.displayColor.rgb) {
                overline(vial.state == .mixed ? "In use" : vial.state == .unmixed ? "Sealed" : "Used up")
                Text(vial.peptideName).font(.title.weight(.bold)).tracking(-0.4).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                switch vial.state {
                case .mixed: amount(left: vial.remainingML ?? 0, total: vial.bacWaterAddedML ?? 0)
                case .unmixed: headline(group.count == 1 ? "\(vial.labelText) vial" : "\(group.count) vials, \(vial.labelText) each")
                case .finished: headline("Finished \(VaultDay.short(vial.finishedKey ?? vial.addedKey))")
                }
                lines {
                    if let mixed = vial.mixedKey { Label("Mixed \(VaultDay.short(mixed))", systemImage: "drop.fill") }
                    if vial.state == .finished {
                        if let last = vial.remainingML { Label("Last entry \(Vault.ml(last)) of \(Vault.ml(vial.bacWaterAddedML ?? 0)) ml", systemImage: "drop.halffull") }
                    } else {
                        discardLine(vial.discardByKey)
                        if vial.state == .mixed { updatedLine(vial.remainingUpdatedAt) }
                    }
                }
            } art: {
                VialDrawing(fraction: vial.fillFraction, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))
                    .frame(height: 158)
            }
            actions(facts, stock: .vials(group), isOpen: vial.state == .mixed)
            factCard(facts, vial.state == .unmixed ? [] : [("Label amount", vial.labelText),
                                                           ("BAC water you added", vial.bacWaterAddedML.map { "\(Vault.ml($0)) ml" })])
            doses(linked, isSealed: vial.state == .unmixed, isFinished: vial.state == .finished)
        }
        .toolbar { edit(stock: .vials(group), state: vial.state == .mixed ? .edit(target) : vial.state == .unmixed ? .stock(.vials(group)) : nil) }
    }

    // MARK: Bottle

    private func page(_ bottle: BacWaterBottle) -> some View {
        let group = Vault.bottleGroups(store.journal.bottles).first { $0.contains { $0.id == bottle.id } } ?? [bottle]
        let facts = Facts(isVial: false, details: bottle.details, note: bottle.note, isSample: bottle.isSample,
                          finished: bottle.finishedKey, count: bottle.state == .unopened ? group.count : 1)
        return layout(facts, title: "Bottle details") {
            DetailHero(rgb: VaultArt.bacRGB) {
                overline(bottle.state == .open ? "Open" : bottle.state == .unopened ? "Sealed" : "Used up")
                Text("BAC water").font(.title.weight(.bold)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                switch bottle.state {
                case .open: amount(left: bottle.remainingML ?? 0, total: bottle.sizeML)
                case .unopened: headline(group.count == 1 ? "\(Vault.ml(bottle.sizeML)) ml bottle" : "\(group.count) bottles, \(Vault.ml(bottle.sizeML)) ml each")
                case .finished: headline("Finished \(VaultDay.short(bottle.finishedKey ?? bottle.addedKey))")
                }
                lines {
                    if let opened = bottle.openedKey { Label("Opened \(VaultDay.short(opened))", systemImage: "drop.fill") }
                    if bottle.state == .finished {
                        if let last = bottle.remainingML { Label("Last entry \(Vault.ml(last)) of \(Vault.ml(bottle.sizeML)) ml", systemImage: "drop.halffull") }
                    } else {
                        discardLine(bottle.discardByKey)
                        if bottle.state == .open { updatedLine(bottle.remainingUpdatedAt) }
                    }
                }
            } art: {
                BacBottleDrawing(fraction: bottle.state == .unopened ? nil : (bottle.remainingML ?? 0) / max(bottle.sizeML, 0.01)).frame(height: 158)
            }
            actions(facts, stock: .bottles(group), isOpen: bottle.state == .open)
            factCard(facts)
        }
        .toolbar { edit(stock: .bottles(group), state: bottle.state == .open ? .edit(target) : bottle.state == .unopened ? .stock(.bottles(group)) : nil) }
    }

    // MARK: Page

    private func layout<Content: View>(_ facts: Facts, title: String, @ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                content()
                timeline
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 36)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .navigationTitle(title)
    }

    private func title(of question: Question, _ facts: Facts) -> String {
        let noun = facts.isVial ? "vial" : "bottle"
        switch question {
        case .finish: return "Is this \(noun) finished?"
        case .takeOut: return facts.count == 1 ? "Take this \(noun) off the shelf?" : "Take a \(noun) off the shelf?"
        case .remove: return "Delete this \(noun)?"
        }
    }

    private func overline(_ text: String) -> some View {
        Text.caps(text).font(.caption.weight(.bold)).tracking(0.9).opacity(0.85)
    }

    private func headline(_ text: String) -> some View {
        Text(text).font(.title3.weight(.semibold)).monospacedDigit()
    }

    private func amount(left: Double, total: Double) -> some View {
        Text("\(Text("\(Vault.ml(left)) ml").font(.title.weight(.bold))) \(Text("left of \(Vault.ml(total))").font(.subheadline.weight(.semibold)))")
            .monospacedDigit().contentTransition(.numericText(value: left))
    }

    private func lines<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) { content() }.labelStyle(HeroLineStyle()).padding(.top, 6)
    }

    @ViewBuilder private func discardLine(_ key: String?) -> some View {
        if let discard = VaultDay.discard(key, today: store.todayKey) {
            Label(discard.text, systemImage: discard.flagged ? "exclamationmark.circle.fill" : "calendar")
        }
    }

    @ViewBuilder private func updatedLine(_ date: Date?) -> some View {
        if let date { Label("Updated \(DayIdentity.short(key: nil, rawDate: date))", systemImage: "pencil") }
    }

    @ToolbarContentBuilder private func edit(stock: VaultStock, state: VaultSheet?) -> some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            if let state { Button("Edit") { sheet = state }.accessibilityIdentifier("vault.edit") }
        }
    }

    private func actions(_ facts: Facts, stock: VaultStock, isOpen: Bool) -> some View {
        AppActionRow {
            if let finished = facts.finished {
                AppActionTile(title: "Restore", symbol: "arrow.uturn.backward", primary: true, identifier: "vault.item.restore") { restore() }
                AppActionTile(title: "Change date", symbol: "calendar", identifier: "vault.item.date") {
                    sheet = .usedDate(target, min(DayIdentity.date(for: finished) ?? .now, .now))
                }
                asking(.remove, facts, title: "Delete", symbol: "trash", identifier: "vault.item.remove")
            } else if isOpen {
                AppActionTile(title: "Update amount", symbol: "drop.halffull", primary: true, identifier: "\(target.controlID).update") { sheet = .update(target) }
                asking(.finish, facts, title: "Finished", symbol: "archivebox", identifier: "\(target.controlID).finish")
            } else {
                switch target {
                case .vial(let id):
                    AppActionTile(title: facts.count == 1 ? "Mix it" : "Mix one", symbol: "drop.fill", primary: true, identifier: "vault.item.mix") { sheet = .mix(id) }
                case .bottle(let id):
                    AppActionTile(title: facts.count == 1 ? "Open it" : "Open one", symbol: "drop.fill", primary: true, identifier: "vault.item.open") { sheet = .open(id) }
                }
                asking(.takeOut, facts, title: "Take off shelf", symbol: "minus.circle", identifier: "vault.item.takeout")
            }
        }
    }

    /// A tile that checks first. The question opens from the tile itself.
    private func asking(_ kind: Question, _ facts: Facts, title: String, symbol: String, identifier: String) -> some View {
        AppActionTile(title: title, symbol: symbol, identifier: identifier) { question = kind }
        .confirmationDialog(self.title(of: kind, facts), isPresented: Binding(get: { question == kind }, set: { if !$0 { question = nil } }),
                            titleVisibility: .visible) {
            switch kind {
            case .finish:
                Button("Mark as finished") { finish() }.accessibilityIdentifier("vault.finish.confirm")
            case .takeOut:
                Button("Move \(facts.count == 1 ? "it" : "one") to Used up") { finish() }.accessibilityIdentifier("vault.takeout.finish")
                Button(facts.count == 1 ? "Delete it" : "Delete one", role: .destructive) { remove(all: false) }.accessibilityIdentifier("vault.takeout.delete")
                if facts.count > 1 { Button("Delete all \(facts.count)", role: .destructive) { remove(all: true) } }
            case .remove:
                Button("Delete", role: .destructive) { remove(all: false) }.accessibilityIdentifier("vault.remove.confirm")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            switch kind {
            case .finish: Text("It moves to Used up. You can restore it from there.")
            case .takeOut: Text("Used up keeps the record and cost. Deleting removes both, for something added by mistake.")
            case .remove: Text("This deletes its cost, timeline and links. Your dose records are kept.")
            }
        }
    }

    /// What isn't in the header or the timeline. Only what the person filled in.
    private func factCard(_ facts: Facts, _ measured: [(String, String?)] = []) -> some View {
        let details = facts.details
        let rows = (measured + [("Lot", details?.lot), ("Source", details?.source), ("Storage", details?.location),
                                ("COA reference", details?.certificate), (facts.count == 1 ? "Cost" : "Cost each", details?.price),
                                (facts.isVial ? "Vial ID" : "Bottle ID", target.shortID)])
            .compactMap { row in row.1.flatMap { $0.isEmpty ? nil : (title: row.0, value: $0) } }
        return VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Details", trailing: facts.isSample ? "Sample" : nil)
            FormCard {
                ForEach(Array(rows.enumerated()), id: \.element.title) { index, row in
                    FactLine(title: row.title, value: row.value, first: index == 0, identifier: index == rows.count - 1 ? "vault.item.id" : nil)
                }
                if !facts.note.isEmpty {
                    Divider().overlay(Daybook.edge)
                    Text(facts.note).font(.subheadline).foregroundStyle(Daybook.ink)
                        .fixedSize(horizontal: false, vertical: true).padding(.vertical, 13)
                }
            }
        }
    }

    @ViewBuilder private func doses(_ logs: [DoseLog], isSealed: Bool, isFinished: Bool) -> some View {
        if !logs.isEmpty || !isSealed {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Doses from this vial", trailing: logs.isEmpty ? nil : "\(logs.count)")
                if logs.isEmpty {
                    Text(isFinished ? "No doses are linked to this vial." : "Choose this vial when you log a dose and it shows up here.").font(.subheadline).foregroundStyle(Daybook.muted)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(logs.prefix(showsAllDoses ? logs.count : 5).enumerated()), id: \.element.id) { index, log in
                            if index > 0 { Divider().overlay(Daybook.edge) }
                            DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID), style: .oneVial) { open(log) }
                        }
                        if logs.count > 5 && !showsAllDoses {
                            Divider().overlay(Daybook.edge)
                            Button("Show all \(logs.count)") { showsAllDoses = true }
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                                .accessibilityIdentifier("vault.item.doses.all")
                        }
                    }
                    .padding(.horizontal, 16).daybookCard()
                }
            }
        }
    }

    private var timeline: some View {
        let events = VaultActivity.entries(in: store.journal).filter { $0.containerID == target.uuid }
        return VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Timeline")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(index == 0 ? Daybook.cobalt : Daybook.muted.opacity(0.45)).frame(width: 8, height: 8)
                        Text(event.detail).font(.subheadline.weight(index == 0 ? .semibold : .regular)).foregroundStyle(Daybook.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(VaultDay.short(event.dayKey)).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                    }
                    .padding(.vertical, 9)
                    .background(alignment: .topLeading) {
                        if index < events.count - 1 {
                            Rectangle().fill(Daybook.edge).frame(width: 1.5).padding(.leading, 3.25).padding(.top, 22).padding(.bottom, -12)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
        }
    }

    // MARK: Actions

    private func open(_ log: DoseLog) {
        guard let peptide = store.peptide(log.peptideID) else { return }
        dose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
    }

    private func finish() {
        guard store.finishVaultItem(target) else { return }
        feedback += 1
        dismiss()
    }

    private func restore() {
        let done = switch target {
        case .vial(let id): store.restoreVial(id)
        case .bottle(let id): store.restoreBottle(id)
        }
        if done { feedback += 1; store.showToast("Back on the shelf") }
    }

    private func remove(all: Bool) {
        switch target {
        case .vial(let id):
            let group = Vault.vialGroups(store.journal.vault).first { $0.contains { $0.id == id } } ?? []
            guard store.removeVials(all ? Set(group.map(\.id)) : [id]) else { return }
        case .bottle(let id):
            let group = Vault.bottleGroups(store.journal.bottles).first { $0.contains { $0.id == id } } ?? []
            guard store.removeBottles(all ? Set(group.map(\.id)) : [id]) else { return }
        }
        store.showToast("Deleted from Vault")
        dismiss()
    }
}
