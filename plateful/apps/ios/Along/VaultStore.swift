import Foundation

/// Vault and standalone-note actions. Every change goes through updateJournal,
/// so the local file and the account backup pick it up like any other record.
/// Only the person changes amounts: logging a dose never touches the Vault.
extension JournalStore {
    func vial(_ id: UUID) -> VaultVial? { journal.vault.first { $0.id == id } }
    func bottle(_ id: UUID) -> BacWaterBottle? { journal.bottles.first { $0.id == id } }

    /// In-app alerts follow a peptide name across batches, even after the
    /// original protocol has been removed. Passing nil switches the alert off.
    @discardableResult func setVaultAlert(for name: String, threshold: Int?) -> Bool {
        var alerts = journal.vaultAlerts ?? []
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        alerts.removeAll { $0.id == label.lowercased() }
        if let threshold {
            alerts.append(VaultAlert(peptideName: label, threshold: threshold))
        }
        guard Vault.validAlerts(alerts) else { error = "Check the vial name and stock count."; return false }
        return updateJournal { $0.vaultAlerts = alerts.isEmpty ? nil : alerts }
    }

    /// Edit exactly the sealed group shown when the sheet opened. A concurrent
    /// mix, open, correction or removal must not silently affect another group.
    @discardableResult func updateStock(_ group: VaultStock, details: VaultDetails, note: String) -> Bool {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard details.isValid, JournalValidation.text(text, limit: VaultLimits.noteLimit) else {
            error = "Check the lot details and note."
            return false
        }
        let stale = "These items changed. Reopen the group to edit it."
        switch group {
        case .vials(let items):
            guard Vault.vialGroups(journal.vault).contains(items) else { error = stale; return false }
            let ids = Set(items.map(\.id))
            var list = journal.vault
            for index in list.indices where ids.contains(list[index].id) {
                guard list[index].details != details.normalized || list[index].note != text else { continue }
                VaultChange.append(.init(dayKey: todayKey, kind: .edited), to: &list[index].history)
                list[index].details = details.normalized
                list[index].note = text
            }
            return updateJournal { $0.vaultVials = list }
        case .bottles(let items):
            guard Vault.bottleGroups(journal.bottles).contains(items) else { error = stale; return false }
            let ids = Set(items.map(\.id))
            var list = journal.bottles
            for index in list.indices where ids.contains(list[index].id) {
                guard list[index].details != details.normalized || list[index].note != text else { continue }
                VaultChange.append(.init(dayKey: todayKey, kind: .edited), to: &list[index].history)
                list[index].details = details.normalized
                list[index].note = text
            }
            return updateJournal { $0.bacWaterBottles = list }
        }
    }

    // MARK: Vials

    @discardableResult func addVials(peptideID: UUID, count: Int, labelAmount: Double, unit: DoseUnit,
                                     addedKey: String, note: String = "", details: VaultDetails? = nil) -> Bool {
        guard let peptide = peptide(peptideID) else { error = "Choose a peptide from your protocol."; return false }
        return insertVials(peptideID: peptide.id, name: peptide.name, color: peptide.color, count: count,
                           labelAmount: labelAmount, unit: unit, addedKey: addedKey, note: note, details: details)
    }

    /// Vials for any peptide, tracked or not. A name already in the protocol
    /// or the Vault keeps its identity, so its vials stay grouped together.
    @discardableResult func addVials(peptideName: String, count: Int, labelAmount: Double, unit: DoseUnit,
                                     addedKey: String, note: String = "", details: VaultDetails? = nil) -> Bool {
        let name = peptideName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= TrackedPeptide.nameLimit else {
            error = "Choose a peptide, or type a name of up to \(TrackedPeptide.nameLimit) characters."
            return false
        }
        func same(_ other: String) -> Bool { other.caseInsensitiveCompare(name) == .orderedSame }
        if let tracked = journal.protocolPeptides.first(where: { same($0.name) }) {
            return addVials(peptideID: tracked.id, count: count, labelAmount: labelAmount, unit: unit, addedKey: addedKey, note: note, details: details)
        }
        let known = journal.vault.last { same($0.peptideName) }
        return insertVials(peptideID: known?.peptideID ?? UUID(), name: known?.peptideName ?? name, color: known?.color,
                           count: count, labelAmount: labelAmount, unit: unit, addedKey: addedKey, note: note, details: details)
    }

    private func insertVials(peptideID: UUID, name: String, color: PeptideColor?, count: Int, labelAmount: Double,
                             unit: DoseUnit, addedKey: String, note: String, details: VaultDetails?) -> Bool {
        guard (1...VaultLimits.maximumBatch).contains(count) else { error = "Add between 1 and \(VaultLimits.maximumBatch) vials at a time."; return false }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let template = VaultVial(peptideID: peptideID, peptideName: name, color: color,
                                 labelAmount: labelAmount, labelUnit: unit, addedKey: addedKey, details: details?.normalized, note: trimmed)
        guard template.isValid() else { error = "Use the amount printed on the vial, a date no later than today and a note of up to \(VaultLimits.noteLimit) characters."; return false }
        guard journal.vault.count + count <= VaultVial.limit else { error = "Your Vault can hold up to \(VaultVial.limit) vials. Remove used-up vials to add more."; return false }
        let added = (0..<count).map { _ in var copy = template; copy.id = UUID(); return copy }
        return recordEntry { $0.vaultVials = $0.vault + added }
    }

    /// Marks one unmixed vial as mixed. Records the bac water exactly as entered;
    /// nothing is subtracted from any bottle.
    @discardableResult func mixVial(_ id: UUID, bacWaterAddedML: Double, mixedKey: String, discardByKey: String?,
                                    note: String? = nil, labelAmount: Double? = nil, now: Date = .now) -> Bool {
        guard var item = vial(id), item.state == .unmixed else { error = "This vial is no longer waiting to be mixed."; return false }
        item.state = .mixed
        item.mixedKey = mixedKey
        item.bacWaterAddedML = bacWaterAddedML
        item.remainingML = bacWaterAddedML
        item.remainingUpdatedAt = now
        item.discardByKey = discardByKey
        if let labelAmount { item.labelAmount = labelAmount }
        if let note { item.note = note.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard item.isValid(now: now) else { error = "Enter the BAC water you added (up to \(Vault.ml(VaultLimits.maximumML)) ml) and a mixing date no later than today."; return false }
        return replace(item)
    }

    @discardableResult func updateRemaining(vialID: UUID, ml: Double, now: Date = .now) -> Bool {
        guard var item = vial(vialID), item.state == .mixed, let total = item.bacWaterAddedML else { error = "This vial isn’t mixed."; return false }
        guard ml.isFinite, ml >= 0, ml <= total else { error = "Enter an amount from 0 to \(Vault.ml(total)) ml."; return false }
        guard let key = DayIdentity.key(for: now) else { return false }
        VaultChange.append(.init(dayKey: key, kind: .amount, remainingML: ml), to: &item.history)
        item.remainingML = ml
        item.remainingUpdatedAt = now
        return replace(item)
    }

    /// Corrects what the person typed for a mixed vial. A nil value keeps the
    /// saved one, except `discardDate`, where nil means no discard date.
    /// Nothing is worked out from doses.
    @discardableResult func updateMixedVial(id: UUID, labelAmount: Double?, labelUnit: DoseUnit?, mixedDate: Date?,
                                            bacWaterML: Double?, discardDate: Date?, note: String, details: VaultDetails? = nil, now: Date = .now) -> Bool {
        guard var item = vial(id), item.state == .mixed else { error = "This vial isn’t mixed."; return false }
        if let labelAmount { item.labelAmount = labelAmount }
        if let labelUnit { item.labelUnit = labelUnit }
        if let mixedDate, let key = DayIdentity.key(for: mixedDate) { item.mixedKey = key }
        if let bacWaterML {
            // Until the person enters an amount left, it mirrors the water they
            // recorded, so correcting a typo corrects both.
            if item.remainingML == item.bacWaterAddedML {
                item.remainingML = bacWaterML
            } else if let left = item.remainingML, left > bacWaterML {
                error = "You entered \(Vault.ml(left)) ml left. Update the amount left first."
                return false
            }
            item.bacWaterAddedML = bacWaterML
        }
        if let details { item.details = details.normalized }
        item.discardByKey = discardDate.flatMap { DayIdentity.key(for: $0) }
        item.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.isValid(now: now) else { error = "Check the amounts, use a mixing date no later than today and keep the note to \(VaultLimits.noteLimit) characters."; return false }
        VaultChange.append(.init(dayKey: todayKey, kind: .edited), to: &item.history)
        return replace(item)
    }

    @discardableResult func finishVial(_ id: UUID, on dayKey: String? = nil) -> Bool {
        guard var item = vial(id), item.state != .finished else { return false }
        item.state = .finished
        item.finishedKey = dayKey ?? todayKey
        return replace(item)
    }

    /// Corrections keep the item archived and never silently detach a log.
    @discardableResult func editUsedUpDate(id: UUID, isVial: Bool, dayKey: String) -> Bool {
        guard Vault.pastKey(dayKey, now: .now) else { error = "Choose a date no later than today."; return false }
        if isVial {
            guard var item = vial(id), item.state == .finished else { error = "This vial is no longer in Used up."; return false }
            let lastLink = journal.protocolLogs.filter { $0.vialID == id }.map(\.dayKey).max()
            guard dayKey >= (item.mixedKey ?? item.addedKey), dayKey >= (lastLink ?? "") else {
                error = "Choose a date on or after the vial’s start and last linked entry."
                return false
            }
            item.finishedKey = dayKey
            return replace(item)
        }
        guard var item = bottle(id), item.state == .finished else { error = "This bottle is no longer in Used up."; return false }
        guard dayKey >= (item.openedKey ?? item.addedKey) else { error = "Choose a date on or after the bottle’s start."; return false }
        item.finishedKey = dayKey
        return replace(item)
    }

    /// Returns a used-up vial to where it was: mixed with its last entry, or unmixed.
    @discardableResult func restoreVial(_ id: UUID) -> Bool {
        guard var item = vial(id), item.state == .finished else { return false }
        if let finished = item.finishedKey {
            VaultChange.append(.init(dayKey: finished, kind: .finished), to: &item.history)
        }
        VaultChange.append(.init(dayKey: todayKey, kind: .restored), to: &item.history)
        item.finishedKey = nil
        if item.mixedKey != nil {
            item.state = .mixed
            if item.remainingML == nil { item.remainingML = 0; item.remainingUpdatedAt = nil }
        } else { item.state = .unmixed }
        return replace(item)
    }

    @discardableResult func removeVial(_ id: UUID) -> Bool { removeVials([id]) }

    /// Dose records stay; only their link to a deleted vial goes.
    @discardableResult func removeVials(_ ids: Set<UUID>) -> Bool {
        updateJournal { value in
            value.vaultVials?.removeAll { ids.contains($0.id) }
            if var logs = value.doseLogs {
                for index in logs.indices where logs[index].vialID.map(ids.contains) == true { logs[index].vialID = nil }
                value.doseLogs = logs
            }
        }
    }

    /// Takes back an accidental "Finished" as if it never happened, unlike
    /// Restore, which keeps both steps in the vial's history.
    @discardableResult func undoFinish(_ previous: VaultVial) -> Bool {
        guard previous.state != .finished, vial(previous.id)?.state == .finished else { return false }
        return replace(previous)
    }

    private func replace(_ item: VaultVial) -> Bool {
        guard item.isValid() else { error = "This vial couldn’t be saved. Check its dates and amounts."; return false }
        return updateJournal { value in
            var list = value.vault
            guard let index = list.firstIndex(where: { $0.id == item.id }) else { return }
            list[index] = item
            value.vaultVials = list
        }
    }

    // MARK: Bottles

    @discardableResult func addBottles(count: Int, sizeML: Double, addedKey: String, note: String = "", details: VaultDetails? = nil) -> Bool {
        guard (1...VaultLimits.maximumBatch).contains(count) else { error = "Add between 1 and \(VaultLimits.maximumBatch) bottles at a time."; return false }
        let template = BacWaterBottle(sizeML: sizeML, addedKey: addedKey, details: details?.normalized, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        guard template.isValid() else { error = "Use a bottle size up to \(Vault.ml(VaultLimits.maximumML)) ml, a date no later than today and a note of up to \(VaultLimits.noteLimit) characters."; return false }
        guard journal.bottles.count + count <= BacWaterBottle.limit else { error = "Your Vault can hold up to \(BacWaterBottle.limit) bottles. Remove used-up bottles to add more."; return false }
        let added = (0..<count).map { _ in var copy = template; copy.id = UUID(); return copy }
        return recordEntry { $0.bacWaterBottles = $0.bottles + added }
    }

    @discardableResult func openBottle(_ id: UUID, openedKey: String, discardByKey: String?, now: Date = .now) -> Bool {
        guard var item = bottle(id), item.state == .unopened else { error = "This bottle is already open."; return false }
        item.state = .open
        item.openedKey = openedKey
        item.remainingML = item.sizeML
        item.remainingUpdatedAt = now
        item.discardByKey = discardByKey
        guard item.isValid(now: now) else { error = "Choose an opening date no later than today."; return false }
        return replace(item)
    }

    @discardableResult func updateRemaining(bottleID: UUID, ml: Double, now: Date = .now) -> Bool {
        guard var item = bottle(bottleID), item.state == .open else { error = "This bottle isn’t open."; return false }
        guard ml.isFinite, ml >= 0, ml <= item.sizeML else { error = "Enter an amount from 0 to \(Vault.ml(item.sizeML)) ml."; return false }
        guard let key = DayIdentity.key(for: now) else { return false }
        VaultChange.append(.init(dayKey: key, kind: .amount, remainingML: ml), to: &item.history)
        item.remainingML = ml
        item.remainingUpdatedAt = now
        return replace(item)
    }

    /// Corrects the dates and note of an open bottle. A nil `openedDate` keeps
    /// the saved one; a nil `discardDate` means no discard date.
    @discardableResult func updateOpenBottle(id: UUID, openedDate: Date?, discardDate: Date?, note: String, details: VaultDetails? = nil, now: Date = .now) -> Bool {
        guard var item = bottle(id), item.state == .open else { error = "This bottle isn’t open."; return false }
        if let openedDate, let key = DayIdentity.key(for: openedDate) { item.openedKey = key }
        if let details { item.details = details.normalized }
        item.discardByKey = discardDate.flatMap { DayIdentity.key(for: $0) }
        item.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.isValid(now: now) else { error = "Use an opening date no later than today and a note of up to \(VaultLimits.noteLimit) characters."; return false }
        VaultChange.append(.init(dayKey: todayKey, kind: .edited), to: &item.history)
        return replace(item)
    }

    @discardableResult func finishBottle(_ id: UUID, on dayKey: String? = nil) -> Bool {
        guard var item = bottle(id), item.state != .finished else { return false }
        item.state = .finished
        item.finishedKey = dayKey ?? todayKey
        return replace(item)
    }

    @discardableResult func restoreBottle(_ id: UUID) -> Bool {
        guard var item = bottle(id), item.state == .finished else { return false }
        if let finished = item.finishedKey {
            VaultChange.append(.init(dayKey: finished, kind: .finished), to: &item.history)
        }
        VaultChange.append(.init(dayKey: todayKey, kind: .restored), to: &item.history)
        item.finishedKey = nil
        if item.openedKey != nil {
            item.state = .open
            if item.remainingML == nil { item.remainingML = 0; item.remainingUpdatedAt = nil }
        } else { item.state = .unopened }
        return replace(item)
    }

    @discardableResult func removeBottle(_ id: UUID) -> Bool { removeBottles([id]) }

    @discardableResult func removeBottles(_ ids: Set<UUID>) -> Bool {
        updateJournal { $0.bacWaterBottles?.removeAll { ids.contains($0.id) } }
    }

    @discardableResult func undoFinish(_ previous: BacWaterBottle) -> Bool {
        guard previous.state != .finished, bottle(previous.id)?.state == .finished else { return false }
        return replace(previous)
    }

    private func replace(_ item: BacWaterBottle) -> Bool {
        guard item.isValid() else { error = "This bottle couldn’t be saved. Check its dates and amounts."; return false }
        return updateJournal { value in
            var list = value.bottles
            guard let index = list.firstIndex(where: { $0.id == item.id }) else { return }
            list[index] = item
            value.bacWaterBottles = list
        }
    }

    // MARK: Notes

    @discardableResult func saveNote(_ note: JournalNote) -> Bool {
        var item = note
        item.text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.isValid() else { error = "Write a note of up to \(JournalNote.textLimit) characters, dated no later than today."; return false }
        let existing = journal.journalNotes.firstIndex { $0.id == item.id }
        guard existing != nil || journal.journalNotes.count < JournalNote.limit else { error = "Your notes are full. Remove older notes to add more."; return false }
        return recordEntry { value in
            var list = value.journalNotes
            if let existing { item.isSample = list[existing].isSample; list[existing] = item } else { list.append(item) }
            value.notes = list
        }
    }

    @discardableResult func removeNote(_ id: UUID) -> Bool {
        updateJournal { $0.notes?.removeAll { $0.id == id } }
    }
}
