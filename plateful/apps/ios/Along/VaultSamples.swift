import Foundation

extension Journal {
    /// Fictional Vault records, notes and weights for design review. Every
    /// record is flagged as a sample. Amounts are illustrative entries, not
    /// guidance: none is derived from a dose, and none suggests a volume.
    mutating func addSampleVault(now: Date = .now, calendar: Calendar = .current) {
        guard let today = DayIdentity.key(for: now, timeZone: calendar.timeZone) else { return }
        func day(_ offset: Int) -> String { ProtocolSchedule.key(today, adding: offset) ?? today }
        let list = protocolPeptides
        func vial(_ index: Int, label: Double, unit: DoseUnit, added: Int) -> VaultVial? {
            guard list.indices.contains(index) else { return nil }
            let peptide = list[index]
            return VaultVial(peptideID: peptide.id, peptideName: peptide.name, color: peptide.color, labelAmount: label,
                             labelUnit: unit, addedKey: day(added), isSample: true)
        }
        func mixed(_ base: VaultVial?, on offset: Int, water: Double, left: Double, discard: Int?) -> VaultVial? {
            guard var item = base else { return nil }
            item.state = .mixed; item.mixedKey = day(offset); item.bacWaterAddedML = water
            item.remainingML = left; item.remainingUpdatedAt = calendar.date(byAdding: .day, value: -1, to: now)
            item.discardByKey = discard.map(day)
            return item
        }
        func finished(_ base: VaultVial?, mixedOn: Int, water: Double, left: Double, on offset: Int) -> VaultVial? {
            guard var item = mixed(base, on: mixedOn, water: water, left: left, discard: nil) else { return nil }
            item.state = .finished; item.finishedKey = day(offset)
            return item
        }
        // Sample order: Tirzepatide (0), BPC-157 (1), GHK-Cu (2).
        var vials: [VaultVial?] = [
            mixed(vial(1, label: 10, unit: .mg, added: -20), on: -6, water: 2, left: 1.2, discard: 22),
            mixed(vial(0, label: 5, unit: .mg, added: -25), on: -18, water: 2, left: 0.5, discard: 10),
            finished(vial(1, label: 10, unit: .mg, added: -40), mixedOn: -34, water: 2, left: 0, on: -7),
            finished(vial(1, label: 10, unit: .mg, added: -40), mixedOn: -48, water: 2, left: 0.1, on: -34),
            finished(vial(0, label: 5, unit: .mg, added: -60), mixedOn: -46, water: 2, left: 0, on: -19),
            finished(vial(2, label: 50, unit: .mg, added: -60), mixedOn: -50, water: 5, left: 0.2, on: -21),
        ]
        vials += (0..<3).map { _ in vial(1, label: 10, unit: .mg, added: -20) }
        vials += (0..<2).map { _ in vial(0, label: 5, unit: .mg, added: -25) }
        vaultVials = vials.compactMap { $0 }.map { item in
            var record = item
            if record.peptideName == "BPC-157", record.state != .finished {
                record.details = VaultDetails(lot: "A2219", location: "Box A")
            }
            return record
        }

        // Each fictional dose came from the vial that was open that day.
        if var logs = doseLogs {
            for index in logs.indices where logs[index].isSample && logs[index].status == .taken {
                let log = logs[index]
                logs[index].vialID = vault.first { vial in
                    vial.peptideID == log.peptideID && vial.mixedKey.map { $0 <= log.dayKey } == true && (vial.finishedKey.map { log.dayKey <= $0 } ?? true)
                }?.id
            }
            doseLogs = logs
        }

        var open = BacWaterBottle(sizeML: 30, addedKey: day(-27), isSample: true)
        open.details = VaultDetails(lot: "W031", location: "Box B")
        open.state = .open; open.openedKey = day(-20); open.remainingML = 18
        open.remainingUpdatedAt = calendar.date(byAdding: .day, value: -2, to: now); open.discardByKey = day(8)
        var used = BacWaterBottle(sizeML: 10, addedKey: day(-70), isSample: true)
        used.state = .finished; used.openedKey = day(-60); used.remainingML = 0; used.finishedKey = day(-21)
        bacWaterBottles = [open,
                           BacWaterBottle(sizeML: 30, addedKey: day(-27), isSample: true),
                           BacWaterBottle(sizeML: 10, addedKey: day(-10), isSample: true),
                           used]

        notes = [
            JournalNote(dateKey: day(-6), text: "Mixed a new BPC-157 vial. Batch #A2219.", isSample: true),
            JournalNote(dateKey: day(-2), text: "Slept well and felt rested.", peptideID: list.count > 1 ? list[1].id : nil, isSample: true),
            JournalNote(dateKey: day(-12), text: "Questions to bring to my next appointment.", isSample: true),
        ]

        if weights.isEmpty {
            let trend: [(Int, Double)] = [(-29, 84.0), (-26, 83.9), (-23, 84.0), (-20, 83.6), (-17, 83.5), (-14, 83.2),
                                          (-11, 83.3), (-8, 83.0), (-5, 82.9), (-2, 82.6), (0, 82.4)]
            weights = trend.compactMap { offset, kilograms in
                calendar.date(byAdding: .day, value: offset, to: now).map {
                    WeightEntry(date: $0, kilograms: kilograms, isSample: true, dateKey: DayIdentity.key(for: $0, timeZone: calendar.timeZone))
                }
            }
        }
        hasSampleData = true
    }
}
