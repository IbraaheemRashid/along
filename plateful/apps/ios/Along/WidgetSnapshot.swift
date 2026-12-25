import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One planned dose as the widget knows it. A private widget never receives the
/// name, amount or colour at all, so they can't leak from its storage.
struct AlongWidgetDose: Codable, Equatable, Identifiable, Sendable {
    struct Tint: Codable, Equatable, Sendable { var red: Double, green: Double, blue: Double }

    /// `ReminderDestination.identifier`: enough for the app to find this dose again.
    var id: String
    var name: String?
    var amount: String?
    var tint: Tint?
    var at: Date
    var recordedAt: Date?
    var isSkipped = false

    var isRecorded: Bool { recordedAt != nil }
}

struct AlongWidgetDay: Codable, Equatable, Sendable {
    var key: String
    var doses: [AlongWidgetDose]
}

/// The next two weeks of someone's plan, written by the app and read by the
/// widget. Carrying the days ahead keeps it right after midnight without opening
/// the app.
struct AlongWidgetSnapshot: Codable, Equatable, Sendable {
    static let horizon = 14

    var days: [AlongWidgetDay]
    var isPrivate = false
    var isSample = false

    func moment(at now: Date, calendar: Calendar = .current) -> AlongWidgetMoment {
        let todayKey = Self.key(for: now, calendar: calendar)
        guard let index = days.firstIndex(where: { $0.key == todayKey }) else {
            return AlongWidgetMoment(phase: .unknown, isPrivate: isPrivate, isSample: isSample)
        }
        let today = days[index].doses
        let later = days[(index + 1)...]
        let waiting = today.first { !$0.isRecorded }
        let next = waiting ?? later.lazy.compactMap(\.doses.first).first
        var moment = AlongWidgetMoment(phase: .due, today: today, next: next, isPrivate: isPrivate, isSample: isSample)
        if waiting == nil {
            moment.phase = !today.isEmpty ? .done : next != nil ? .rest : .noPlan
            moment.nextDay = next.map { Self.dayName($0.at, from: now, calendar: calendar) }
        }
        moment.upcoming = Array(later.flatMap(\.doses).prefix(4)).map { ($0, Self.dayName($0.at, from: now, calendar: calendar)) }
            .map(AlongWidgetMoment.Upcoming.init)
        return moment
    }

    /// The moments when the widget has something new to say on its own.
    func changes(after now: Date, days count: Int = 6, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: now)
        return [now] + (1...count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    static func key(for date: Date, calendar: Calendar) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func dayName(_ date: Date, from now: Date, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        var style = Date.FormatStyle(timeZone: calendar.timeZone)
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case 2..<7: style = style.weekday(.wide)
        default: style = style.weekday(.abbreviated).day().month(.abbreviated)
        }
        return date.formatted(style)
    }

    /// Made-up entries for the widget gallery, with no amounts and no real peptide.
    static func example(now: Date = .now, calendar: Calendar = .current) -> AlongWidgetSnapshot {
        let start = calendar.startOfDay(for: now)
        func dose(_ id: Int, _ name: String, _ hour: Int, _ tint: AlongWidgetDose.Tint, recorded: Bool = false) -> AlongWidgetDose {
            let at = calendar.date(byAdding: .hour, value: hour, to: start) ?? now
            return AlongWidgetDose(id: "example.\(id)", name: name, tint: tint, at: at, recordedAt: recorded ? at : nil)
        }
        return AlongWidgetSnapshot(days: [AlongWidgetDay(key: key(for: now, calendar: calendar), doses: [
            dose(1, "Morning dose", 8, .init(red: 0.059, green: 0.569, blue: 0.392), recorded: true),
            dose(2, "Evening dose", 20, .init(red: 0.165, green: 0.502, blue: 1)),
            dose(3, "Night dose", 22, .init(red: 0.988, green: 0.29, blue: 0.549)),
        ])], isSample: true)
    }
}

/// What the widget says at one point in time.
struct AlongWidgetMoment {
    enum Phase { case unknown, noPlan, due, done, rest }
    struct Upcoming: Identifiable {
        var dose: AlongWidgetDose
        var day: String
        var id: String { dose.id }
        init(_ pair: (AlongWidgetDose, String)) { (dose, day) = pair }
    }

    var phase: Phase
    var today: [AlongWidgetDose] = []
    /// The first dose today without a record, or the first one on a later day.
    var next: AlongWidgetDose?
    /// Nil while the next dose is today.
    var nextDay: String?
    var upcoming: [Upcoming] = []
    var isPrivate = false
    var isSample = false

    var recorded: Int { today.filter(\.isRecorded).count }
    var fraction: Double? { today.isEmpty ? nil : Double(recorded) / Double(today.count) }
}

/// The App Group storage both sides can open. Unsigned simulator builds have no
/// group container, so they fall back to the app's own defaults.
enum AlongWidgetStore {
    static let appGroupID = "group.dev.along.prototype"
    static let snapshotKey = "along.widget.snapshot.v2"
    private static let retiredKey = "along.widget.snapshot.v1"

    private static let queue = DispatchQueue(label: "dev.along.widget.sync", qos: .utility)

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroupID) ?? .standard }

    static func load() -> AlongWidgetSnapshot? {
        defaults.data(forKey: snapshotKey).flatMap { try? JSONDecoder().decode(AlongWidgetSnapshot.self, from: $0) }
    }

    /// Writes on a background queue. `wait` is for a dose logged from the widget,
    /// which redraws the moment that action returns.
    static func save(_ snapshot: AlongWidgetSnapshot, wait: Bool = false) {
        let write = {
            guard load() != snapshot, let data = try? JSONEncoder().encode(snapshot) else { return }
            defaults.removeObject(forKey: retiredKey)
            defaults.set(data, forKey: snapshotKey)
            reload()
        }
        if wait { queue.sync(execute: write) } else { queue.async(execute: write) }
    }

    static func clear() {
        queue.async {
            defaults.removeObject(forKey: retiredKey)
            guard defaults.object(forKey: snapshotKey) != nil else { return }
            defaults.removeObject(forKey: snapshotKey)
            reload()
        }
    }

    private static func reload() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

#if !WIDGET_EXTENSION
extension AlongWidgetSnapshot {
    init(journal: Journal, profile: String, isPrivate: Bool, now: Date = .now, timeZone: TimeZone = .current) {
        let today = DayIdentity.key(for: now, timeZone: timeZone) ?? ""
        let recent = journal.protocolLogs.filter { $0.dayKey >= today }
        let peptides = journal.protocolPeptides
        days = (0..<Self.horizon).compactMap { offset in
            guard let key = ProtocolSchedule.key(today, adding: offset) else { return nil }
            let slots = ProtocolSchedule.slots(on: key, peptides: peptides, logs: recent)
            return AlongWidgetDay(key: key, doses: slots.compactMap { slot in
                guard let time = slot.time, let at = time.date(on: key, timeZone: timeZone) else { return nil }
                let tint = slot.peptide.displayColor.rgb
                return AlongWidgetDose(
                    id: ReminderDestination(profile: profile, peptideID: slot.peptide.id, minutes: time.minutes, dayKey: key).identifier,
                    name: isPrivate ? nil : slot.peptide.name,
                    amount: isPrivate ? nil : slot.log?.amountText ?? slot.peptide.amountText,
                    tint: isPrivate ? nil : .init(red: tint.red, green: tint.green, blue: tint.blue),
                    at: at, recordedAt: slot.log?.takenAt, isSkipped: slot.isSkipped)
            }.sorted { $0.at < $1.at })
        }
        self.isPrivate = isPrivate
        isSample = journal.hasSampleData || journal.isDesignPreview == true
    }
}
#endif
