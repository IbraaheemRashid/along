import Foundation

extension TrackedPeptide {
    var reminderSource: DoseReminderSource? {
        guard doseRemindersEnabled != false, !isPaused, schedule.isValid else { return nil }
        let cadence: DoseReminderSource.Cadence
        switch schedule.kind {
        case .unscheduled: return nil
        case .daily: cadence = .daily
        case .weekdays: cadence = .weekdays(schedule.weekdays)
        case .interval: cadence = .interval(days: schedule.intervalDays, startKey: startKey)
        }
        return DoseReminderSource(id: id.uuidString.lowercased(), name: name, amountText: amountText,
                                  cadence: cadence, times: schedule.sortedTimes.map { DoseReminderSource.Time(hour: $0.hour, minute: $0.minute) },
                                  startKey: startKey, excludedDays: (plannedBreaks ?? []).compactMap {
                                      $0.isValid ? $0.startKey...$0.endKey : nil
                                  })
    }

    var batchExpiryReminderSource: BatchExpiryReminderSource? {
        guard let batchExpiryKey, DayIdentity.isValid(batchExpiryKey) else { return nil }
        return BatchExpiryReminderSource(id: id.uuidString.lowercased(), name: name, expiryKey: batchExpiryKey)
    }
}

extension Journal {
    var batchExpiryReminderSources: [BatchExpiryReminderSource] {
        // One private reminder per civil day, even for a whole batch of containers.
        let days = vault.compactMap { $0.state == .mixed && !$0.isSample ? $0.discardByKey : nil }
            + bottles.compactMap { $0.state == .open && !$0.isSample ? $0.discardByKey : nil }
        return protocolPeptides.compactMap(\.batchExpiryReminderSource) + Set(days).sorted().map { day in
            BatchExpiryReminderSource(id: "vault.\(day)", name: "Vault", expiryKey: day, isVaultDate: true)
        }
    }
}

extension JournalStore {
    var reminderProfile: String { accountID == nil ? "device" : storageDirectory.lastPathComponent }

    func slot(for reminder: ReminderDestination) -> DoseSlot? {
        guard reminder.profile == reminderProfile, DayIdentity.isValid(reminder.dayKey), reminder.dayKey <= todayKey,
              let peptide = peptide(reminder.peptideID) else { return nil }
        let time = DoseTime(hour: reminder.minutes / 60, minute: reminder.minutes % 60)
        if let log = journal.protocolLogs.first(where: {
            $0.peptideID == peptide.id && $0.dayKey == reminder.dayKey && $0.scheduledTime == time
        }) {
            return DoseSlot(peptide: peptide, dayKey: log.dayKey, time: time, log: log)
        }
        return slots(on: reminder.dayKey).first { $0.peptide.id == peptide.id && $0.time == time }
    }

    var reminderSources: [DoseReminderSource] {
        let day = todayKey
        var answers: [UUID: [String: Set<Int>]] = [:]
        for log in journal.protocolLogs where log.dayKey >= day {
            if let time = log.scheduledTime {
                answers[log.peptideID, default: [:]][log.dayKey, default: []].insert(time.minutes)
            }
        }
        // Last night's reminder may still be on the Lock Screen, or snoozed past midnight.
        let recent = [ProtocolSchedule.key(day, adding: -1), day].compactMap { $0 }
        let open = recent.flatMap { slots(on: $0) }.filter { !$0.isExtra && $0.log == nil }
        return journal.protocolPeptides.compactMap { peptide in
            guard var source = peptide.reminderSource else { return nil }
            source.id = "\(reminderProfile)_\(source.id)"
            source.answeredMinutes = answers[peptide.id] ?? [:]
            for slot in open where slot.peptide.id == peptide.id {
                if let time = slot.time { source.openMinutes[slot.dayKey, default: []].insert(time.minutes) }
            }
            return source
        }
    }
}
