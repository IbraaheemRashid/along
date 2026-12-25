import Foundation

/// Vault and standalone-note checks: validation edges, store operations,
/// no automatic deduction, and the schema 3 backup.
@main struct VaultTests {
    @MainActor static func main() async throws {
        JournalStore.checksBackups = true
        var checks = 0
        func expect(_ condition: Bool, _ name: String) { precondition(condition, name); checks += 1 }
        func rejects(_ name: String, _ action: () throws -> Void) {
            do { try action(); preconditionFailure("Expected rejection: \(name)") } catch { checks += 1 }
        }
        let now = Date.now
        let today = DayIdentity.key(for: now)!
        let yesterday = ProtocolSchedule.key(today, adding: -1)!
        let tomorrow = ProtocolSchedule.key(today, adding: 1)!
        // "Not in the future" allows any day already started somewhere (UTC+14), as dose logs do.
        let future = ProtocolSchedule.key(today, adding: 2)!
        let peptideID = UUID()

        // MARK: Validation edges
        let unmixed = VaultVial(peptideID: peptideID, peptideName: "BPC-157", labelAmount: 10, labelUnit: .mg, addedKey: yesterday)
        expect(unmixed.isValid(now: now), "An unmixed vial needs only its label and the day it was added")
        var precise = unmixed
        precise.labelAmount = 0.125
        expect(Vault.parse(precise.labelNumber) == precise.labelAmount, "Fractional label amounts survive editing without ml rounding")
        var bad = unmixed; bad.labelAmount = 0
        expect(!bad.isValid(now: now), "A label amount of zero is rejected")
        bad = unmixed; bad.labelAmount = .infinity
        expect(!bad.isValid(now: now), "A non-finite label amount is rejected")
        bad = unmixed; bad.labelAmount = TrackedPeptide.maximumAmount + 1
        expect(!bad.isValid(now: now), "Label amounts are capped")
        bad = unmixed; bad.labelAmount = TrackedPeptide.maximumAmount
        expect(bad.isValid(now: now), "The maximum label amount itself is accepted")
        bad = unmixed; bad.addedKey = future
        expect(!bad.isValid(now: now), "A vial can't be added in the future")
        bad = unmixed; bad.addedKey = "2026-02-30"
        expect(!bad.isValid(now: now), "Impossible day keys are rejected")
        bad = unmixed; bad.remainingML = 1
        expect(!bad.isValid(now: now), "An unmixed vial has no remaining amount")
        bad = unmixed; bad.discardByKey = tomorrow
        expect(!bad.isValid(now: now), "Discard-by is chosen when mixing, not before")
        bad = unmixed; bad.note = String(repeating: "a", count: 301)
        expect(!bad.isValid(now: now), "Vial notes are limited to 300 characters")
        bad = unmixed; bad.peptideName = " "
        expect(!bad.isValid(now: now), "A vial needs a peptide name")

        var mixed = unmixed
        mixed.state = .mixed; mixed.mixedKey = today; mixed.bacWaterAddedML = 2; mixed.remainingML = 2; mixed.discardByKey = tomorrow
        expect(mixed.isValid(now: now), "A mixed vial records its date, bac water and remaining amount")
        bad = mixed; bad.remainingML = 2.01
        expect(!bad.isValid(now: now), "Remaining can't exceed the bac water recorded")
        bad = mixed; bad.remainingML = -0.1
        expect(!bad.isValid(now: now), "Remaining can't be negative")
        bad = mixed; bad.remainingML = 0
        expect(bad.isValid(now: now), "Zero remaining is a valid entry")
        bad = mixed; bad.remainingML = nil
        expect(!bad.isValid(now: now), "A mixed vial needs a remaining amount")
        bad = mixed; bad.bacWaterAddedML = nil
        expect(!bad.isValid(now: now), "A mixed vial needs its bac water")
        bad = mixed; bad.bacWaterAddedML = 1000.5; bad.remainingML = 1
        expect(!bad.isValid(now: now), "Millilitres are capped at 1000")
        bad = mixed; bad.mixedKey = future
        expect(!bad.isValid(now: now), "A vial can't be mixed in the future")
        bad = mixed; bad.finishedKey = today
        expect(!bad.isValid(now: now), "A mixed vial has no finished date")
        var finished = mixed; finished.state = .finished; finished.finishedKey = today
        expect(finished.isValid(now: now), "A finished vial keeps its last entry")
        finished.finishedKey = nil
        expect(!finished.isValid(now: now), "A finished vial needs its finished date")

        let bottle = BacWaterBottle(sizeML: 30, addedKey: yesterday)
        expect(bottle.isValid(now: now), "An unopened bottle needs only its size and date")
        var badBottle = bottle; badBottle.sizeML = 0
        expect(!badBottle.isValid(now: now), "A bottle size of zero is rejected")
        badBottle = bottle; badBottle.sizeML = 1001
        expect(!badBottle.isValid(now: now), "Bottle sizes are capped at 1000 ml")
        badBottle = bottle; badBottle.remainingML = 10
        expect(!badBottle.isValid(now: now), "An unopened bottle has no remaining amount")
        var open = bottle; open.state = .open; open.openedKey = today; open.remainingML = 30
        expect(open.isValid(now: now), "An open bottle records its opening date and remaining amount")
        open.remainingML = 30.5
        expect(!open.isValid(now: now), "Remaining can't exceed the bottle size")

        let note = JournalNote(dateKey: today, text: "Mixed a new vial.")
        expect(note.isValid(now: now), "A dated note with text is valid")
        expect(!JournalNote(dateKey: today, text: "  ").isValid(now: now), "A blank note is rejected")
        expect(!JournalNote(dateKey: today, text: String(repeating: "n", count: 301)).isValid(now: now), "Notes are limited to 300 characters")
        expect(!JournalNote(dateKey: future, text: "Later").isValid(now: now), "Notes can't be dated in the future")

        expect(Vault.parse("1,2") == 1.2 && Vault.parse("1.25") == 1.25 && Vault.parse("0") == 0, "Amounts accept a comma or a point")
        expect(Vault.parse("") == nil && Vault.parse("1.2.3") == nil && Vault.parse("-1") == nil && Vault.parse("abc") == nil, "Malformed amounts are rejected")
        let english = Locale(identifier: "en_GB"), german = Locale(identifier: "de_DE")
        expect(Vault.ml(1.2, locale: english) == "1.2" && Vault.ml(2, locale: english) == "2" && Vault.ml(0.126, locale: english) == "0.13", "Amounts show up to two decimals with no trailing zeros")
        expect(Vault.ml(1.5, locale: german) == "1,5", "Amounts follow the locale's decimal separator")
        expect(Vault.ml(5000, locale: english) == "5000" && Vault.parse(Vault.ml(5000, locale: english)) == 5000, "Large amounts emit no thousands separator and round-trip cleanly")
        expect(Vault.ml(1000, locale: english) == "1000" && Vault.parse(Vault.ml(1000, locale: english)) == 1000, "1000 ml round-trips cleanly without grouping separator")
        expect(Vault.ml(1000.25, locale: german) == "1000,25" && Vault.parse(Vault.ml(1000.25, locale: german)) == 1000.25, "Large German-locale amounts round-trip cleanly")

        // MARK: Store operations
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("along-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = JournalStore(directory: directory, arguments: [], clearCredentials: {})
        store.journal.hasOnboarded = true
        let peptide = TrackedPeptide(name: "BPC-157", amount: 250, unit: .mcg, schedule: .daily(at: DoseTime(hour: 0, minute: 0)), startKey: yesterday, color: .teal)
        expect(store.savePeptide(peptide), "The protocol accepts a peptide")

        expect(!store.addVials(peptideID: UUID(), count: 1, labelAmount: 10, unit: .mg, addedKey: today), "Vials must belong to a protocol peptide")
        expect(!store.addVials(peptideID: peptide.id, count: 0, labelAmount: 10, unit: .mg, addedKey: today), "At least one vial is added")
        expect(!store.addVials(peptideID: peptide.id, count: 51, labelAmount: 10, unit: .mg, addedKey: today), "At most 50 vials are added at once")
        store.error = nil
        expect(store.addVials(peptideID: peptide.id, count: 3, labelAmount: 10, unit: .mg, addedKey: today, note: " Batch #A2219 "), "Vials are added")
        expect(store.journal.vault.count == 3 && Set(store.journal.vault.map(\.id)).count == 3, "Each vial gets its own identity")
        expect(store.journal.vault.allSatisfy { $0.state == .unmixed && $0.peptideName == "BPC-157" && $0.color == .teal && $0.note == "Batch #A2219" }, "Vials snapshot the peptide's name and colour and trim the note")

        expect(store.newMedals.map(\.id) == ["vault"], "A batch addition celebrates once")
        let first = store.journal.vault[0].id
        expect(!store.updateRemaining(vialID: first, ml: 1), "An unmixed vial has no amount to update")
        store.error = nil
        expect(!store.mixVial(first, bacWaterAddedML: 0, mixedKey: today, discardByKey: nil), "Bac water must be above zero")
        expect(!store.mixVial(first, bacWaterAddedML: 2, mixedKey: future, discardByKey: nil), "A vial can't be mixed in the future")
        store.error = nil
        expect(store.mixVial(first, bacWaterAddedML: 2, mixedKey: today, discardByKey: tomorrow, note: "Mixed", now: now), "A vial is mixed")
        let mixedVial = store.vial(first)!
        expect(mixedVial.state == .mixed && mixedVial.remainingML == 2 && mixedVial.bacWaterAddedML == 2 && mixedVial.discardByKey == tomorrow && mixedVial.note == "Mixed", "Mixing starts the remaining amount at the bac water entered")
        expect(!store.mixVial(first, bacWaterAddedML: 2, mixedKey: today, discardByKey: nil), "A mixed vial isn't mixed again")
        store.error = nil

        expect(!store.updateRemaining(vialID: first, ml: 2.1), "Remaining can't exceed the mixed total")
        expect(!store.updateRemaining(vialID: first, ml: -1), "Remaining can't be negative")
        store.error = nil
        expect(store.updateRemaining(vialID: first, ml: 1.2), "An exact remaining amount is saved")
        expect(store.vial(first)?.remainingML == 1.2 && store.vial(first)?.remainingUpdatedAt != nil, "The exact entry and its time are kept")

        // Logging a dose never changes what's in the Vault.
        let before = store.journal.vault
        let slot = store.slots(on: today).first { !$0.isExtra }!
        expect(store.logDose(slot), "A dose is logged from Home")
        var extra = DoseLog(peptideID: peptide.id, dayKey: today, takenAt: now.addingTimeInterval(-60), amount: 250, unit: .mcg)
        extra.note = "Extra"
        expect(store.saveDose(extra), "An extra dose is logged")
        expect(store.newMedals.map(\.id) == ["notes1"], "A dose note counts as the first reflection")
        expect(store.journal.vault == before && store.vial(first)?.remainingML == 1.2, "Logging doses leaves every vial's remaining amount untouched")

        expect(store.finishVial(first), "A vial is marked finished")
        expect(store.vial(first)?.state == .finished && store.vial(first)?.finishedKey == today && store.vial(first)?.remainingML == 1.2, "Finishing keeps the last entry")
        expect(store.restoreVial(first) && store.vial(first)?.state == .mixed && store.vial(first)?.remainingML == 1.2, "Restoring a used-up vial returns it to mixed with its last entry")
        let second = store.journal.vault[1].id
        expect(store.finishVial(second) && store.restoreVial(second) && store.vial(second)?.state == .unmixed, "Restoring an unmixed vial returns it to not mixed")
        if let open = store.vial(first) {
            expect(store.finishVial(first) && store.undoFinish(open) && store.vial(first) == open, "Undoing an accidental finish leaves no trace in the history")
            expect(!store.undoFinish(open), "Only a finished vial can be taken back")
        }
        expect(store.removeVial(second) && store.vial(second) == nil && store.journal.vault.count == 2, "A vial can be removed")
        let spare = store.journal.vault
        expect(store.addVials(peptideID: peptide.id, count: 3, labelAmount: 10, unit: .mg, addedKey: today), "Three identical vials are added")
        let added = Set(store.journal.vault.map(\.id)).subtracting(spare.map(\.id))
        expect(added.count == 3 && store.removeVials(added) && store.journal.vault == spare, "A sealed group added by mistake can be removed at once")

        // Bottles
        expect(!store.addBottles(count: 1, sizeML: 0, addedKey: today), "A bottle needs a size")
        store.error = nil
        expect(store.addBottles(count: 2, sizeML: 30, addedKey: yesterday), "Bottles are added")
        let firstBottle = store.journal.bottles[0].id
        expect(!store.updateRemaining(bottleID: firstBottle, ml: 10), "An unopened bottle has no amount to update")
        store.error = nil
        expect(!store.openBottle(firstBottle, openedKey: future, discardByKey: nil), "A bottle can't be opened in the future")
        store.error = nil
        expect(store.openBottle(firstBottle, openedKey: today, discardByKey: tomorrow), "A bottle is opened")
        expect(store.bottle(firstBottle)?.remainingML == 30 && store.bottle(firstBottle)?.state == .open, "Opening starts the remaining amount at the bottle size")
        let bottlesBeforeMixing = store.journal.bottles
        expect(store.mixVial(store.journal.vault[1].id, bacWaterAddedML: 3, mixedKey: today, discardByKey: nil), "A second vial is mixed")
        expect(store.journal.bottles == bottlesBeforeMixing, "Mixing a vial never subtracts from a bac water bottle")
        expect(!store.updateRemaining(bottleID: firstBottle, ml: 31), "Remaining can't exceed the bottle size")
        store.error = nil
        expect(store.updateRemaining(bottleID: firstBottle, ml: 18), "An exact bottle amount is saved")
        expect(store.finishBottle(firstBottle) && store.bottle(firstBottle)?.state == .finished, "A bottle is marked finished")
        expect(store.restoreBottle(firstBottle) && store.bottle(firstBottle)?.remainingML == 18, "Restoring a bottle keeps its last entry")
        expect(store.removeBottle(firstBottle) && store.journal.bottles.count == 1, "A bottle can be removed")

        // Notes
        var standalone = JournalNote(dateKey: today, text: "  Slept well.  ", peptideID: peptide.id)
        expect(store.saveNote(standalone) && store.journal.journalNotes.first?.text == "Slept well.", "A standalone note is saved and trimmed")
        expect(store.newMedals.isEmpty, "The first standalone note shares credit with a dose note")
        standalone.text = "Slept very well."
        expect(store.saveNote(standalone) && store.journal.journalNotes.count == 1 && store.journal.journalNotes[0].text == "Slept very well.", "Editing a note replaces it")
        expect(store.newMedals.isEmpty, "Editing the same note does not celebrate again")
        expect(!store.saveNote(JournalNote(dateKey: today, text: "")), "An empty note is rejected")
        store.error = nil

        expect(!store.pinMedal("days100") && !store.pinMedal("fake"), "Only earned medals can be pinned")
        expect(store.pinMedal("notes1") && store.pinnedMedal?.title == "First thought", "Earned medal can be pinned")
        // Persistence
        let reopened = JournalStore(directory: directory, arguments: [], clearCredentials: {})
        expect(reopened.pinnedMedal == store.pinnedMedal && reopened.pinMedal(nil) && reopened.pinnedMedal == nil, "Pins persist and can be removed")
        expect(reopened.medals == store.medals && reopened.newMedals.isEmpty, "Restart reconstructs medals silently")
        expect(reopened.journal.vault == store.journal.vault && reopened.journal.bottles == store.journal.bottles && reopened.journal.journalNotes == store.journal.journalNotes, "Vault records and notes persist across launches")

        // MARK: Backup schema 3
        let archive = try JournalBackup.make(from: store.journal, now: now)
        expect(archive.schemaVersion == 3, "Backups are written as schema 3")
        let data = try archive.encoded(now: now)
        let decoded = try JournalBackup.decode(data, now: now)
        let restored = try decoded.restoring(into: Journal(), now: now)
        expect(restored.pinnedMedalID == "notes1", "Backups retain the chosen medal")
        expect(JournalMedals(restored) == store.medals, "Backups retain the entire medal collection")
        expect(restored.vaultVials == store.journal.vaultVials && restored.bacWaterBottles == store.journal.bacWaterBottles && restored.notes == store.journal.notes, "Schema 3 round-trips vials, bottles and notes")

        // Account backup: the whole journal is encoded as JSON, decoded, then validated.
        let cloud = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(store.journal))
        _ = try JournalBackup.make(from: cloud, now: now)
        expect(cloud.vaultVials == store.journal.vaultVials && cloud.bacWaterBottles == store.journal.bacWaterBottles && cloud.notes == store.journal.notes, "The account backup encoding round-trips Vault records")

        let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        func edited(_ change: (inout [String: Any], inout [String: Any]) -> Void) throws -> Data {
            var envelope = raw, content = raw["content"] as! [String: Any]
            change(&envelope, &content); envelope["content"] = content
            return try JSONSerialization.data(withJSONObject: envelope)
        }
        rejects("an invalid medal identifier") { _ = try JournalBackup.decode(try edited { _, content in content["pinnedMedalID"] = "unknown id" }, now: now) }
        // A schema 2 archive, as written before the Vault, imports with empty Vault arrays.
        let schema2 = try edited { envelope, content in
            envelope["schemaVersion"] = 2
            content["pinnedMedalID"] = nil
            content["vaultVials"] = nil; content["bacWaterBottles"] = nil; content["notes"] = nil
        }
        let old = try JournalBackup.decode(schema2, now: now).restoring(into: Journal(), now: now)
        expect(old.vault.isEmpty && old.bottles.isEmpty && old.journalNotes.isEmpty && old.protocolLogs.count == store.journal.protocolLogs.count, "A schema 2 backup imports with an empty Vault")
        let legacyJournal = try JSONDecoder().decode(Journal.self, from: JSONSerialization.data(withJSONObject: ["version": 1, "hasOnboarded": true, "name": "", "companionName": "Pip", "routines": [], "checkIns": [], "milestones": [], "weights": [], "weightUnit": "kg", "showWeight": false, "accessory": "leaf", "unlockedAccessories": ["leaf"], "hasSampleData": false, "startDate": 0]))
        expect(legacyJournal.vaultVials == nil && legacyJournal.notes == nil, "A journal file saved before the Vault decodes unchanged")

        rejects("Vault records in a schema 2 archive") { _ = try JournalBackup.decode(try edited { envelope, _ in envelope["schemaVersion"] = 2 }, now: now) }
        rejects("a future schema") { _ = try JournalBackup.decode(try edited { envelope, _ in envelope["schemaVersion"] = 4 }, now: now) }
        func rejectVial(_ name: String, _ change: @escaping (inout [String: Any]) -> Void) {
            rejects(name) { _ = try JournalBackup.decode(try edited { _, content in
                var list = content["vaultVials"] as! [[String: Any]]; change(&list[0]); content["vaultVials"] = list
            }, now: now) }
        }
        rejectVial("an unknown vial field") { $0["concentration"] = 5 }
        rejectVial("a missing vial field") { $0["labelUnit"] = nil }
        rejectVial("an unknown vial state") { $0["state"] = "empty" }
        rejectVial("an unknown vial colour") { $0["color"] = "chartreuse" }
        rejectVial("a remaining amount above the mixed total") { $0["remainingML"] = 99 }
        rejectVial("a future addition date") { $0["addedKey"] = future }
        rejects("a duplicate vial ID") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["vaultVials"] as! [[String: Any]]; list[1]["id"] = list[0]["id"]; content["vaultVials"] = list
        }, now: now) }
        rejects("a vial sharing a dose's ID") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["vaultVials"] as! [[String: Any]]; list[0]["id"] = (content["doseLogs"] as! [[String: Any]])[0]["id"]; content["vaultVials"] = list
        }, now: now) }
        rejects("an unknown bottle field") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["bacWaterBottles"] as! [[String: Any]]; list[0]["suggestedML"] = 2; content["bacWaterBottles"] = list
        }, now: now) }
        rejects("an oversized bottle") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["bacWaterBottles"] as! [[String: Any]]; list[0]["sizeML"] = 5000; content["bacWaterBottles"] = list
        }, now: now) }
        rejects("too many vials") { _ = try JournalBackup.decode(try edited { _, content in
            let one = (content["vaultVials"] as! [[String: Any]])[0]
            content["vaultVials"] = (0...VaultVial.limit).map { _ in var copy = one; copy["id"] = UUID().uuidString; return copy }
        }, now: now) }
        rejects("a blank note") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["notes"] as! [[String: Any]]; list[0]["text"] = " "; content["notes"] = list
        }, now: now) }
        rejects("sample vials in a real archive") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["vaultVials"] as! [[String: Any]]; list[0]["isSample"] = true; content["vaultVials"] = list
        }, now: now) }

        // Price, date corrections, alert boundaries and preserved manual entries.
        expect(Vault.priceMinor(" 14,05 ") == 1405 && Vault.priceMinor("0.2") == 20 && Vault.priceMinor(".05") == 5,
               "Capture costs in hundredths with either decimal separator")
        expect([".", "-1", "0.009", "1e5", "1,20.50", "1000000"].allSatisfy { Vault.priceMinor($0) == nil },
               "Never round, truncate, or silently accept a malformed or oversized price")
        expect(!VaultDetails(priceMinor: 9).isValid && !VaultDetails(priceMinor: 1, currency: "XXX").isValid,
               "Prices always have a supported currency")
        expect(!Vault.validAlerts([VaultAlert(peptideName: "TAG", threshold: 2), VaultAlert(peptideName: "tag", threshold: 0)]),
               "Duplicate alert names can't cause redundant alerts")
        let shelfURL = directory.appendingPathComponent("activity")
        let shelf = JournalStore(directory: shelfURL, arguments: [], clearCredentials: {})
        let price = VaultDetails(lot: "ABC", priceMinor: 1005, currency: "GBP")
        expect(shelf.addVials(peptideName: "Test", count: 2, labelAmount: 1, unit: .mg, addedKey: yesterday, details: price),
               "Price is recorded once per container in a sealed group")
        expect(shelf.addBottles(count: 1, sizeML: 2, addedKey: yesterday, details: VaultDetails(priceMinor: 500, currency: "USD")),
               "BAC water can be priced in a different currency")
        let vialID = shelf.journal.vault[0].id
        let bottleID = shelf.journal.bottles[0].id
        expect(!shelf.setVaultAlert(for: "Test", threshold: -1) && !shelf.setVaultAlert(for: "Test", threshold: 501),
               "Thresholds are bounded by Vault capacity")
        shelf.error = nil
        expect(shelf.setVaultAlert(for: "TEST", threshold: 1) && shelf.journal.lowStockAlerts.isEmpty, "Count across all lots, case insensitively")
        expect(shelf.mixVial(vialID, bacWaterAddedML: 1, mixedKey: yesterday, discardByKey: nil)
               && shelf.updateRemaining(vialID: vialID, ml: 0.8) && shelf.updateRemaining(vialID: vialID, ml: 0.5)
               && shelf.journal.lowStockAlerts.isEmpty, "Mixing or editing liquid never deducts a vial")
        expect(shelf.finishVial(vialID) && shelf.journal.lowStockAlerts.count == 1, "Threshold is inclusive")
        expect(shelf.finishBottle(bottleID) && shelf.editUsedUpDate(id: bottleID, isVial: false, dayKey: yesterday)
               && shelf.bottle(bottleID)?.finishedKey == yesterday, "BAC used-up date can be backfilled")
        expect(!shelf.editUsedUpDate(id: vialID, isVial: true, dayKey: future)
               && !shelf.editUsedUpDate(id: vialID, isVial: true, dayKey: ProtocolSchedule.key(yesterday, adding: -1)!),
               "An archive correction cannot predate the container's start or be in the future")
        shelf.error = nil
        expect(shelf.editUsedUpDate(id: vialID, isVial: true, dayKey: yesterday)
               && shelf.vial(vialID)?.finishedKey == yesterday && shelf.vial(vialID)?.remainingML == 0.5, "Date corrections preserve manual amounts")
        expect(shelf.journal.vaultSpending == ["GBP": 2010, "USD": 500], "Totals include used-up items and never combine currencies")
        var withSample = shelf.journal
        withSample.vaultVials?[1].isSample = true
        expect(withSample.vaultSpending["GBP"] == 1005 && withSample.lowStockAlerts.first?.count(in: withSample) == 0,
               "Sample prices and inventory stay out of personal totals")
        let beforeRestore = VaultActivity.entries(in: shelf.journal)
        expect(beforeRestore.filter { $0.cost != nil }.count == 3 && beforeRestore.allSatisfy { $0.month == $0.dayKey.prefix(7) },
               "Only purchases show cost and every event groups by its own month")
        let vialEvents = beforeRestore.filter { $0.containerID == vialID }
        expect(!vialEvents.isEmpty && vialEvents.allSatisfy { $0.matches("Lot ABC") && $0.matches($0.shortID) && $0.isVial && $0.name == "Test" },
               "Activity retains searchable lot and ID without putting them in the title")
        var sameDay = shelf.journal
        for index in sameDay.vaultVials?.indices ?? 0..<0 { sameDay.vaultVials?[index].addedKey = yesterday }
        let oneDay = VaultActivity.entries(in: sameDay).filter { $0.dayKey == yesterday && $0.isVial }
        let lastEvent = oneDay.lastIndex { !$0.id.hasSuffix(".added") }, firstAdded = oneDay.firstIndex { $0.id.hasSuffix(".added") }
        expect(lastEvent != nil && firstAdded != nil && lastEvent! < firstAdded!,
               "Newest first within a day too: mixing or finishing a vial sits above adding it")
        expect(beforeRestore.contains { $0.containerID == bottleID && !$0.isVial && $0.cost != nil && $0.matches("bottle added") },
               "Bottle purchases link to their own container")
        var months = shelf.journal
        months.bacWaterBottles?[0].addedKey = "2024-12-31"
        months.vaultVials?[0].addedKey = "2025-01-01"
        months.vaultVials?[1].addedKey = "2024-01-01"
        expect(months.vaultSpending(inMonthOf: "2025-01-31") == ["GBP": 1005]
               && months.vaultSpending(inMonthOf: "2024-12-01") == ["USD": 500]
               && months.vaultSpending(inMonthOf: "2025-02-02").isEmpty, "Spending uses the added month, year and currency")
        expect(beforeRestore.filter { $0.detail.contains("Amount updated") }.count == 2
               && beforeRestore.filter { $0.detail == "Used up" && $0.dayKey == yesterday }.count == 2,
               "Activity retains successive manual amounts and corrected used-up dates")
        expect(shelf.restoreVial(vialID) && shelf.journal.lowStockAlerts.isEmpty && shelf.vial(vialID)?.history?.last?.kind == .restored,
               "Restoring stock clears the alert and records the restoration")
        expect(!shelf.editUsedUpDate(id: vialID, isVial: true, dayKey: today), "Stale date corrections cannot alter restored stock")
        shelf.error = nil
        let reopenedShelf = JournalStore(directory: shelfURL, arguments: [], clearCredentials: {})
        expect(reopenedShelf.journal.vaultAlerts == shelf.journal.vaultAlerts && reopenedShelf.journal.vault == shelf.journal.vault,
               "Alerts, costs and history persist locally")
        let savedShelf = try JournalBackup.make(from: shelf.journal).encoded()
        let restoredShelf = try JournalBackup.decode(savedShelf).restoring(into: Journal())
        expect(restoredShelf.vaultAlerts == shelf.journal.vaultAlerts && restoredShelf.vault == shelf.journal.vault
               && restoredShelf.vaultSpending == shelf.journal.vaultSpending, "Activity, spending and stock thresholds survive archive round-trip")
        expect(shelf.setVaultAlert(for: "Test", threshold: nil) && shelf.journal.vaultAlerts == nil, "Disabling removes the rule")
        expect(shelf.removeVial(vialID) && shelf.journal.vaultSpending["GBP"] == 1005, "Removal drops the item's cost")
        var longHistory: [VaultChange]?
        for index in 0...VaultChange.limit {
            VaultChange.append(.init(dayKey: today, kind: .amount, remainingML: Double(index)), to: &longHistory)
        }
        expect(longHistory?.count == VaultChange.limit && longHistory?.first?.remainingML == 1,
               "History is bounded and drops the oldest change first")
        rejects("invalid manual change in archive") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["vaultVials"] as! [[String: Any]]
            list[0]["history"] = [["kind": "amount", "dayKey": yesterday, "remainingML": -1]]
            content["vaultVials"] = list
        }, now: now) }
        rejects("oversized alert threshold") { _ = try JournalBackup.decode(try edited { _, content in
            content["vaultAlerts"] = [["peptideName": "Test", "threshold": 12345]]
        }, now: now) }

        // Batch identity and opt-in traceability, independent of stock amounts.
        let detail = VaultDetails(lot: " L-1 ", source: "Private source", location: "Shelf B", certificate: "ABC")
        expect(VaultDetails(lot: " ").normalized == nil && !VaultDetails(lot: "x\ny").isValid, "Empty and multiline metadata are handled explicitly")
        expect(!store.addBottles(count: 1, sizeML: 1, addedKey: today, details: VaultDetails(location: String(repeating: "a", count: 81))), "Metadata is bounded before writing")
        store.error = nil
        expect(store.addVials(peptideName: peptide.name, count: 2, labelAmount: 10, unit: .mg, addedKey: today, details: detail), "Bulk entry carries provenance")
        let lotVials = Array(store.journal.vault.suffix(2))
        var other = lotVials[0]
        other.id = UUID()
        other.details?.lot = "L-2"
        expect(Vault.vialGroups(lotVials + [other]).map(\.count).sorted() == [1, 2], "Separate lots never mix")
        other.details = lotVials[0].details
        other.note = "Different"
        expect(Vault.vialGroups(lotVials + [other]).count == 2, "Distinct notes survive grouping")
        expect(lotVials[0].matches("l-1") && lotVials[0].matches("private") && lotVials[0].matches("ABC") && !lotVials[0].matches("L-2"), "Case-insensitive trace lookup")
        expect(store.updateStock(.vials(lotVials), details: detail, note: " New label "), "Sealed group supports corrections")
        expect(store.journal.vault.suffix(2).allSatisfy { $0.note == "New label" } && store.vial(first)?.note != "New label", "Only chosen items were changed")
        expect(!store.updateStock(.vials(lotVials), details: VaultDetails(), note: ""), "Stale group cannot overwrite corrections")
        store.error = nil
        let linkedID = lotVials[0].id
        extra.vialID = linkedID
        expect(store.journal.linkableVials(for: peptide, on: today).contains { $0.id == linkedID }, "Sealed stock already on hand can be linked")
        expect(store.saveDose(extra) && store.journal.protocolLogs.last?.vialID == linkedID, "Can link a sealed vial")
        let sealedCopy = try JournalBackup.decode(JournalBackup.make(from: store.journal, now: now).encoded(now: now), now: now).restoring(into: Journal(), now: now)
        expect(sealedCopy.protocolLogs.last?.vialID == linkedID && sealedCopy.vault == store.journal.vault, "A dose linked to a sealed vial survives a backup")
        store.error = nil
        expect(store.mixVial(linkedID, bacWaterAddedML: 2, mixedKey: today, discardByKey: tomorrow), "Mix retains lot")
        expect(store.vial(linkedID)?.details?.lot == "L-1", "Batch fields are normalized")
        expect(!store.journal.linkableVials(for: peptide, on: yesterday).contains { $0.id == linkedID }, "Dates before the vial was added are excluded")
        var wrong = peptide
        wrong.id = UUID(); wrong.name = "Other"
        expect(store.journal.linkableVials(for: wrong, on: today).isEmpty, "Different peptide excluded")
        var standaloneVial = mixed
        standaloneVial.peptideID = UUID()
        expect(store.journal.matches(standaloneVial, peptide: peptide), "Vials saved before protocol creation are matched by exact name")
        let supplies = store.journal.vault
        expect(store.saveDose(extra) && store.journal.vault == supplies, "Explicit links never change amounts")
        expect(store.finishVial(linkedID) && store.journal.protocolLogs.last?.vialID == linkedID, "Finished vials retain links")
        expect(!store.journal.linkableVials(for: peptide, on: tomorrow).contains { $0.id == linkedID }, "Cannot link after finishing")
        expect(store.restoreVial(linkedID) && store.updateMixedVial(id: linkedID, labelAmount: nil, labelUnit: nil, mixedDate: nil, bacWaterML: nil, discardDate: nil, note: "", details: VaultDetails(lot: "Corrected")), "Existing metadata editable")
        expect(store.vial(linkedID)?.details?.lot == "Corrected", "A corrected lot appears on its linked record")
        expect(store.addBottles(count: 2, sizeML: 30, addedKey: yesterday, details: detail), "Sealed bottle metadata")
        expect(Vault.bottleGroups(store.journal.bottles).count == 2, "Bottles split by batch even at same size and date")
        let taggedStock = Array(store.journal.bottles.suffix(2))
        expect(store.updateStock(.bottles(taggedStock), details: detail, note: "Bottle lot"), "Bottle group supports corrections")
        expect(store.journal.bottles.suffix(2).allSatisfy { $0.note == "Bottle lot" }, "All bottles updated together")
        let taggedBottle = store.journal.bottles.last!
        expect(taggedBottle.matches("Shelf B") && store.openBottle(taggedBottle.id, openedKey: today, discardByKey: nil), "Search open bottle by location")
        expect(store.updateOpenBottle(id: taggedBottle.id, openedDate: nil, discardDate: nil, note: "", details: VaultDetails(lot: "B2")), "Edit open bottle lot")
        let linkedData = try JournalBackup.make(from: store.journal, now: now).encoded(now: now)
        let copy = try JournalBackup.decode(linkedData, now: now).restoring(into: Journal(), now: now)
        expect(copy.protocolLogs.last?.vialID == linkedID && copy.vault == store.journal.vault && copy.bottles == store.journal.bottles, "Strict archive retains links and metadata")
        let reloaded = JournalStore(directory: directory, arguments: [], clearCredentials: {})
        expect(reloaded.journal.protocolLogs.last?.vialID == linkedID && reloaded.journal.vault == copy.vault, "Links persist across launches")
        rejectVial("unknown nested metadata") { $0["details"] = ["lot":"", "source":"", "location":"", "certificate":"", "unknown":""] }
        rejects("dangling vial reference") { _ = try JournalBackup.decode(try edited { _, content in
            var list = content["doseLogs"] as! [[String: Any]]; list[0]["vialID"] = UUID().uuidString; content["doseLogs"] = list
        }, now: now) }
        extra.status = .skipped
        expect(store.saveDose(extra) && store.journal.protocolLogs.last?.vialID == nil && store.journal.protocolLogs.last?.amount == nil, "Skipping clears provenance and taken amount")
        extra.status = .taken
        expect(store.saveDose(extra) && store.removeVial(linkedID) && store.journal.protocolLogs.last?.vialID == nil && store.journal.protocolLogs.last?.id == extra.id, "Deletion clears only the reference")
        _ = try JournalBackup.make(from: store.journal, now: now)

        // Undo puts a removed record back as it was, even when its vial was mixed on a later day.
        expect(store.addVials(peptideID: peptide.id, count: 1, labelAmount: 5, unit: .mg, addedKey: yesterday), "A sealed vial from yesterday")
        var earlier = DoseLog(peptideID: peptide.id, dayKey: yesterday, takenAt: now.addingTimeInterval(-86_400), amount: 250, unit: .mcg)
        earlier.vialID = store.journal.vault.last!.id
        expect(store.saveDose(earlier) && store.mixVial(earlier.vialID!, bacWaterAddedML: 2, mixedKey: today, discardByKey: tomorrow), "Logged while sealed, then mixed a day later")
        expect(store.removeDose(earlier.id) && !store.saveDose(earlier) && store.saveDose(earlier, restoring: true) && store.journal.protocolLogs.last == earlier, "Undo restores a record whose vial has been mixed since")

        // MARK: Sample data
        let sample = Journal.sample(now: now)
        expect(sample.vault.filter { $0.state == .mixed }.count == 2 && sample.vault.filter { $0.state == .unmixed }.count == 5
               && sample.vault.filter { $0.state == .finished }.count == 4, "The sample has 2 mixed, 5 unmixed and 4 used-up vials")
        expect(sample.bottles.filter { $0.state == .open }.count == 1 && sample.bottles.filter { $0.state == .unopened }.count == 2, "The sample has 1 open and 2 unopened bottles")
        expect(!sample.journalNotes.isEmpty && sample.weights.count >= 2, "The sample has standalone notes and a weight trend")
        let sampleLinks = sample.protocolLogs.compactMap { log in log.vialID.flatMap { id in sample.vault.first { $0.id == id } }.map { (log, $0) } }
        expect(!sampleLinks.isEmpty && sampleLinks.allSatisfy { log, vial in
            log.isSample && log.status == .taken && vial.peptideID == log.peptideID && (vial.mixedKey ?? "~") <= log.dayKey && log.dayKey <= (vial.finishedKey ?? "~")
        }, "Sample doses only link to the sample vial that was open that day")
        expect(sample.vault.allSatisfy(\.isSample) && sample.bottles.allSatisfy(\.isSample) && sample.journalNotes.allSatisfy(\.isSample), "Every sample Vault record and note is labelled")
        expect(sample.vault.allSatisfy { $0.isValid(now: now) } && sample.bottles.allSatisfy { $0.isValid(now: now) } && sample.journalNotes.allSatisfy { $0.isValid(now: now) }, "Sample Vault records are valid")
        expect(sample.protocolLogs.filter { $0.status == .taken }.allSatisfy { $0.spot != nil && $0.site == $0.spot?.legacySite }, "Sample doses carry an exact spot for the 3D heat map")
        _ = try JournalBackup.make(from: sample, now: now)
        expect(sample.hasSampleData, "A journal with sample records is flagged")
        let sampleDirectory = directory.appendingPathComponent("sample", isDirectory: true)
        let sampleStore = JournalStore(directory: sampleDirectory, arguments: [], clearCredentials: {})
        sampleStore.journal = sample
        expect(!sampleStore.pinMedal("days1"), "Sample awards cannot be pinned")
        expect(sampleStore.saveNote(standalone) && sampleStore.newMedals.isEmpty, "No award announcement in sample journals")
        expect(sampleStore.persist() && sampleStore.clearJournal(), "A sample journal can be cleared")
        expect(sampleStore.journal.vault.isEmpty && sampleStore.journal.bottles.isEmpty && sampleStore.journal.journalNotes.isEmpty, "Clearing sample data removes Vault records and notes too")

        expect(sampleStore.medals.earned.isEmpty, "Clearing a journal also clears earned medals")
        expect(sampleStore.saveNote(standalone) && sampleStore.newMedals.map(\.id) == ["days1", "notes1"], "One save can earn two medals")
        expect(sampleStore.pinMedal("days1"), "A first personal medal can be worn")
        expect(sampleStore.removeNote(standalone.id) && sampleStore.newMedals.isEmpty && sampleStore.medals.earned.isEmpty, "Undo immediately withdraws the celebration and credit")

        expect(sampleStore.pinnedMedal == nil, "A pin cannot display a withdrawn medal")
        sampleStore.journal.setupProfile = SetupDraft.example(at: .paywall)
        sampleStore.journal.showWeight = true
        expect(sampleStore.addWeight(value: 80, unit: .kg, date: now) && sampleStore.newMedals.map(\.id) == ["goal100"], "Crossing several weight milestones celebrates just the furthest one")
        expect(sampleStore.pinMedal("goal100"), "Personal goal can be pinned")
        sampleStore.journal.showWeight = false
        expect(sampleStore.pinnedMedal == nil && sampleStore.newMedals.isEmpty, "Hiding weight removes personal goal surfaces immediately")
        sampleStore.journal.showWeight = true
        sampleStore.removeWeight(sampleStore.journal.weights[0].id)
        expect(sampleStore.pinnedMedal == nil && sampleStore.medals.earned.isEmpty, "Removing a mistaken reading removes its milestones")

        print("PASS: \(checks) vault checks")
    }
}
