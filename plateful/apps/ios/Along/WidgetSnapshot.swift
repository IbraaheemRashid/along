import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One scheduled dose row shown in the Home Screen widget.
struct AlongWidgetDose: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var amount: String?
    var timeLabel: String
    var isLogged: Bool
}

/// Lightweight, privacy-aware snapshot written by Along and read by AlongWidgetExtension.
struct AlongWidgetSnapshot: Codable, Equatable, Sendable {
    var updatedAt: Date
    var dayKey: String
    var recordedToday: Int
    var scheduledToday: Int
    var nextDoseName: String?
    var nextDoseAmount: String?
    var nextDoseTime: Date?
    var nextDoseDayLabel: String?
    var upcomingToday: [AlongWidgetDose]
    var isSample: Bool

    var progressFraction: Double? {
        guard scheduledToday > 0 else { return nil }
        return min(1, Double(recordedToday) / Double(scheduledToday))
    }

    var isAllRecordedToday: Bool {
        scheduledToday > 0 && recordedToday >= scheduledToday
    }

    private static func civilDayKey(for date: Date, calendar: Calendar) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return "" }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Reconciles a persisted snapshot against the current clock so midnight rollover
    /// never shows yesterday's "Done" or past doses on a fresh calendar day.
    func resolved(for now: Date, calendar: Calendar = .current) -> AlongWidgetSnapshot {
        let todayKey = Self.civilDayKey(for: now, calendar: calendar)
        guard !dayKey.isEmpty, dayKey != todayKey else { return self }
        var copy = self
        copy.dayKey = ""
        copy.recordedToday = 0
        copy.scheduledToday = 0
        copy.upcomingToday = []
        if let nextTime = copy.nextDoseTime {
            if nextTime <= now {
                copy.nextDoseName = nil
                copy.nextDoseAmount = nil
                copy.nextDoseTime = nil
                copy.nextDoseDayLabel = nil
            } else {
                let nextKey = Self.civilDayKey(for: nextTime, calendar: calendar)
                if nextKey == todayKey {
                    copy.nextDoseDayLabel = "Today"
                } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                          nextKey == Self.civilDayKey(for: tomorrow, calendar: calendar) {
                    copy.nextDoseDayLabel = "Tomorrow"
                }
            }
        }
        return copy
    }

    /// Compares user-visible content ignoring `updatedAt` so repeated syncs do not
    /// trigger redundant WidgetKit timeline reloads.
    func hasSameContent(as other: AlongWidgetSnapshot) -> Bool {
        dayKey == other.dayKey
            && recordedToday == other.recordedToday
            && scheduledToday == other.scheduledToday
            && nextDoseName == other.nextDoseName
            && nextDoseAmount == other.nextDoseAmount
            && nextDoseTime == other.nextDoseTime
            && nextDoseDayLabel == other.nextDoseDayLabel
            && upcomingToday == other.upcomingToday
            && isSample == other.isSample
    }

    static func empty(now: Date = .now) -> AlongWidgetSnapshot {
        AlongWidgetSnapshot(
            updatedAt: now,
            dayKey: "",
            recordedToday: 0,
            scheduledToday: 0,
            nextDoseName: nil,
            nextDoseAmount: nil,
            nextDoseTime: nil,
            nextDoseDayLabel: nil,
            upcomingToday: [],
            isSample: false
        )
    }

    /// Fictional sample data used strictly for WidgetKit gallery previews and placeholders.
    /// Uses neutral non-prescriptive placeholder labels with no numeric doses.
    static func placeholder(now: Date = .now, calendar: Calendar = .current) -> AlongWidgetSnapshot {
        let evening = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: now) ?? now.addingTimeInterval(3600)
        let morning = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: now) ?? now
        let night = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: now) ?? evening.addingTimeInterval(3600)
        let morningText = morning.formatted(date: .omitted, time: .shortened)
        let eveningText = evening.formatted(date: .omitted, time: .shortened)
        let nightText = night.formatted(date: .omitted, time: .shortened)
        return AlongWidgetSnapshot(
            updatedAt: now,
            dayKey: "",
            recordedToday: 1,
            scheduledToday: 3,
            nextDoseName: "Example protocol",
            nextDoseAmount: nil,
            nextDoseTime: evening,
            nextDoseDayLabel: "Today",
            upcomingToday: [
                AlongWidgetDose(id: "sample-1", name: "Morning entry", amount: nil, timeLabel: morningText, isLogged: true),
                AlongWidgetDose(id: "sample-2", name: "Example protocol", amount: nil, timeLabel: eveningText, isLogged: false),
                AlongWidgetDose(id: "sample-3", name: "Evening entry", amount: nil, timeLabel: nightText, isLogged: false),
            ],
            isSample: true
        )
    }
}

/// Shared UserDefaults bridge between Along and AlongWidgetExtension.
/// Falls back cleanly to `.standard` in unsigned simulator builds where the App Group
/// container is unavailable.
enum AlongWidgetStore {
    static let appGroupID = "group.dev.along.prototype"
    static let snapshotKey = "along.widget.snapshot.v1"

    private static let syncQueue = DispatchQueue(label: "dev.along.widget.sync", qos: .utility)

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static func load() -> AlongWidgetSnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(AlongWidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: AlongWidgetSnapshot) {
        if let existing = load(), existing.hasSameContent(as: snapshot) {
            return
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
        reloadTimelines()
    }

    static func clear() {
        syncQueue.async {
            guard defaults.object(forKey: snapshotKey) != nil else { return }
            defaults.removeObject(forKey: snapshotKey)
            reloadTimelines()
        }
    }

    fileprivate static func saveAsync(_ snapshot: AlongWidgetSnapshot) {
        syncQueue.async {
            save(snapshot)
        }
    }

    private static func reloadTimelines() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

#if !WIDGET_EXTENSION
extension AlongWidgetSnapshot {
    static func build(from journal: Journal, referenceDate: Date = .now, timeZone: TimeZone = .current,
                      hasPlus: Bool = true) -> AlongWidgetSnapshot {
        let dayKey = DayIdentity.key(for: referenceDate, timeZone: timeZone) ?? ""
        let peptides = AlongPlus.scheduled(journal.protocolPeptides, hasPlus: hasPlus, today: dayKey)
        let logs = journal.protocolLogs

        let todaySlots = dayKey.isEmpty
            ? []
            : ProtocolSchedule.slots(on: dayKey, peptides: peptides, logs: logs).filter { !$0.isExtra }
        let scheduledToday = todaySlots.count
        let recordedToday = todaySlots.filter { $0.log != nil }.count

        let next = ProtocolSchedule.nextDose(after: referenceDate, peptides: peptides, logs: logs, timeZone: timeZone)
        let nextDoseDayLabel: String? = next.map { item in
            if item.slot.dayKey == dayKey {
                return "Today"
            }
            if !dayKey.isEmpty, ProtocolSchedule.key(dayKey, adding: 1) == item.slot.dayKey {
                return "Tomorrow"
            }
            return DayIdentity.formatted(
                key: item.slot.dayKey,
                rawDate: item.at,
                style: .dateTime.weekday(.abbreviated).month(.abbreviated).day()
            )
        }

        // Keep up to 3 doses for today. When more than 3 are scheduled, favour
        // remaining unlogged slots first while preserving chronological order.
        let selectedIndices: [Int]
        if todaySlots.count <= 3 {
            selectedIndices = Array(todaySlots.indices)
        } else {
            let unlogged = todaySlots.indices.filter { todaySlots[$0].log == nil }
            let logged = todaySlots.indices.filter { todaySlots[$0].log != nil }
            selectedIndices = Array((unlogged + logged).prefix(3)).sorted()
        }

        let upcomingToday = selectedIndices.map { index -> AlongWidgetDose in
            let slot = todaySlots[index]
            return AlongWidgetDose(
                id: slot.id,
                name: slot.peptide.name,
                amount: slot.log?.amountText ?? slot.peptide.amountText,
                timeLabel: slot.time?.text ?? "",
                isLogged: slot.log != nil
            )
        }

        return AlongWidgetSnapshot(
            updatedAt: referenceDate,
            dayKey: dayKey,
            recordedToday: recordedToday,
            scheduledToday: scheduledToday,
            nextDoseName: next?.slot.peptide.name,
            nextDoseAmount: next?.slot.peptide.amountText,
            nextDoseTime: next?.at,
            nextDoseDayLabel: nextDoseDayLabel,
            upcomingToday: upcomingToday,
            isSample: journal.hasSampleData || journal.isDesignPreview == true
        )
    }
}

extension AlongWidgetStore {
    static func sync(journal: Journal, referenceDate: Date = .now, timeZone: TimeZone = .current, hasPlus: Bool = true) {
        let snapshot = AlongWidgetSnapshot.build(from: journal, referenceDate: referenceDate, timeZone: timeZone, hasPlus: hasPlus)
        saveAsync(snapshot)
    }
}
#endif
