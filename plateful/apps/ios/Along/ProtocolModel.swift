import Foundation
import SwiftUI

enum DoseUnit: String, Codable, CaseIterable, Identifiable {
    case mcg, mg, iu, ml, units
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mcg: "mcg"
        case .mg: "mg"
        case .iu: "IU"
        case .ml: "ml"
        case .units: "units"
        }
    }
}

enum InjectionSite: String, Codable, CaseIterable, Identifiable {
    case abdomenLeft, abdomenRight, thighLeft, thighRight, armLeft, armRight, gluteLeft, gluteRight
    var id: String { rawValue }
    var title: String {
        switch self {
        case .abdomenLeft: "Abdomen, left"
        case .abdomenRight: "Abdomen, right"
        case .thighLeft: "Thigh, left"
        case .thighRight: "Thigh, right"
        case .armLeft: "Arm, left"
        case .armRight: "Arm, right"
        case .gluteLeft: "Glute, left"
        case .gluteRight: "Glute, right"
        }
    }
    var shortTitle: String {
        switch self {
        case .abdomenLeft: "L abdomen"
        case .abdomenRight: "R abdomen"
        case .thighLeft: "L thigh"
        case .thighRight: "R thigh"
        case .armLeft: "L arm"
        case .armRight: "R arm"
        case .gluteLeft: "L glute"
        case .gluteRight: "R glute"
        }
    }

    /// Front-facing silhouette for abdomen/thigh/arm; back for glutes.
    var isBack: Bool {
        switch self {
        case .gluteLeft, .gluteRight: true
        default: false
        }
    }

    /// Unit coordinates on the body silhouette (0…1 within the figure frame).
    var bodyPoint: CGPoint {
        switch self {
        case .armLeft: CGPoint(x: 0.16, y: 0.34)
        case .armRight: CGPoint(x: 0.84, y: 0.34)
        case .abdomenLeft: CGPoint(x: 0.38, y: 0.46)
        case .abdomenRight: CGPoint(x: 0.62, y: 0.46)
        case .gluteLeft: CGPoint(x: 0.38, y: 0.54)
        case .gluteRight: CGPoint(x: 0.62, y: 0.54)
        case .thighLeft: CGPoint(x: 0.40, y: 0.72)
        case .thighRight: CGPoint(x: 0.60, y: 0.72)
        }
    }
}

/// How often each site appears in recent logs — tracking heat only.
struct SiteHeat: Equatable {
    var counts: [InjectionSite: Int] = [:]
    var lastUsed: [InjectionSite: Date] = [:]

    var total: Int { counts.values.reduce(0, +) }

    func count(for site: InjectionSite) -> Int { counts[site] ?? 0 }

    /// 0…1 relative intensity for visualisation. Unused sites stay cool.
    func intensity(for site: InjectionSite) -> Double {
        guard let max = counts.values.max(), max > 0 else { return 0 }
        return Double(counts[site] ?? 0) / Double(max)
    }
}

struct DoseTime: Codable, Hashable, Comparable, Identifiable {
    var hour: Int
    var minute: Int
    var id: Int { minutes }
    var minutes: Int { hour * 60 + minute }
    var isValid: Bool { (0...23).contains(hour) && (0...59).contains(minute) }
    static func < (lhs: DoseTime, rhs: DoseTime) -> Bool { lhs.minutes < rhs.minutes }

    func date(on dayKey: String, timeZone: TimeZone = .current) -> Date? {
        guard let noon = DayIdentity.date(for: dayKey, timeZone: timeZone) else { return nil }
        return DayIdentity.calendar(in: timeZone).date(bySettingHour: hour, minute: minute, second: 0, of: noon)
    }

    var text: String {
        let date = DayIdentity.calendar(in: .current).date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// When a peptide is due. Amounts and schedules always come from the person;
/// Along never proposes them.
struct DoseSchedule: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case daily, weekdays, interval, unscheduled
        var id: String { rawValue }
        var title: String { switch self { case .daily: "Every day"; case .weekdays: "Specific days"; case .interval: "Every few days"; case .unscheduled: "Schedule not set" } }
    }

    static let maximumTimes = 4
    static let intervalRange = 2...30

    var kind: Kind = .daily
    /// Calendar weekdays, 1 = Sunday ... 7 = Saturday.
    var weekdays: Set<Int> = []
    var intervalDays = 2
    var times: [DoseTime] = [DoseTime(hour: 8, minute: 0)]

    static let unscheduled = DoseSchedule(kind: .unscheduled, times: [])
    static func daily(at time: DoseTime) -> DoseSchedule { DoseSchedule(kind: .daily, times: [time]) }
    static func on(_ weekdays: Set<Int>, at time: DoseTime) -> DoseSchedule { DoseSchedule(kind: .weekdays, weekdays: weekdays, times: [time]) }
    static func every(_ days: Int, at time: DoseTime) -> DoseSchedule { DoseSchedule(kind: .interval, intervalDays: days, times: [time]) }

    var isValid: Bool {
        if kind == .unscheduled { return times.isEmpty && weekdays.isEmpty }
        guard !times.isEmpty, times.count <= Self.maximumTimes, times.allSatisfy(\.isValid),
              Set(times).count == times.count else { return false }
        switch kind {
        case .daily, .unscheduled: return true
        case .weekdays: return !weekdays.isEmpty && weekdays.allSatisfy { (1...7).contains($0) }
        case .interval: return Self.intervalRange.contains(intervalDays)
        }
    }

    var sortedTimes: [DoseTime] { times.sorted() }

    /// "Every day", "Mon, Wed, Fri", "Every 3 days", "Weekly on Mon".
    var summary: String {
        switch kind {
        case .unscheduled: return kind.title
        case .daily: return "Every day"
        case .interval: return "Every \(intervalDays) days"
        case .weekdays:
            let symbols = DayIdentity.calendar(in: .current).shortWeekdaySymbols
            // Monday-first ordering reads naturally for a weekly plan.
            let ordered = weekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { symbols[$0 - 1] }
            if ordered.count == 7 { return "Every day" }
            if ordered.count == 1 { return "Weekly on \(ordered[0])" }
            return ordered.joined(separator: ", ")
        }
    }

    var timesSummary: String { sortedTimes.map(\.text).joined(separator: " · ") }
}

/// A colour the person picks for a peptide so they can recognise it at a glance.
/// Organisation only: no swatch means anything about the peptide or the dose.
enum PeptideColor: String, Codable, CaseIterable, Identifiable {
    case blue, green, pink, purple, orange, indigo, teal, red, yellow, graphite
    var id: String { rawValue }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// sRGB components. The first six (and graphite) are the category tints the
    /// app used before colours were editable, so existing peptides look the same.
    var rgb: (red: Double, green: Double, blue: Double) {
        switch self {
        case .blue: (0.42, 0.62, 0.93)
        case .green: (0.36, 0.72, 0.56)
        case .pink: (0.93, 0.55, 0.62)
        case .purple: (0.66, 0.55, 0.85)
        case .orange: (0.93, 0.65, 0.36)
        case .indigo: (0.45, 0.52, 0.85)
        case .teal: (0.13, 0.64, 0.70)
        case .red: (0.87, 0.30, 0.29)
        case .yellow: (0.84, 0.70, 0.10)
        case .graphite: (0.6, 0.6, 0.65)
        }
    }

    var color: Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }

    /// The colour a peptide shows until the person picks one.
    static func `default`(for category: String) -> PeptideColor {
        switch category {
        case let value where value.hasPrefix("GLP-1"): .blue
        case "Recovery": .green
        case "Skin": .pink
        case "GH secretagogue": .purple
        case "Longevity", "Metabolic": .orange
        case "Cognitive", "Sleep": .indigo
        default: .graphite
        }
    }
}

struct PreviousSchedule: Codable, Equatable {
    var until: String
    var startKey: String
    var schedule: DoseSchedule
    var isPaused: Bool
}

/// A user-entered, inclusive span of civil days. A break masks scheduled
/// slots without changing the original interval anchor or any dose records.
struct PlannedBreak: Codable, Equatable, Identifiable {
    static let limit = 100
    let startKey: String
    let endKey: String
    var id: String { startKey }

    var isValid: Bool {
        DayIdentity.isValid(startKey) && DayIdentity.isValid(endKey) && startKey <= endKey
    }
    func contains(_ day: String) -> Bool { startKey <= day && day <= endKey }

    var dateLabel: String {
        let first = DayIdentity.formatted(key: startKey, rawDate: .now)
        if startKey == endKey { return first }
        return "\(first) – \(DayIdentity.formatted(key: endKey, rawDate: .now))"
    }

    static func valid(_ entries: [PlannedBreak]) -> Bool {
        entries.count <= limit && entries.allSatisfy(\.isValid)
            && zip(entries, entries.dropFirst()).allSatisfy { $0.endKey < $1.startKey }
    }
}

struct TrackedPeptide: Codable, Identifiable, Equatable {
    static let nameLimit = 40
    static let noteLimit = 300
    static let maximumAmount = 100_000.0
    static let limit = 30

    var id = UUID()
    var name: String
    var amount: Double?
    var unit: DoseUnit = .mg
    var schedule = DoseSchedule()
    var startKey: String
    var isPaused = false
    var note = ""
    var isSample = false
    /// Optional vial / batch expiry as a civil day key. Tracking only.
    var batchExpiryKey: String?
    /// The person's chosen colour. Nil follows the category default, so data
    /// saved before colours existed keeps the colour it always showed.
    var color: PeptideColor?

    var previousSchedules: [PreviousSchedule]?
    /// Older journals follow the device reminder preference for every scheduled peptide.
    var doseRemindersEnabled: Bool?
    var plannedBreaks: [PlannedBreak]?

    func plannedBreak(on day: String) -> PlannedBreak? {
        plannedBreaks?.first { $0.contains(day) }
    }

    func replacingBreak(_ original: PlannedBreak?, with replacement: PlannedBreak?) -> TrackedPeptide? {
        guard original != nil || replacement != nil else { return nil }
        var entries = plannedBreaks ?? []
        if let original {
            guard let index = entries.firstIndex(of: original) else { return nil }
            entries.remove(at: index)
        }
        if let replacement { entries.append(replacement) }
        entries.sort { $0.startKey < $1.startKey }
        guard PlannedBreak.valid(entries) else { return nil }
        var updated = self
        updated.plannedBreaks = entries.isEmpty ? nil : entries
        return updated
    }

    func scheduleOn(_ day: String) -> PreviousSchedule {
        previousSchedules?.first { day < $0.until }
            ?? PreviousSchedule(until: "9999-12-31", startKey: startKey, schedule: schedule, isPaused: isPaused)
    }

    private var validHistory: Bool {
        let history = previousSchedules ?? []
        return history.count <= 1024 && history.allSatisfy { DayIdentity.isValid($0.until) && DayIdentity.isValid($0.startKey) && $0.schedule.isValid }
            && zip(history, history.dropFirst()).allSatisfy { $0.until < $1.until }
    }

    var category: String { Peptide.category(for: name) }
    var displayColor: PeptideColor { color ?? .default(for: category) }
    var reference: PeptideReference { Peptide.reference(for: name) }

    var amountText: String? {
        guard let amount else { return nil }
        return "\(amount.formatted(.number.precision(.fractionLength(0...3)))) \(unit.title)"
    }

    /// Days until (positive) or since (negative) batch expiry. Nil when unset.
    func batchExpiryOffset(from dayKey: String) -> Int? {
        guard let batchExpiryKey, DayIdentity.isValid(batchExpiryKey),
              let days = ProtocolSchedule.days(from: dayKey, to: batchExpiryKey) else { return nil }
        return days
    }

    var batchExpirySummary: String? {
        guard let batchExpiryKey else { return nil }
        return "Batch · \(DayIdentity.formatted(key: batchExpiryKey, rawDate: .now, style: .dateTime.day().month(.abbreviated).year()))"
    }

    var isValid: Bool {
        JournalValidation.text(name, limit: Self.nameLimit, required: true)
            && JournalValidation.text(note, limit: Self.noteLimit)
            && DayIdentity.isValid(startKey) && schedule.isValid && validHistory && PlannedBreak.valid(plannedBreaks ?? [])
            && amount.map { $0.isFinite && $0 > 0 && $0 <= Self.maximumAmount } ?? true
            && (batchExpiryKey.map(DayIdentity.isValid) ?? true)
    }
}

struct DoseLog: Codable, Identifiable, Equatable {
    enum Status: String, Codable { case taken, skipped }
    static let noteLimit = 500
    static let limit = 20_000

    var id = UUID()
    var peptideID: UUID
    /// The civil day this dose counts towards.
    var dayKey: String
    /// The scheduled slot it fulfils. Nil for an extra, unscheduled dose.
    var scheduledTime: DoseTime?
    var status: Status = .taken
    var takenAt: Date
    var amount: Double?
    var unit: DoseUnit = .mg
    var site: InjectionSite?
    /// Exact spot from the 3D picker. `site` keeps the nearest legacy region.
    var spot: InjectionSpot?
    /// Optional provenance only. No inventory writes or dose calculations.
    var vialID: UUID?
    var note = ""
    var isSample = false

    var amountText: String? {
        guard let amount else { return nil }
        return "\(amount.formatted(.number.precision(.fractionLength(0...3)))) \(unit.title)"
    }

    func isValid(now: Date = .now) -> Bool {
        (vialID == nil || status == .taken) && DayIdentity.isValid(dayKey) && DayIdentity.isNotFuture(dayKey, now: now)
            && DayIdentity.isPlausible(dayKey, for: takenAt)
            && takenAt.timeIntervalSinceReferenceDate.isFinite && takenAt <= now.addingTimeInterval(300)
            && (scheduledTime?.isValid ?? true)
            && amount.map { $0.isFinite && $0 > 0 && $0 <= TrackedPeptide.maximumAmount } ?? true
            && JournalValidation.text(note, limit: Self.noteLimit)
    }
}

extension DoseLog {
    /// A one-tap record for a slot, carrying the protocol's own amount. Today's
    /// check circle and setup's "Log it now" both build their record here.
    init(answering slot: DoseSlot, at moment: Date) {
        self.init(peptideID: slot.peptide.id, dayKey: slot.dayKey, scheduledTime: slot.time, takenAt: moment,
                  amount: slot.peptide.amount, unit: slot.peptide.unit)
    }
}

/// One scheduled dose on one day, with the record that answered it, if any.
struct DoseSlot: Identifiable, Equatable {
    var peptide: TrackedPeptide
    var dayKey: String
    var time: DoseTime?
    var log: DoseLog?
    var id: String { "\(peptide.id.uuidString)|\(dayKey)|\(time.map { String($0.minutes) } ?? log?.id.uuidString ?? "extra")" }
    var isTaken: Bool { log?.status == .taken }
    var isSkipped: Bool { log?.status == .skipped }
    var isExtra: Bool { time == nil }
}

struct Adherence: Equatable {
    var due = 0
    var taken = 0
    var skipped = 0
    /// Past slots with no record. Unknown, not missed: the person may simply
    /// not have logged it.
    var unlogged: Int { max(0, due - taken - skipped) }
    var fraction: Double? { due == 0 ? nil : Double(taken) / Double(due) }
}

/// Pure schedule maths over civil day keys, independent of the device timezone
/// except where a key is turned into a moment.
enum ProtocolSchedule {
    private static let utc = DayIdentity.calendar(in: TimeZone(secondsFromGMT: 0)!)

    static func weekday(of dayKey: String) -> Int? {
        DayIdentity.date(for: dayKey, timeZone: utc.timeZone).map { utc.component(.weekday, from: $0) }
    }

    static func days(from start: String, to end: String) -> Int? {
        guard let a = DayIdentity.date(for: start, timeZone: utc.timeZone),
              let b = DayIdentity.date(for: end, timeZone: utc.timeZone) else { return nil }
        return utc.dateComponents([.day], from: a, to: b).day
    }

    static func key(_ dayKey: String, adding days: Int) -> String? {
        guard let date = DayIdentity.date(for: dayKey, timeZone: utc.timeZone),
              let shifted = utc.date(byAdding: .day, value: days, to: date) else { return nil }
        return DayIdentity.key(for: shifted, timeZone: utc.timeZone)
    }

    static func isDue(_ peptide: TrackedPeptide, on dayKey: String) -> Bool {
        let plan = peptide.scheduleOn(dayKey)
        guard !plan.isPaused, dayKey >= plan.startKey, peptide.plannedBreak(on: dayKey) == nil, plan.schedule.isValid else { return false }
        switch plan.schedule.kind {
        case .unscheduled: return false
        case .daily: return true
        case .weekdays: return weekday(of: dayKey).map(plan.schedule.weekdays.contains) ?? false
        case .interval:
            guard let offset = days(from: plan.startKey, to: dayKey) else { return false }
            return offset % plan.schedule.intervalDays == 0
        }
    }

    /// Scheduled slots for the day, matched to logs, followed by extra doses.
    static func slots(on dayKey: String, peptides: [TrackedPeptide], logs: [DoseLog]) -> [DoseSlot] {
        let dayLogs = logs.filter { $0.dayKey == dayKey }
        var result: [DoseSlot] = []
        for peptide in peptides where isDue(peptide, on: dayKey) {
            for time in peptide.scheduleOn(dayKey).schedule.sortedTimes {
                let log = dayLogs.first { $0.peptideID == peptide.id && $0.scheduledTime == time }
                result.append(DoseSlot(peptide: peptide, dayKey: dayKey, time: time, log: log))
            }
        }
        let scheduledIDs = Set(result.compactMap { $0.log?.id })
        for log in dayLogs where !scheduledIDs.contains(log.id) {
            guard let peptide = peptides.first(where: { $0.id == log.peptideID }) else { continue }
            result.append(DoseSlot(peptide: peptide, dayKey: dayKey, time: nil, log: log))
        }
        return result.sorted { lhs, rhs in
            let l = lhs.time?.minutes ?? minutes(of: lhs.log?.takenAt)
            let r = rhs.time?.minutes ?? minutes(of: rhs.log?.takenAt)
            return l == r ? lhs.peptide.name < rhs.peptide.name : l < r
        }
    }

    private static func minutes(of date: Date?) -> Int {
        guard let date else { return 0 }
        let parts = DayIdentity.calendar(in: .current).dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Counts scheduled slots whose time has passed within the inclusive range.
    static func adherence(from start: String, to end: String, peptides: [TrackedPeptide], logs: [DoseLog],
                          now: Date, timeZone: TimeZone = .current) -> Adherence {
        var result = Adherence()
        guard let span = days(from: start, to: end), span >= 0, span <= 3660 else { return result }
        for offset in 0...span {
            guard let key = key(start, adding: offset) else { continue }
            for slot in slots(on: key, peptides: peptides, logs: logs) where !slot.isExtra {
                guard let moment = slot.time?.date(on: key, timeZone: timeZone), moment <= now else { continue }
                result.due += 1
                if slot.isTaken { result.taken += 1 } else if slot.isSkipped { result.skipped += 1 }
            }
        }
        return result
    }

    /// The first unanswered slot at or after now, within the next 60 days.
    static func nextDose(after now: Date, peptides: [TrackedPeptide], logs: [DoseLog],
                         timeZone: TimeZone = .current) -> (slot: DoseSlot, at: Date)? {
        guard let today = DayIdentity.key(for: now, timeZone: timeZone) else { return nil }
        for offset in 0..<60 {
            guard let key = key(today, adding: offset) else { continue }
            for slot in slots(on: key, peptides: peptides, logs: logs) where !slot.isExtra && slot.log == nil {
                if let moment = slot.time?.date(on: key, timeZone: timeZone), moment >= now { return (slot, moment) }
            }
        }
        return nil
    }

    /// The most recent site used for this peptide, to support rotation tracking.
    static func lastSite(for peptideID: UUID, logs: [DoseLog]) -> InjectionSite? {
        logs.filter { $0.peptideID == peptideID && $0.status == .taken && $0.site != nil }
            .max { $0.takenAt < $1.takenAt }?.site
    }

    /// Relative site use for heat maps. Optional peptide filter; taken logs with a site only.
    static func siteHeat(logs: [DoseLog], peptideID: UUID? = nil, limit: Int = 40) -> SiteHeat {
        let filtered = logs
            .filter { $0.status == .taken && $0.site != nil && (peptideID == nil || $0.peptideID == peptideID) }
            .sorted { $0.takenAt > $1.takenAt }
            .prefix(limit)
        var heat = SiteHeat()
        for log in filtered {
            guard let site = log.site else { continue }
            heat.counts[site, default: 0] += 1
            if heat.lastUsed[site] == nil { heat.lastUsed[site] = log.takenAt }
        }
        return heat
    }

    /// Cycles sample data through sites. Not shown as a medical recommendation in UI.
    static func suggestedSite(after last: InjectionSite?) -> InjectionSite {
        guard let last, let index = InjectionSite.allCases.firstIndex(of: last) else { return .abdomenLeft }
        return InjectionSite.allCases[(index + 1) % InjectionSite.allCases.count]
    }
}

/// Protocol-aware rolling adherence computed over deterministic 7-day windows ending
/// on `todayKey` (`todayKey - 6 ... todayKey`). Works identically for once-weekly
/// protocols and daily protocols, and never treats rest days or unlogged slots as failures.
struct ProtocolAdherence: Equatable {
    private struct CalendarWeekKey: Hashable {
        let yearForWeekOfYear: Int
        let weekOfYear: Int
    }

    /// Scheduled slots logged as `.taken` across the rolling 7-day window ending on `todayKey`.
    var recordedThisWeek: Int = 0
    /// Scheduled slots due in the rolling 7-day window up through `todayKey` for active scheduled peptides.
    var scheduledThisWeek: Int = 0
    /// Total scheduled slots in the full 7-day rolling window (`todayKey - 6 ... todayKey`).
    var totalDueThisWeek: Int = 0
    /// True when at least one scheduled dose was due in the rolling 7-day window and all were logged as taken.
    var isOnPlanThisWeek: Bool { scheduledThisWeek > 0 && recordedThisWeek >= scheduledThisWeek }
    /// Distinct calendar weeks (`yearForWeekOfYear` + `weekOfYear`) containing at least one `.taken` dose.
    var weeksRecorded: Int = 0
    /// Distinct recent 7-day windows (last 12 weeks) where all scheduled doses were logged as taken.
    var weeksOnPlan: Int = 0
    /// Total `.taken` doses recorded up through `todayKey`.
    var totalTakenDoses: Int = 0
    /// Distinct civil days with at least one `.taken` dose up through `todayKey`.
    var distinctLoggedDays: Int = 0
    /// Distinct injection spots (or legacy sites when no exact spot was set) recorded on `.taken` doses.
    var distinctPinSites: Int = 0

    init(
        recordedThisWeek: Int = 0,
        scheduledThisWeek: Int = 0,
        totalDueThisWeek: Int = 0,
        weeksRecorded: Int = 0,
        weeksOnPlan: Int = 0,
        totalTakenDoses: Int = 0,
        distinctLoggedDays: Int = 0,
        distinctPinSites: Int = 0
    ) {
        self.recordedThisWeek = recordedThisWeek
        self.scheduledThisWeek = scheduledThisWeek
        self.totalDueThisWeek = totalDueThisWeek
        self.weeksRecorded = weeksRecorded
        self.weeksOnPlan = weeksOnPlan
        self.totalTakenDoses = totalTakenDoses
        self.distinctLoggedDays = distinctLoggedDays
        self.distinctPinSites = distinctPinSites
    }

    init(
        peptides: [TrackedPeptide],
        logs: [DoseLog],
        todayKey: String,
        calendar: Calendar = .current
    ) {
        guard DayIdentity.isValid(todayKey) else { return }

        let takenLogs = logs.filter { $0.status == .taken && $0.dayKey <= todayKey }
        totalTakenDoses = takenLogs.count
        distinctLoggedDays = Set(takenLogs.map(\.dayKey)).count
        distinctPinSites = Set(takenLogs.compactMap { $0.spot?.id ?? $0.site?.rawValue }).count

        var recordedWeeks: Set<CalendarWeekKey> = []
        for log in takenLogs {
            guard let date = DayIdentity.date(for: log.dayKey, timeZone: calendar.timeZone) else { continue }
            let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            if let year = parts.yearForWeekOfYear, let week = parts.weekOfYear {
                recordedWeeks.insert(CalendarWeekKey(yearForWeekOfYear: year, weekOfYear: week))
            }
        }
        weeksRecorded = recordedWeeks.count

        let logsByDay = Dictionary(grouping: logs, by: \.dayKey)

        // Evaluate 12 consecutive non-overlapping rolling 7-day windows ending on `todayKey`.
        // Window 0 is `todayKey - 6 ... todayKey`, keeping `isOnPlanThisWeek` and `weeksOnPlan` aligned.
        var onPlanCount = 0
        for weekIndex in 0..<12 {
            var windowScheduled = 0
            var windowRecorded = 0
            for dayOffset in 0..<7 {
                let offset = -(weekIndex * 7 + dayOffset)
                guard let key = ProtocolSchedule.key(todayKey, adding: offset) else { continue }
                for slot in ProtocolSchedule.slots(on: key, peptides: peptides, logs: logsByDay[key] ?? []) where !slot.isExtra {
                    windowScheduled += 1
                    if slot.isTaken { windowRecorded += 1 }
                }
            }
            if weekIndex == 0 {
                scheduledThisWeek = windowScheduled
                totalDueThisWeek = windowScheduled
                recordedThisWeek = windowRecorded
            }
            if windowScheduled > 0 && windowRecorded >= windowScheduled {
                onPlanCount += 1
            }
        }
        weeksOnPlan = onPlanCount
    }

    static func compute(
        peptides: [TrackedPeptide],
        logs: [DoseLog],
        todayKey: String,
        calendar: Calendar = .current
    ) -> ProtocolAdherence {
        ProtocolAdherence(peptides: peptides, logs: logs, todayKey: todayKey, calendar: calendar)
    }
}

/// Factual summary of a selected period for personal review
/// or clinician appointments. Never includes dosing advice, estimates, or predictions.
struct WeeklyProtocolSummary: Equatable {
    struct PeptideEntry: Identifiable, Equatable {
        var id: UUID
        var name: String
        var count: Int
        var latestAmount: String
    }

    struct NoteEntry: Equatable {
        var dayKey: String
        var peptideName: String
        var text: String
    }

    static let exportFooter = "Personal log exported from Along. For record-keeping only — not medical advice."

    var startKey: String
    var endKey: String
    var dateRangeLabel: String
    var takenCount: Int
    var skippedCount: Int
    var byPeptideEntries: [PeptideEntry]
    var byPeptide: [(name: String, count: Int, latestAmount: String)] {
        byPeptideEntries.map { (name: $0.name, count: $0.count, latestAmount: $0.latestAmount) }
    }
    var sitesUsed: [String]
    var notes: [NoteEntry]
    var noteCount: Int { notes.count }
    var containsSampleData: Bool
    enum Period: Int, CaseIterable { case week = 7, month = 30, quarter = 90 }
    let period: Period
    let scope: String?
    private var timeline: [String] = []

    init(
        peptides: [TrackedPeptide],
        logs: [DoseLog],
        journalNotes: [JournalNote] = [],
        todayKey: String,
        period: Period = .week,
        peptideID: UUID? = nil
    ) {
        self.period = period
        scope = peptideID.map { id in peptides.first { $0.id == id }?.name ?? "Selected peptide" }
        let end = DayIdentity.isValid(todayKey) ? todayKey : ""
        let start = DayIdentity.isValid(todayKey) ? (ProtocolSchedule.key(todayKey, adding: 1 - period.rawValue) ?? todayKey) : ""
        startKey = start
        endKey = end

        if DayIdentity.isValid(start) && DayIdentity.isValid(end) {
            let startText = DayIdentity.formatted(key: start, rawDate: .distantPast, style: .dateTime.month(.abbreviated).day())
            let endText = DayIdentity.formatted(key: end, rawDate: .distantPast, style: .dateTime.month(.abbreviated).day().year())
            dateRangeLabel = "\(startText) – \(endText)"
        } else {
            dateRangeLabel = "Last \(period.rawValue) days"
        }

        guard !start.isEmpty, !end.isEmpty else {
            takenCount = 0
            skippedCount = 0
            byPeptideEntries = []
            sitesUsed = []
            notes = []
            containsSampleData = false
            return
        }

        let range = start...end
        let windowLogs = logs
            .filter { range.contains($0.dayKey) && (peptideID == nil || peptideID == $0.peptideID) }
            .sorted { ($0.dayKey, $0.takenAt) < ($1.dayKey, $1.takenAt) }
        let takenLogs = windowLogs.filter { $0.status == .taken }
        let skippedLogs = windowLogs.filter { $0.status == .skipped }
        takenCount = takenLogs.count
        skippedCount = skippedLogs.count

        let peptideByID = Dictionary(uniqueKeysWithValues: peptides.map { ($0.id, $0) })
        timeline = windowLogs.map { log in
            let name = peptideByID[log.peptideID]?.name ?? "Peptide"
            var parts = [log.dayKey, name, log.status == .taken ? "Taken" : "Skipped"]
            if log.status == .taken {
                if let amount = log.amountText { parts.append(amount) }
                if let site = log.spot?.title ?? log.site?.title { parts.append(site) }
            }
            return parts.joined(separator: " · ")
        }
        let takenByPeptide = Dictionary(grouping: takenLogs, by: \.peptideID)

        var entries: [PeptideEntry] = []
        var handledIDs: Set<UUID> = []
        for peptide in peptides {
            guard let group = takenByPeptide[peptide.id], !group.isEmpty else { continue }
            handledIDs.insert(peptide.id)
            let latestAmount = group.last(where: { $0.amountText != nil })?.amountText ?? ""
            entries.append(PeptideEntry(id: peptide.id, name: peptide.name, count: group.count, latestAmount: latestAmount))
        }
        let unmatchedIDs = takenByPeptide.keys.filter { !handledIDs.contains($0) }.sorted { $0.uuidString < $1.uuidString }
        for id in unmatchedIDs {
            guard let group = takenByPeptide[id], !group.isEmpty else { continue }
            let latestAmount = group.last(where: { $0.amountText != nil })?.amountText ?? ""
            entries.append(PeptideEntry(id: id, name: "Peptide", count: group.count, latestAmount: latestAmount))
        }
        byPeptideEntries = entries

        var seenSites: Set<String> = []
        var orderedSites: [String] = []
        for log in takenLogs {
            guard let siteLabel = log.spot?.title ?? log.site?.title, !siteLabel.isEmpty else { continue }
            if seenSites.insert(siteLabel).inserted {
                orderedSites.append(siteLabel)
            }
        }
        sitesUsed = orderedSites

        var collectedNotes: [NoteEntry] = []
        for log in windowLogs {
            let trimmed = log.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let name = peptideByID[log.peptideID]?.name ?? "Peptide"
            collectedNotes.append(NoteEntry(dayKey: log.dayKey, peptideName: name, text: trimmed))
        }
        let windowJournalNotes = journalNotes
            .filter { range.contains($0.dateKey) && (peptideID == nil || peptideID == $0.peptideID) }
            .sorted { $0.dateKey < $1.dateKey }
        for note in windowJournalNotes {
            let trimmed = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let name = note.peptideID.flatMap { peptideByID[$0]?.name } ?? "General"
            collectedNotes.append(NoteEntry(dayKey: note.dateKey, peptideName: name, text: trimmed))
        }
        notes = collectedNotes.sorted { $0.dayKey < $1.dayKey }

        containsSampleData = windowLogs.contains(where: \.isSample)
            || windowJournalNotes.contains(where: \.isSample)
            || entries.contains { peptideByID[$0.id]?.isSample == true }
    }

    func exportText(includeNotes: Bool, includeTimeline: Bool = false) -> String {
        var lines: [String] = [
            period == .week ? "Along — Weekly Protocol Summary" : "Along — Protocol Summary",
            "Period: \(dateRangeLabel)"
        ]
        if let scope { lines.append("Peptide: \(scope)") }
        if containsSampleData {
            lines.append("Notice: Includes fictional sample records from preview mode.")
        }
        lines.append("")
        if takenCount == 0 && skippedCount == 0 {
            lines.append("Doses recorded: 0")
        } else {
            var countLine = "Doses recorded: \(takenCount) taken"
            if skippedCount > 0 {
                countLine += " (\(skippedCount) marked skipped)"
            }
            lines.append(countLine)
        }

        if !byPeptideEntries.isEmpty {
            lines.append("")
            lines.append("By peptide:")
            for entry in byPeptideEntries {
                let doseWord = entry.count == 1 ? "dose" : "doses"
                let amountPart = entry.latestAmount.isEmpty ? "" : " · latest recorded: \(entry.latestAmount)"
                lines.append("• \(entry.name): \(entry.count) \(doseWord)\(amountPart)")
            }
        }

        if !sitesUsed.isEmpty {
            lines.append("")
            lines.append("Pin sites recorded:")
            lines.append(sitesUsed.joined(separator: ", "))
        }

        if includeTimeline && !timeline.isEmpty {
            lines.append("")
            lines.append("Dose history")
            lines.append(contentsOf: timeline)
        }
        if includeNotes && !notes.isEmpty {
            lines.append("")
            lines.append("Notes:")
            for note in notes {
                lines.append("• \(note.dayKey) (\(note.peptideName)): \(note.text)")
            }
        } else if !includeNotes && !notes.isEmpty {
            lines.append("")
            lines.append("Personal notes omitted (\(notes.count) saved in this period).")
        }

        lines.append("")
        lines.append(Self.exportFooter)
        return lines.joined(separator: "\n")
    }
}

/// Keeps the reported day stable when setup resumes in another time zone.
struct SetupInjection: Codable, Equatable {
    var id = UUID()
    var takenAt: Date
    var dayKey: String
    var site: InjectionSite?

    func log(for peptide: TrackedPeptide) -> DoseLog {
        // A single, scheduled occurrence on this day can be answered even when
        // the person logged a different actual time. Never guess between slots.
        let times = peptide.schedule.sortedTimes
        let time = times.count == 1 && ProtocolSchedule.isDue(peptide, on: dayKey) ? times.first : nil
        var log = DoseLog(answering: DoseSlot(peptide: peptide, dayKey: dayKey, time: time), at: takenAt)
        log.id = id
        log.site = site
        return log
    }
}

extension SetupDraft {
    /// Scheduled doses for the 7 days from `key`, using the same engine and
    /// start day the protocol will have after setup.
    func firstWeek(starting key: String) -> [(key: String, slots: [DoseSlot])] {
        let peptides = initialPeptides(startKey: key)
        return (0..<7).compactMap { offset in
            guard let day = ProtocolSchedule.key(key, adding: offset) else { return nil }
            return (day, ProtocolSchedule.slots(on: day, peptides: peptides, logs: [])
                .filter { !$0.isExtra }.sorted { ($0.time?.minutes ?? 0) < ($1.time?.minutes ?? 0) })
        }
    }

    /// The first scheduled dose on or after `key`, if any peptide has a schedule.
    func firstScheduledDose(from key: String) -> DoseSlot? {
        firstWeek(starting: key).lazy.compactMap(\.slots.first).first
    }

    /// Records "I've taken it" for a setup peptide today. The record becomes a
    /// real dose log, answering today's slot when there is one, when setup finishes.
    mutating func markTakenToday(_ name: String, at moment: Date = .now, timeZone: TimeZone = .current) {
        guard compounds.contains(name), let key = DayIdentity.key(for: moment, timeZone: timeZone) else { return }
        lastInjections[name] = SetupInjection(takenAt: moment, dayKey: key)
    }

    /// The preview uses the same schedule engine and start day as setup.
    func previewWeek(starting key: String) -> [(key: String, scheduled: Bool)] {
        let peptides = initialPeptides(startKey: key)
        return (0..<7).compactMap { offset in
            guard let day = ProtocolSchedule.key(key, adding: offset) else { return nil }
            return (day, peptides.contains { ProtocolSchedule.isDue($0, on: day) })
        }
    }

    /// The person's own setup answers as a starting protocol. Amounts stay
    /// empty: only the person can enter a dose.
    func initialPeptides(startKey: String) -> [TrackedPeptide] {
        compounds.prefix(TrackedPeptide.limit).map { name in
            TrackedPeptide(name: name, schedule: schedule(for: name), startKey: startKey)
        }
    }
}

extension Journal {
    var protocolPeptides: [TrackedPeptide] { peptides ?? [] }
    var activePeptides: [TrackedPeptide] { protocolPeptides.filter { !$0.isPaused } }
    var protocolLogs: [DoseLog] { doseLogs ?? [] }

    /// Keep an existing record for a slot, including richer records restored
    /// from backup. Returning false aborts the entire setup transaction.
    mutating func adoptSetupInjections(_ entries: [String: SetupInjection], now: Date) -> Bool {
        var logs = protocolLogs
        for (name, entry) in entries {
            guard let peptide = protocolPeptides.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
                  entry.takenAt <= now else { return false }
            let log = entry.log(for: peptide)
            let recorded = logs.contains { other in
                other.id == log.id || (other.peptideID == log.peptideID && other.dayKey == log.dayKey
                    && (other.takenAt == log.takenAt || (log.scheduledTime != nil && other.scheduledTime == log.scheduledTime)))
            }
            if !recorded { logs.append(log) }
        }
        guard logs.count <= DoseLog.limit else { return false }
        doseLogs = logs
        return true
    }

    /// Places each labeled setup vial on the shelf. Amounts and lots are exactly
    /// what the person typed. Logging never changes these records.
    mutating func adoptSetupVials(from setup: SetupDraft, addedKey: String, now: Date = .now) {
        var vials = vault
        for name in setup.compounds {
            guard let draft = setup.setupVials[name], draft.hasLabel, let amount = draft.labelAmount,
                  let peptide = protocolPeptides.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
                  !vials.contains(where: { !$0.isSample && $0.peptideName.caseInsensitiveCompare(name) == .orderedSame })
            else { continue }
            let lot = draft.lot.trimmingCharacters(in: .whitespacesAndNewlines)
            let details = lot.isEmpty ? nil : VaultDetails(lot: lot).normalized
            let vial = VaultVial(peptideID: peptide.id, peptideName: peptide.name, color: peptide.color,
                                labelAmount: amount, labelUnit: draft.labelUnit, addedKey: addedKey, details: details)
            guard vial.isValid(now: now), vials.count < VaultVial.limit else { continue }
            vials.append(vial)
        }
        vaultVials = vials
    }

    /// Adds setup peptides not already tracked, matching names case-insensitively,
    /// so finishing setup twice never duplicates a protocol.
    mutating func adoptSetupPeptides(_ incoming: [TrackedPeptide]) {
        var list = protocolPeptides
        for peptide in incoming where list.count < TrackedPeptide.limit
            && !list.contains(where: { $0.name.caseInsensitiveCompare(peptide.name) == .orderedSame }) {
            list.append(peptide)
        }
        peptides = list
    }
}

extension Journal {
    /// Fictional records for design review. Every item is flagged as a sample
    /// and the journal is marked as containing sample data.
    mutating func addSampleProtocol(now: Date = .now, calendar: Calendar = .current) {
        guard let today = DayIdentity.key(for: now, timeZone: calendar.timeZone),
              let weeklyStart = ProtocolSchedule.key(today, adding: -23) else { return }
        let morning = DoseTime(hour: 8, minute: 0), evening = DoseTime(hour: 20, minute: 0)
        let samples = [
            TrackedPeptide(name: "Tirzepatide", amount: 2.5, unit: .mg, schedule: .on([ProtocolSchedule.weekday(of: weeklyStart) ?? 2], at: morning), startKey: weeklyStart, isSample: true),
            TrackedPeptide(name: "BPC-157", amount: 250, unit: .mcg, schedule: DoseSchedule(kind: .daily, times: [morning, evening]), startKey: ProtocolSchedule.key(today, adding: -13) ?? today, isSample: true),
            TrackedPeptide(name: "GHK-Cu", amount: 1, unit: .mg, schedule: .on([2, 4, 6], at: DoseTime(hour: 21, minute: 0)), startKey: ProtocolSchedule.key(today, adding: -20) ?? today, isSample: true),
        ]
        let notes = ["Slept well.", "A little tired today.", "Felt good after training."]
        var logs: [DoseLog] = [], counter = 0
        // Exact spots, so the 3D heat map has history. A fixed cycle of
        // fictional records — not a rotation recommendation.
        let spots = ["abdomen.left.lower.1", "abdomen.right.lower.2", "thigh.left.1", "thigh.right.2", "abdomen.left.upper.3",
                     "delt.left.1", "abdomen.right.upper.1", "thigh.left.3", "ventroglute.right.1", "abdomen.left.lower.2"]
            .compactMap(InjectionSpot.init(id:))
        var spotIndex = 0
        for offset in -20...0 {
            guard let key = ProtocolSchedule.key(today, adding: offset) else { continue }
            for slot in ProtocolSchedule.slots(on: key, peptides: samples, logs: []) {
                guard let time = slot.time, let moment = time.date(on: key, timeZone: calendar.timeZone), moment < now else { continue }
                counter += 1
                if counter % 7 == 0 { continue }
                let skipped = counter % 13 == 0
                let spot = skipped ? nil : spots[spotIndex % spots.count]
                logs.append(DoseLog(peptideID: slot.peptide.id, dayKey: key, scheduledTime: time, status: skipped ? .skipped : .taken,
                                    takenAt: moment.addingTimeInterval(Double(counter % 4) * 420), amount: slot.peptide.amount, unit: slot.peptide.unit,
                                    site: spot?.legacySite, spot: spot, note: counter % 9 == 0 ? notes[counter % notes.count] : "", isSample: true))
                if !skipped { spotIndex += 1 }
            }
        }
        peptides = samples
        doseLogs = logs
        hasSampleData = true
        addSampleVault(now: now, calendar: calendar)
    }
}
