import Foundation

/// Vault and standalone-note actions. Every change goes through updateJournal,
/// so the local file and the account backup pick it up like any other record.
/// Only the person changes amounts: logging a dose never touches the Vault.
extension JournalStore {
    func vial(_ id: UUID) -> VaultVial? { journal.vault.first { $0.id == id } }
    func bottle(_ id: UUID) -> BacWaterBottle? { journal.bottles.first { $0.id == id } }

    // MARK: Vials

    @discardableResult func addVials(peptideID: UUID, count: Int, labelAmount: Double, unit: DoseUnit,
                                     addedKey: String, note: String = "") -> Bool {
        guard let peptide = peptide(peptideID) else { error = "Choose a peptide from your protocol."; return false }
        guard (1...VaultLimits.maximumBatch).contains(count) else { error = "Add between 1 and \(VaultLimits.maximumBatch) vials at a time."; return false }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let template = VaultVial(peptideID: peptide.id, peptideName: peptide.name, color: peptide.color,
                                 labelAmount: labelAmount, labelUnit: unit, addedKey: addedKey, note: trimmed)
        guard template.isValid() else { error = "Use the amount printed on the vial, a date no later than today and a note of up to \(VaultLimits.noteLimit) characters."; return false }
        guard journal.vault.count + count <= VaultVial.limit else { error = "Your Vault can hold up to \(VaultVial.limit) vials. Remove used-up vials to add more."; return false }
        let added = (0..<count).map { _ in var copy = template; copy.id = UUID(); return copy }
        return updateJournal { $0.vaultVials = $0.vault + added }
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
        guard item.isValid(now: now) else { error = "Enter the bac water you added (up to \(Vault.ml(VaultLimits.maximumML)) ml) and a mixing date no later than today."; return false }
        return replace(item)
    }

    @discardableResult func updateRemaining(vialID: UUID, ml: Double, now: Date = .now) -> Bool {
        guard var item = vial(vialID), item.state == .mixed, let total = item.bacWaterAddedML else { error = "This vial isn’t mixed."; return false }
        guard ml.isFinite, ml >= 0, ml <= total else { error = "Enter an amount from 0 to \(Vault.ml(total)) ml."; return false }
        item.remainingML = ml
        item.remainingUpdatedAt = now
        return replace(item)
    }

    @discardableResult func finishVial(_ id: UUID, on dayKey: String? = nil, recordingZero: Bool = false) -> Bool {
        guard var item = vial(id), item.state != .finished else { return false }
        if recordingZero {
            guard item.state == .mixed else { return false }
            item.remainingML = 0
            item.remainingUpdatedAt = .now
        }
        item.state = .finished
        item.finishedKey = dayKey ?? todayKey
        return replace(item)
    }

    /// Returns a used-up vial to where it was: mixed with its last entry, or unmixed.
    @discardableResult func restoreVial(_ id: UUID) -> Bool {
        guard var item = vial(id), item.state == .finished else { return false }
        item.finishedKey = nil
        if item.mixedKey != nil {
            item.state = .mixed
            if item.remainingML == nil { item.remainingML = 0; item.remainingUpdatedAt = nil }
        } else { item.state = .unmixed }
        return replace(item)
    }

    @discardableResult func removeVial(_ id: UUID) -> Bool {
        updateJournal { $0.vaultVials?.removeAll { $0.id == id } }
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

    @discardableResult func addBottles(count: Int, sizeML: Double, addedKey: String, note: String = "") -> Bool {
        guard (1...VaultLimits.maximumBatch).contains(count) else { error = "Add between 1 and \(VaultLimits.maximumBatch) bottles at a time."; return false }
        let template = BacWaterBottle(sizeML: sizeML, addedKey: addedKey, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        guard template.isValid() else { error = "Use a bottle size up to \(Vault.ml(VaultLimits.maximumML)) ml, a date no later than today and a note of up to \(VaultLimits.noteLimit) characters."; return false }
        guard journal.bottles.count + count <= BacWaterBottle.limit else { error = "Your Vault can hold up to \(BacWaterBottle.limit) bottles. Remove used-up bottles to add more."; return false }
        let added = (0..<count).map { _ in var copy = template; copy.id = UUID(); return copy }
        return updateJournal { $0.bacWaterBottles = $0.bottles + added }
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
        item.remainingML = ml
        item.remainingUpdatedAt = now
        return replace(item)
    }

    @discardableResult func finishBottle(_ id: UUID, on dayKey: String? = nil, recordingZero: Bool = false) -> Bool {
        guard var item = bottle(id), item.state != .finished else { return false }
        if recordingZero {
            guard item.state == .open else { return false }
            item.remainingML = 0
            item.remainingUpdatedAt = .now
        }
        item.state = .finished
        item.finishedKey = dayKey ?? todayKey
        return replace(item)
    }

    @discardableResult func restoreBottle(_ id: UUID) -> Bool {
        guard var item = bottle(id), item.state == .finished else { return false }
        item.finishedKey = nil
        if item.openedKey != nil {
            item.state = .open
            if item.remainingML == nil { item.remainingML = 0; item.remainingUpdatedAt = nil }
        } else { item.state = .unopened }
        return replace(item)
    }

    @discardableResult func removeBottle(_ id: UUID) -> Bool {
        updateJournal { $0.bacWaterBottles?.removeAll { $0.id == id } }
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
        return updateJournal { value in
            var list = value.journalNotes
            if let existing { item.isSample = list[existing].isSample; list[existing] = item } else { list.append(item) }
            value.notes = list
        }
    }

    @discardableResult func removeNote(_ id: UUID) -> Bool {
        updateJournal { $0.notes?.removeAll { $0.id == id } }
    }
}
