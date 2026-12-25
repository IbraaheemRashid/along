import Foundation

/// Master switch for dose reminders. Legacy daily/weekly fields still decode so
/// older preference files open, then map onto the single dose-reminder toggle.
struct ReminderPreferences: Codable, Equatable {
    var enabled = false
    var vaultDates = false
    /// Notifications say only that something is planned: no name, no amount.
    var isPrivate = false
    /// Legacy journal fields. Kept for decode compatibility only.
    var dailyEnabled = false
    var dailyHour = 9
    var dailyMinute = 0
    var weeklyEnabled = false
    var weeklyDay = 1
    var weeklyHour = 19
    var weeklyMinute = 0

    var isEnabled: Bool { enabled }
    var isValid: Bool {
        (0...23).contains(dailyHour) && (0...59).contains(dailyMinute)
            && (0...23).contains(weeklyHour) && (0...59).contains(weeklyMinute)
            && (1...7).contains(weeklyDay)
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vaultDates = try c.decodeIfPresent(Bool.self, forKey: .vaultDates) ?? false
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        dailyEnabled = try c.decodeIfPresent(Bool.self, forKey: .dailyEnabled) ?? false
        dailyHour = try c.decodeIfPresent(Int.self, forKey: .dailyHour) ?? 9
        dailyMinute = try c.decodeIfPresent(Int.self, forKey: .dailyMinute) ?? 0
        weeklyEnabled = try c.decodeIfPresent(Bool.self, forKey: .weeklyEnabled) ?? false
        weeklyDay = try c.decodeIfPresent(Int.self, forKey: .weeklyDay) ?? 1
        weeklyHour = try c.decodeIfPresent(Int.self, forKey: .weeklyHour) ?? 19
        weeklyMinute = try c.decodeIfPresent(Int.self, forKey: .weeklyMinute) ?? 0
        if let enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) {
            self.enabled = enabled
        } else {
            // Old files used daily/weekly toggles. Either one becomes the dose switch.
            self.enabled = dailyEnabled || weeklyEnabled
        }
    }

    enum CodingKeys: String, CodingKey {
        case enabled, vaultDates, isPrivate, dailyEnabled, dailyHour, dailyMinute, weeklyEnabled, weeklyDay, weeklyHour, weeklyMinute
    }

    static func suggestion(onboardingChoice: String? = nil, reflectionDay: Int? = nil) -> ReminderPreferences {
        var value = ReminderPreferences()
        if onboardingChoice == "Evening" { value.dailyHour = 19 }
        if let reflectionDay, (1...7).contains(reflectionDay) { value.weeklyDay = reflectionDay }
        // Setup asked for permission separately; the toggle stays off until Save.
        return value
    }
}

/// One peptide's reminder plan, without importing the full protocol model into
/// the isolated reminder test binary.
struct DoseReminderSource: Equatable {
    struct Time: Equatable {
        var hour: Int
        var minute: Int
        var minutes: Int { hour * 60 + minute }
    }

    enum Cadence: Equatable {
        case daily
        case weekdays(Set<Int>)
        case interval(days: Int, startKey: String)
    }

    var id: String
    var name: String
    var amountText: String?
    var cadence: Cadence
    var times: [Time]
    var answeredMinutes: [String: Set<Int>] = [:]
    /// Yesterday's and today's planned times that still have no record.
    var openMinutes: [String: Set<Int>] = [:]
    var startKey: String? = nil
    /// Civil date ranges cannot be represented by a repeating notification.
    var excludedDays: [ClosedRange<String>] = []
}

/// One tracked batch expiry. Fires a few one-shot reminders before the day —
/// tracking only, never dosing advice.
struct BatchExpiryReminderSource: Equatable {
    var id: String
    var name: String
    var expiryKey: String
    var isVaultDate = false
}

struct ReminderSchedule: Equatable, Identifiable {
    var id: String
    var title: String
    var body: String
    var dateComponents: DateComponents
    var repeats: Bool
    /// Dose reminders can be logged or snoozed from the notification itself.
    var isDose: Bool { id.hasPrefix(ReminderPlanner.idPrefix) }

    /// When this next goes off, for listing what's coming up.
    func nextDate(after now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard repeats else { return calendar.date(from: dateComponents).flatMap { $0 > now ? $0 : nil } }
        return calendar.nextDate(after: now, matching: dateComponents, matchingPolicy: .nextTime)
    }

    init(id: String, title: String, body: String, weekday: Int? = nil, year: Int? = nil, month: Int? = nil, day: Int? = nil,
         hour: Int, minute: Int, repeats: Bool) {
        self.id = id
        self.title = title
        self.body = body
        self.repeats = repeats
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.weekday = weekday
        components.hour = hour
        components.minute = minute
        self.dateComponents = components
    }
}

/// Only identifiers issued for an owned journal may open a dose.
struct ReminderDestination: Equatable {
    let profile: String
    let peptideID: UUID
    let minutes: Int
    let dayKey: String

    init?(identifier: String, deliveredAt: Date, calendar: Calendar = .current) {
        guard let prefix = [ReminderPlanner.idPrefix, ReminderPlanner.snoozePrefix].first(where: identifier.hasPrefix) else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: ".")
        guard parts.count == 3 else { return nil }
        let owner = parts[0].split(separator: "_")
        guard owner.count == 2, let id = UUID(uuidString: String(owner[1])),
              let minutes = Int(parts[2]), (0..<1440).contains(minutes) else { return nil }
        self.profile = String(owner[0])
        self.peptideID = id
        self.minutes = minutes
        let components: DateComponents
        if parts[1].first == "i" {
            let fields = parts[1].dropFirst().split(separator: "-")
            guard fields.count == 3, let y = Int(fields[0]), let m = Int(fields[1]), let d = Int(fields[2]),
                  (1900...9999).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
            components = DateComponents(year: y, month: m, day: d)
        } else {
            guard parts[1] == "daily" || (1...7).contains(where: { parts[1] == "w\($0)" }) else { return nil }
            components = calendar.dateComponents([.year, .month, .day], from: deliveredAt)
        }
        guard let year = components.year, let month = components.month, let day = components.day else { return nil }
        dayKey = String(format: "%04d-%02d-%02d", year, month, day)
    }

    init(profile: String, peptideID: UUID, minutes: Int, dayKey: String) {
        self.profile = profile
        self.peptideID = peptideID
        self.minutes = minutes
        self.dayKey = dayKey
    }

    /// Names this one planned dose, so the widget can point at it.
    var identifier: String { ReminderPlanner.idPrefix + suffix }
    /// One pending snooze per planned dose, and it still opens that dose tomorrow.
    var snoozeIdentifier: String { ReminderPlanner.snoozePrefix + suffix }
    private var suffix: String {
        let day = dayKey.split(separator: "-").compactMap { Int($0) }.map(String.init).joined(separator: "-")
        return "\(sourceID).i\(day).\(minutes)"
    }
    /// Matches `DoseReminderSource.id` as issued by the journal.
    var sourceID: String { "\(profile)_\(peptideID.uuidString.lowercased())" }

    /// Whether a reminder already on the Lock Screen can go. Logging one of two doses due
    /// together must leave the other's reminder there. Anything else Along sent, such as a
    /// discard date, stays for its day.
    static func isDone(_ id: String, deliveredAt: Date, sources: [DoseReminderSource], now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let dose = Self(identifier: id, deliveredAt: deliveredAt, calendar: calendar) else {
            return !calendar.isDate(deliveredAt, inSameDayAs: now)
        }
        return !dose.isWaiting(in: sources) || now.timeIntervalSince(deliveredAt) > 24 * 3600
    }

    /// A reminder stops mattering once its dose is answered, moved, paused or removed.
    func isWaiting(in sources: [DoseReminderSource]) -> Bool {
        sources.first { $0.id == sourceID }?.openMinutes[dayKey]?.contains(minutes) == true
    }
}

enum ReminderPlanner {
    static let idPrefix = "along.reminder.dose."
    static let batchPrefix = "along.reminder.batch."
    static let snoozePrefix = "along.reminder.snooze."
    static let snoozeMinutes = 30
    /// The notification category that carries the Log and Snooze buttons.
    static let doseCategory = "along.dose"
    static let legacyIDs = ["along.reminder.daily", "along.reminder.weekly"] + (1...7).map { "along.reminder.daily.\($0)" }
    /// Leave headroom under iOS's 64 pending-notification limit.
    static let maximumSchedules = 60
    /// How many upcoming interval doses to pre-schedule as one-shots.
    static let intervalHorizon = 14
    /// Lead times (in days before expiry) for batch reminders, morning local time.
    static let batchLeadDays = [7, 1, 0]
    static let batchHour = 9
    static let batchMinute = 0

    private static let discreetTitle = "Reminder"

    /// For when Log dose on a notification couldn't save. It gives away no more than the reminder it answers.
    static func notSaved(answering title: String) -> (title: String, body: String) {
        title == discreetTitle ? (title, "That wasn’t saved. Open Along to finish.")
            : ("That dose wasn’t logged", "Open Along to add when you took it.")
    }

    static func copy(for source: DoseReminderSource, isPrivate: Bool = false) -> (title: String, body: String) {
        if isPrivate { return (discreetTitle, "Something on your plan is ready for you.") }
        let title = source.amountText.map { "\(source.name) · \($0)" } ?? source.name
        return (title, "Time for your dose, whenever you’re ready.")
    }

    static func copy(for batch: BatchExpiryReminderSource, daysBefore: Int, isPrivate: Bool = false) -> (title: String, body: String) {
        if isPrivate { return (discreetTitle, daysBefore == 0 ? "A date you saved is today." : "A date you saved is coming up.") }
        if batch.isVaultDate {
            return ("Along", "A discard date you saved in Vault is today.")
        }
        let title = "\(batch.name) · batch"
        let body: String
        switch daysBefore {
        case 0: body = "This batch is marked as expiring today."
        case 1: body = "This batch is marked as expiring tomorrow."
        default: body = "This batch is marked as expiring in \(daysBefore) days."
        }
        return (title, body)
    }

    static func schedules(for preferences: ReminderPreferences, sources: [DoseReminderSource] = [],
                          batchExpiries: [BatchExpiryReminderSource] = [],
                          now: Date = .now, calendar: Calendar = .current) -> [ReminderSchedule] {
        guard preferences.isEnabled, preferences.isValid,
              let todayKey = civilKey(for: now, calendar: calendar) else { return [] }
        var result: [ReminderSchedule] = []
        for source in sources {
            let copy = Self.copy(for: source, isPrivate: preferences.isPrivate)
            let startKey = source.startKey.flatMap { utcNoon(for: $0) != nil ? $0 : nil }
            let futureAnswer = source.answeredMinutes.contains { key, minutes in
                guard utcNoon(for: key) != nil else { return false }
                return minutes.contains { value in
                    localMoment(on: key, hour: value / 60, minute: value % 60, calendar: calendar).map { $0 > now } ?? false
                }
            }
            let hasBreak = source.excludedDays.contains { $0.upperBound >= todayKey }
            if startKey.map({ $0 > todayKey }) == true || futureAnswer || hasBreak {
                let anchorKey: String
                if case .interval(_, let key) = source.cadence {
                    guard utcNoon(for: key) != nil else { continue }
                    anchorKey = key
                } else {
                    anchorKey = startKey ?? todayKey
                }
                result += datedSchedules(for: source, copy: copy, startKey: anchorKey, todayKey: todayKey, now: now, calendar: calendar)
                continue
            }
            switch source.cadence {
            case .daily:
                for time in source.times where (0...23).contains(time.hour) && (0...59).contains(time.minute) {
                    result.append(ReminderSchedule(id: "\(idPrefix)\(source.id).daily.\(time.minutes)",
                                                   title: copy.title, body: copy.body,
                                                   hour: time.hour, minute: time.minute, repeats: true))
                }
            case .weekdays(let days):
                for weekday in days.sorted() where (1...7).contains(weekday) {
                    for time in source.times where (0...23).contains(time.hour) && (0...59).contains(time.minute) {
                        result.append(ReminderSchedule(id: "\(idPrefix)\(source.id).w\(weekday).\(time.minutes)",
                                                       title: copy.title, body: copy.body,
                                                       weekday: weekday, hour: time.hour, minute: time.minute, repeats: true))
                    }
                }
            case .interval(let days, let key):
                guard (2...30).contains(days), utcNoon(for: key) != nil else { continue }
                result += datedSchedules(for: source, copy: copy, startKey: key, todayKey: todayKey, now: now, calendar: calendar)
            }
        }
        let dates = batchExpiries.filter { !$0.isVaultDate || preferences.vaultDates }
        result += batchSchedules(dates, isPrivate: preferences.isPrivate, now: now, calendar: calendar, room: .max)
        if result.count > maximumSchedules {
            var ordered: [(schedule: ReminderSchedule, date: Date)] = result.map { schedule in
                let next = schedule.repeats
                    ? calendar.nextDate(after: now, matching: schedule.dateComponents, matchingPolicy: .nextTime)
                    : calendar.date(from: schedule.dateComponents)
                return (schedule, next ?? .distantFuture)
            }
            // Keep permanent repeating schedules before filling the remaining budget with one-shots.
            ordered.sort { lhs, rhs in
                if lhs.schedule.repeats != rhs.schedule.repeats { return lhs.schedule.repeats }
                if lhs.date == rhs.date { return lhs.schedule.id < rhs.schedule.id }
                return lhs.date < rhs.date
            }
            return ordered.prefix(maximumSchedules).map { $0.schedule }
        }
        return result
    }

    private static func batchSchedules(_ batches: [BatchExpiryReminderSource], isPrivate: Bool, now: Date, calendar: Calendar, room: Int) -> [ReminderSchedule] {
        guard room > 0 else { return [] }
        var result: [ReminderSchedule] = []
        for batch in batches {
            guard utcNoon(for: batch.expiryKey) != nil else { continue }
            for lead in (batch.isVaultDate ? [0] : batchLeadDays) {
                guard let fireKey = addingDays(-lead, to: batch.expiryKey),
                      let moment = localMoment(on: fireKey, hour: batchHour, minute: batchMinute, calendar: calendar),
                      moment > now else { continue }
                let parts = calendar.dateComponents([.year, .month, .day], from: moment)
                let copy = Self.copy(for: batch, daysBefore: lead, isPrivate: isPrivate)
                result.append(ReminderSchedule(id: "\(batchPrefix)\(batch.id).d\(lead)",
                                               title: copy.title, body: copy.body,
                                               year: parts.year, month: parts.month, day: parts.day,
                                               hour: batchHour, minute: batchMinute, repeats: false))
                if result.count >= room { return result }
            }
        }
        return result
    }

    /// A repeating calendar trigger has no start boundary. Queue dated occurrences
    /// until the app next opens, when an active daily or weekly rule can repeat.
    /// Uses UTC-noon civil day maths so DST midnight transitions never shift intervals by a day.
    private static func datedSchedules(for source: DoseReminderSource, copy: (title: String, body: String), startKey: String, todayKey: String,
                                       now: Date, calendar: Calendar) -> [ReminderSchedule] {
        let times = source.times.filter { (0...23).contains($0.hour) && (0...59).contains($0.minute) }
            .sorted { $0.minutes < $1.minutes }
        guard !times.isEmpty else { return [] }
        let firstKey = max(startKey, todayKey)
        guard let offset = daysBetween(startKey, and: firstKey) else { return [] }
        var result: [ReminderSchedule] = []
        // Jump over even long breaks. Count only days outside breaks against
        // the search budget, preserving the interval's original civil anchor.
        var delta = 0
        var examined = 0
        while examined <= 30 * intervalHorizon {
            guard let dayKey = addingDays(delta, to: firstKey) else { break }
            if let excluded = source.excludedDays.first(where: { $0.contains(dayKey) }) {
                guard let end = daysBetween(firstKey, and: excluded.upperBound), end >= delta else { break }
                delta = end + 1
                continue
            }
            examined += 1
            defer { delta += 1 }
            switch source.cadence {
            case .daily: break
            case .weekdays(let days):
                guard let wd = weekday(of: dayKey), days.contains(wd) else { continue }
            case .interval(let days, _):
                guard (2...30).contains(days), (offset + delta).isMultiple(of: days) else { continue }
            }
            for time in times {
                guard let moment = localMoment(on: dayKey, hour: time.hour, minute: time.minute, calendar: calendar),
                      moment > now else { continue }
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: moment)
                guard let year = parts.year, let month = parts.month, let date = parts.day,
                      let hour = parts.hour, let minute = parts.minute else { continue }
                let key = String(format: "%04d-%02d-%02d", year, month, date)
                guard source.answeredMinutes[key]?.contains(time.minutes) != true else { continue }
                result.append(ReminderSchedule(id: "\(idPrefix)\(source.id).i\(year)-\(month)-\(date).\(time.minutes)",
                                               title: copy.title, body: copy.body, year: year, month: month,
                                               day: date, hour: hour, minute: minute, repeats: false))
                if result.count == intervalHorizon { return result }
            }
        }
        return result
    }

    private static let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private static func civilKey(for date: Date, calendar: Calendar) -> String? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    private static func utcNoon(for key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]; components.month = parts[1]; components.day = parts[2]; components.hour = 12
        guard let value = utcCalendar.date(from: components),
              civilKey(for: value, calendar: utcCalendar) == key else { return nil }
        return value
    }

    private static func daysBetween(_ startKey: String, and endKey: String) -> Int? {
        guard let a = utcNoon(for: startKey), let b = utcNoon(for: endKey) else { return nil }
        return utcCalendar.dateComponents([.day], from: a, to: b).day
    }

    private static func addingDays(_ days: Int, to key: String) -> String? {
        guard let noon = utcNoon(for: key),
              let shifted = utcCalendar.date(byAdding: .day, value: days, to: noon) else { return nil }
        return civilKey(for: shifted, calendar: utcCalendar)
    }

    private static func weekday(of key: String) -> Int? {
        utcNoon(for: key).map { utcCalendar.component(.weekday, from: $0) }
    }

    private static func localMoment(on key: String, hour: Int, minute: Int, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]; components.month = parts[1]; components.day = parts[2]
        components.hour = hour; components.minute = minute; components.second = 0
        guard let moment = calendar.date(from: components),
              civilKey(for: moment, calendar: calendar) == key else { return nil }
        return moment
    }
}

enum ReminderPermission: Equatable {
    case notDetermined, denied, authorized, quiet
    var canSchedule: Bool { self == .authorized || self == .quiet }
}

struct ReminderSystemState: Equatable {
    var permission: ReminderPermission
    var pendingIDs: Set<String>
}

/// The system adapter is injected so verification never requests permission or
/// schedules a notification on the developer's machine or a simulator.
@MainActor protocol ReminderClient {
    func state() async -> ReminderSystemState
    func requestPermission() async throws -> Bool
    /// Swaps the planned reminders. Snoozes, and reminders already on the Lock Screen, stay.
    func replace(with schedules: [ReminderSchedule]) async throws
    /// Takes away delivered reminders that `isDone` says no longer need the person.
    func clearDelivered(where isDone: (_ id: String, _ deliveredAt: Date) -> Bool) async
    func remove(_ ids: Set<String>) async
    func removeAllAlongReminders() async
}
