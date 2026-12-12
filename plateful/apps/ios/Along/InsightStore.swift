import Foundation

extension JournalStore {
    @discardableResult func saveFeeling(_ entry: FeelingEntry) -> Bool {
        guard entry.isValid(), entry.dayKey <= todayKey else { error = "Check the date and ratings."; return false }
        var list = (journal.feelings ?? []).filter { $0.id != entry.id }
        guard list.count < JournalBackup.maximumRecords else { error = "Your check-in history is full."; return false }
        list.append(entry)
        return recordEntry { $0.feelings = list }
    }

    func removeFeeling(_ key: String) -> Bool {
        updateJournal { $0.feelings?.removeAll { $0.dayKey == key } }
    }

    func startPlan(_ plan: WeightPlan) -> Bool {
        let plans = journal.weightPlans ?? []
        guard !journal.hasSampleData, plan.isValid(), plan.startKey <= todayKey,
              plans.count < 500, !plans.contains(where: { $0.id == plan.id }),
              plans.last.map({ $0.startKey <= plan.startKey }) ?? true else {
            error = "Check the start date and values for this goal."
            return false
        }
        return updateJournal { value in
            if value.pinnedMedalID?.hasPrefix("goal") == true { value.pinnedMedalID = nil }
            value.weightPlans = plans + [plan]
            value.showWeight = true
        }
    }

    func importHealthWeights(_ entries: [WeightEntry]) -> Bool {
        guard !journal.hasSampleData, journal.isDesignPreview != true else { return false }
        let incoming = WeightImport.candidates(entries, journal: journal)
        guard !incoming.isEmpty, journal.weights.count + incoming.count <= JournalBackup.maximumRecords else {
            error = "No new weigh-ins could be added. Check the date range and journal capacity."
            return false
        }
        return updateJournal { value in
            value.weights.append(contentsOf: incoming)
            value.showWeight = true
        }
    }
}
