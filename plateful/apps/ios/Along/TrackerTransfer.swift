import Foundation

/// CSV is an exchange format, not a backup. A preview contains a staged
/// journal, never an in-place mutation. No date ordering, time or units are guessed.
enum TrackerTransfer {
    struct Problem: LocalizedError, Equatable {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    struct Options: Equatable {
        /// `iso` until someone says which way round "1/2/2025" goes, or only one way fits the file.
        enum DateOrder: String, CaseIterable { case iso, day, month }
        var order = DateOrder.iso
        var weightUnit: WeightUnit?
        var doseUnit: DoseUnit?
        /// For doses that only have a date.
        var time: DoseTime?
        var confirmTaken = false
    }

    /// What a file can leave open. Along asks about these instead of guessing.
    enum Question: CaseIterable { case dates, taken, time, doseUnit, weightUnit }

    struct Preview {
        let original: Journal
        var result: Journal
        var issues = [String]()
        var ignored = [String]()
        var examples = [String]()
        /// The date order that was used, chosen or implied by the file.
        var order = Options.DateOrder.iso
        /// A date from the file that reads both ways, to ask about in words.
        var example: (text: String, dayFirst: String, monthFirst: String)?
        /// Questions this file raises, answered or not.
        var asks = Set<Question>()
        /// Records still left out because a question has no answer.
        var waiting = 0
        /// Records the journal already has, as when an updated file is imported again.
        var known = 0
        var doseCount: Int { result.protocolLogs.count - original.protocolLogs.count }
        var noteCount: Int { result.journalNotes.count - original.journalNotes.count }
        var weightCount: Int { result.weights.count - original.weights.count }
        var feelingCount: Int { (result.feelings?.count ?? 0) - (original.feelings?.count ?? 0) }
        var count: Int { doseCount + noteCount + weightCount + feelingCount }
        var addedNames: [String] { result.protocolPeptides.dropFirst(original.protocolPeptides.count).map(\.name) }

        func confirmed(against journal: Journal, now: Date = .now) throws -> Journal {
            guard original == journal, count > 0 else { throw Problem("Your journal has changed. Review the file again.") }
            _ = try JournalBackup.make(from: result, now: now).encoded(now: now)
            return result
        }
    }

    static let maximumBytes = 4 * 1024 * 1024
    private static let fields = ["Date", "Time", "Peptide", "Dose", "Dose unit", "Status", "Site", "Weight", "Weight unit", "Notes", "Type"]
    private static let feelingFields = FeelingEntry.Measure.allCases.map(\.rawValue) + ["No symptoms", "Symptom severity"]
    private static let aliases = [
        ["date", "day", "shotdate", "dosedate", "weighindate"],
        ["time", "shottime", "dosetime"],
        ["peptide", "medication", "medicationname", "compound", "drug", "shot"],
        ["dose", "dosage", "amount", "doseamount", "dosemg", "dosemcg"],
        ["doseunit", "dosageunit", "amountunit", "unit"],
        ["status", "taken", "dosestatus"],
        ["site", "injectionsite", "shotsite"],
        ["weight", "weightkg", "weightlb", "weightlbs", "bodyweight"],
        ["weightunit", "weightunits"],
        ["notes", "note", "shotnotes", "comment"],
        ["type", "recordtype"]
    ]
    private static let noteColumn = 9
    private static func key(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func preview(_ data: Data, journal: Journal, options: Options = Options(), now: Date = .now,
                        zone: TimeZone = .current) throws -> Preview {
        guard !journal.hasSampleData else { throw Problem("Import is unavailable in a sample journal.") }
        let rows = try parse(data)
        guard let headers = rows.first, rows.count > 1 else { throw Problem("Choose a CSV with a header row and at least one record.") }
        let keys = headers.map(key)
        let mapping = try aliases.enumerated().map { index, names -> Int? in
            let matches = keys.indices.filter { names.contains(keys[$0]) }
            // Several note columns are fine: they are read together.
            guard matches.count < 2 || index == noteColumn else { throw Problem("Keep only one \(fields[index]) column.") }
            return matches.first
        }
        guard mapping[0] != nil, [2, 7, 9].contains(where: { mapping[$0] != nil }) else {
            throw Problem("Include a Date column and at least one of Shot, Peptide, Weight or Notes.")
        }
        let calendar = DayIdentity.calendar(in: zone)
        var plan = Preview(original: journal, result: journal)
        let noteIndices = keys.indices.filter { aliases[noteColumn].contains(keys[$0]) }
        plan.ignored = headers.indices.filter { !mapping.contains($0) && !noteIndices.contains($0) }.map { String(headers[$0].prefix(50)) }
        plan.order = options.order
        if plan.order == .iso, let column = mapping[0] {
            plan.order = impliedOrder(rows.dropFirst().compactMap { $0.indices.contains(column) ? splitDateTime(clean($0[column])).date : nil }) ?? .iso
        }
        let hasFeelingColumns = headers == fields + feelingFields
        let along = headers == fields || hasFeelingColumns
        if hasFeelingColumns { plan.ignored = [] }
        var feelingDays = Dictionary(journal.orderedFeelings.map { ($0.dayKey, $0) }, uniquingKeysWith: { first, _ in first })
        let today = DayIdentity.key(for: now, timeZone: zone) ?? ""
        var byName = Dictionary(grouping: journal.protocolPeptides, by: { $0.name.lowercased() })
        var weights = Dictionary(journal.weights.compactMap { entry in
            (entry.dateKey ?? DayIdentity.key(for: entry.date, timeZone: zone)).map { ($0, entry.kilograms) }
        }, uniquingKeysWith: { first, _ in first })
        var notes = Set(journal.journalNotes.map { NoteKey(day: $0.dateKey, peptide: $0.peptideID, text: $0.text) })
        var doses = Set(journal.protocolLogs.map { DoseKey(id: $0.peptideID, date: $0.takenAt) })
        var newPeptides = [TrackedPeptide]()
        var newLogs = [DoseLog]()
        var newNotes = [JournalNote]()
        var weightRows = [WeightEntry]()
        for (index, row) in rows.enumerated().dropFirst() {
            if index.isMultiple(of: 50) { try Task.checkCancellation() }
            let rowNumber = index + 1
            func issue(_ message: String) { plan.issues.append("Row \(rowNumber) · \(message)") }
            func example(_ value: String) { if plan.examples.count < 6 { plan.examples.append(value) } }
            guard row.count == headers.count else { issue("Wrong number of columns"); continue }
            func text(at index: Int) -> String {
                let raw = row[index]
                return clean(along && raw.hasPrefix("'") ? String(raw.dropFirst()) : raw)
            }
            func cell(_ column: Int) -> String { mapping[column].map(text(at:)) ?? "" }
            func header(_ column: Int) -> String { mapping[column].map { keys[$0] } ?? "" }
            func units(_ names: String..., same: [String: String]) -> Set<String> {
                Set(names.map { $0.lowercased() }.filter { !$0.isEmpty }.map { same[$0] ?? $0 })
            }

            // The date comes first: a row that can't be added raises no questions.
            let stamp = splitDateTime(cell(0))
            let time = cell(1).isEmpty ? stamp.time : cell(1)
            let orders: [Options.DateOrder] = plan.order == .iso ? [.day, .month] : [plan.order]
            guard let written = orders.compactMap({ dateKey(stamp.date, order: $0) }).min() else {
                issue(cell(0).isEmpty ? "No date" : "Can’t read the date “\(cell(0).prefix(40))”")
                continue
            }
            let clock = time.isEmpty ? nil : timestamp(day: written, time: time, calendar: calendar)
            // A date cell with its own time zone names an instant, so its day is the day it was here.
            let date = cell(1).isEmpty && hasOffset(time) ? clock.flatMap { DayIdentity.key(for: $0, timeZone: zone) } ?? written : written
            guard date <= today, let day = DayIdentity.date(for: date, timeZone: zone) else { issue("\(stamp.date) hasn’t happened yet"); continue }
            let shown = DayIdentity.formatted(key: date, rawDate: day)

            let type = cell(10).lowercased()
            let name = cell(2)
            let hasDose = type == "dose" || type == "shot" || (!["note", "check-in"].contains(type) && (!name.isEmpty || !cell(3).isEmpty))
            // The name can carry the amount: "Example 2.5mg".
            let shot = cell(3).isEmpty ? splitShot(name) : (name: name, amount: cell(3))
            let amount = splitQuantity(shot.amount)
            let amountUnits = units(amount.unit, cell(4), ["dosemg": "mg", "dosemcg": "mcg"][header(3)] ?? "", same: ["µg": "mcg", "μg": "mcg"])
            let status: DoseLog.Status? = switch cell(5).lowercased() {
            case "taken", "true", "1", "yes", "completed", "": .taken
            case "skipped": .skipped
            default: nil
            }
            let doseProblem: String? = if !hasDose { nil }
                else if !JournalValidation.text(shot.name, limit: TrackedPeptide.nameLimit, required: true) || shot.name.contains(where: { $0.isNewline || $0 == "\t" }) {
                    "Check the peptide’s name"
                } else if status == nil { "Dose not marked taken or skipped" }
                else if !time.isEmpty && clock == nil { "Can’t read the time “\(time.prefix(30))”" }
                else { nil }
            let weight = splitQuantity(cell(7))
            let weightLabel = header(7).replacingOccurrences(of: "weight", with: "")
            let weightUnits = units(weight.unit, cell(8), ["kg", "lb", "lbs"].contains(weightLabel) ? weightLabel : "", same: ["lbs": "lb"])

            // Raise everything the row leaves open at once, so nobody answers one question at a time.
            var raised = Set<Question>()
            if let numeric = numericDate(stamp.date), !numeric.yearFirst {
                raised.insert(.dates)
                if plan.example == nil, numeric.first != numeric.second,
                   let dayFirst = dateKey(stamp.date, order: .day), let monthFirst = dateKey(stamp.date, order: .month) {
                    plan.example = (stamp.date, dayFirst, monthFirst)
                }
            }
            if hasDose, doseProblem == nil {
                if cell(5).isEmpty { raised.insert(.taken) }
                if time.isEmpty { raised.insert(.time) }
                if status == .taken, !shot.amount.isEmpty, amountUnits.isEmpty { raised.insert(.doseUnit) }
            }
            if !cell(7).isEmpty, weightUnits.isEmpty { raised.insert(.weightUnit) }
            plan.asks.formUnion(raised)
            let open = raised.filter { question in
                switch question {
                case .dates: plan.order == .iso
                case .taken: !options.confirmTaken
                case .time: options.time == nil
                case .doseUnit: options.doseUnit == nil
                case .weightUnit: options.weightUnit == nil
                }
            }
            if open.contains(.dates) {
                plan.waiting += max(1, (hasDose ? 1 : 0) + (cell(7).isEmpty ? 0 : 1))
                continue
            }

            if type == "check-in", hasFeelingColumns {
                let extra = row.dropFirst(fields.count)
                var item = FeelingEntry(dayKey: date, note: cell(9))
                for (measure, value) in zip(FeelingEntry.Measure.allCases, extra) where !value.isEmpty {
                    item.ratings[measure.rawValue] = Int(value) ?? -1
                }
                guard let symptomData = extra.last,
                      let symptoms = try? JSONDecoder().decode([String: Int].self, from: Data(symptomData.utf8)),
                      let free = extra.dropLast().last, ["yes", ""].contains(free) else {
                    issue("Invalid check-in symptoms")
                    continue
                }
                item.symptoms = symptoms
                item.symptomFree = free == "yes"
                guard item.isValid(now: now) else { issue("Check ratings and symptom severity"); continue }
                if let kept = feelingDays[date] {
                    let isSame = kept.ratings == item.ratings && kept.symptoms == item.symptoms && kept.symptomFree == item.symptomFree && kept.note == item.note
                    if isSame { plan.known += 1 } else { issue("There’s already a different check-in for \(shown)") }
                    continue
                }
                feelingDays[date] = item
                if plan.result.feelings == nil { plan.result.feelings = [] }
                plan.result.feelings?.append(item)
                example("\(shown) · \(item.summary.prefix(80))")
                continue
            }
            guard ["", "weight", "dose", "shot", "note"].contains(type) else { issue("Unsupported record type"); continue }
            let note = noteIndices.map(text(at:)).filter { !$0.isEmpty }.joined(separator: "\n").replacingOccurrences(of: "\r\n", with: "\n")
            if open.contains(.weightUnit) {
                plan.waiting += 1
            } else if !cell(7).isEmpty {
                let unit = weightUnits.first.map { WeightUnit(rawValue: $0) } ?? options.weightUnit
                if let unit, weightUnits.count < 2, let raw = Double(weight.amount), JournalValidation.weight(unit.kilograms(raw)) {
                    let kilograms = unit.kilograms(raw)
                    if let kept = weights[date] {
                        if abs(kept - kilograms) < 0.05 { plan.known += 1 }
                        else { issue("One weigh-in is kept per day, so \(weight.amount) \(unit.rawValue) on \(shown) is left out") }
                    } else {
                        weights[date] = kilograms
                        weightRows.append(WeightEntry(date: day, kilograms: kilograms, dateKey: date))
                        example("\(shown) · \(weight.amount) \(unit.rawValue)")
                    }
                } else { issue("Check the weight and its unit") }
            }
            if hasDose {
                if !open.isDisjoint(with: [.taken, .time, .doseUnit]) { plan.waiting += 1; continue }
                do {
                    if let doseProblem { throw Problem(doseProblem) }
                    let peptideName = shot.name
                    guard let status, let moment = clock ?? options.time?.date(on: date, timeZone: zone) else { throw Problem("Invalid dose details") }
                    guard moment <= now else { throw Problem("This dose hasn’t happened yet") }
                    let matches = byName[peptideName.lowercased()] ?? []
                    guard matches.count <= 1 else { throw Problem("More than one peptide matches this name") }
                    let tracked = matches.first ?? TrackedPeptide(name: peptideName, schedule: .unscheduled, startKey: date,
                                                                isPaused: true, doseRemindersEnabled: false)
                    var log = DoseLog(peptideID: tracked.id, dayKey: date, status: status, takenAt: moment)
                    // A skipped dose has no amount or site, whatever the plan was.
                    if !shot.amount.isEmpty && status == .taken {
                        guard amountUnits.count < 2, let unit = amountUnits.first.map({ DoseUnit(rawValue: $0) }) ?? options.doseUnit,
                              let value = Double(amount.amount), value > 0 else { throw Problem("Check the dose amount and unit") }
                        log.amount = value
                        log.unit = unit
                    }
                    // Nothing about the dose is lost over a site or a note Along can't hold as it is.
                    var remarks = [String]()
                    var siteLine = ""
                    if !cell(6).isEmpty && status == .taken {
                        log.site = site(cell(6))
                        if log.site == nil {
                            siteLine = "\nSite: \(cell(6).prefix(60))"
                            remarks.append("“\(cell(6).prefix(60))” isn’t on the body map, so it’s kept in the note")
                        }
                    }
                    let room = DoseLog.noteLimit - siteLine.count
                    if note.count > room { remarks.append("This note is long, so only the start of it fits") }
                    log.note = ((note.count > room ? note.prefix(room - 1) + "…" : note) + siteLine).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard log.isValid(now: now), tracked.isValid else { throw Problem("Invalid dose details") }
                    guard doses.insert(DoseKey(id: tracked.id, date: moment)).inserted else { plan.known += 1; continue }
                    if matches.isEmpty {
                        byName[peptideName.lowercased()] = [tracked]
                        newPeptides.append(tracked)
                    }
                    newLogs.append(log)
                    remarks.forEach(issue)
                    example("\(shown)\(time.isEmpty ? "" : ", \(time)") · \(peptideName) · \(log.amountText ?? status.rawValue)")
                } catch { issue(error.localizedDescription) }
            } else if !note.isEmpty {
                let matches = byName[name.lowercased()] ?? []
                if !name.isEmpty && matches.count != 1 { issue("Note needs an existing peptide or a blank Peptide column"); continue }
                let item = JournalNote(dateKey: date, text: note, peptideID: matches.first?.id)
                guard item.isValid(now: now) else { issue("Check note length and characters"); continue }
                guard notes.insert(NoteKey(day: date, peptide: item.peptideID, text: note)).inserted else { plan.known += 1; continue }
                newNotes.append(item)
                example("\(shown) · \(note.prefix(60))")
            } else if cell(7).isEmpty { issue("No supported records") }
        }
        guard journal.protocolPeptides.count + newPeptides.count <= TrackedPeptide.limit,
              journal.protocolLogs.count + newLogs.count <= DoseLog.limit,
              journal.weights.count + weightRows.count <= JournalBackup.maximumRecords,
              feelingDays.count <= JournalBackup.maximumRecords,
              journal.journalNotes.count + newNotes.count <= JournalNote.limit else {
            throw Problem("This import would exceed journal limits. Choose a smaller file.")
        }
        var colors = journal.protocolPeptides.map(\.displayColor)
        for index in newPeptides.indices {
            newPeptides[index].color = .distinct(for: newPeptides[index].category, among: colors)
            colors.append(newPeptides[index].displayColor)
        }
        if !newPeptides.isEmpty { plan.result.peptides = journal.protocolPeptides + newPeptides }
        if !newLogs.isEmpty { plan.result.doseLogs = journal.protocolLogs + newLogs }
        if !newNotes.isEmpty { plan.result.notes = journal.journalNotes + newNotes }
        plan.result.weights.append(contentsOf: weightRows)
        return plan
    }

    private struct NoteKey: Hashable { let day: String; let peptide: UUID?; let text: String }
    private struct DoseKey: Hashable {
        let id: UUID
        let minute: Int
        init(id: UUID, date: Date) { self.id = id; minute = Int(floor(date.timeIntervalSince1970 / 60)) }
    }

    /// Trims a cell, and turns the non-breaking spaces iPhones put before "AM" into plain ones.
    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202f}", with: " ").replacingOccurrences(of: "\u{a0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let stampPattern = #/(.+?)(?:T|,?\s+(?:at\s+)?)(\d{1,2}:\d{2}.*)/#

    /// The date cell may hold the time too: "2025-01-14 08:32", "1/14/2025, 8:32 AM", "Jan 14, 2025 at 8:32 AM".
    private static func splitDateTime(_ cell: String) -> (date: String, time: String) {
        guard cell.contains(":"), let match = cell.wholeMatch(of: stampPattern) else { return (cell, "") }
        return (String(match.1), String(match.2))
    }

    private static func hasOffset(_ time: String) -> Bool { time.hasSuffix("Z") || time.contains { $0 == "+" || $0 == "-" } }

    private static func numericDate(_ value: String) -> (first: Int, second: Int, year: Int, yearFirst: Bool)? {
        let parts = value.split(omittingEmptySubsequences: false) { "/.-".contains($0) }
        guard parts.count == 3, parts.allSatisfy({ (1...4).contains($0.count) && $0.allSatisfy(\.isNumber) }),
              let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2]) else { return nil }
        if parts[0].count == 4 { return (b, c, a, true) }
        guard [2, 4].contains(parts[2].count) else { return nil }
        return (a, b, parts[2].count == 2 ? 2000 + c : c, false)
    }

    /// Day first or month first, when only one of them fits every date in the file.
    private static func impliedOrder(_ dates: [String]) -> Options.DateOrder? {
        let numeric = dates.compactMap(numericDate).filter { !$0.yearFirst }
        let day = numeric.contains { $0.first > 12 }, month = numeric.contains { $0.second > 12 }
        return day == month ? nil : day ? .day : .month
    }

    private static func dateKey(_ value: String, order: Options.DateOrder) -> String? {
        if DayIdentity.isValid(value) { return value }
        func make(_ year: Int, _ month: Int, _ day: Int) -> String? {
            let result = String(format: "%04d-%02d-%02d", year, month, day)
            return DayIdentity.isValid(result) ? result : nil
        }
        if let date = numericDate(value) {
            if date.yearFirst { return make(date.year, date.first, date.second) }
            guard order != .iso else { return nil }
            return order == .day ? make(date.year, date.second, date.first) : make(date.year, date.first, date.second)
        }
        // "Jan 14, 2025" or "Tue 14 January 2025"
        let words = value.lowercased().split { !$0.isLetter && !$0.isNumber }
        let numbers = words.compactMap { Int($0.prefix { $0.isNumber }) }
        guard numbers.count == 2, let year = numbers.first(where: { $0 > 31 }), let day = numbers.first(where: { $0 <= 31 }),
              let month = words.lazy.compactMap({ word in months.firstIndex { word.hasPrefix($0) } }).first else { return nil }
        return make(year, month + 1, day)
    }
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// Other apps have their own names for the same places: "Stomach - Upper Left", "R thigh", "Buttock (left)".
    private static func site(_ text: String) -> InjectionSite? {
        let token = key(text)
        if let exact = InjectionSite.allCases.first(where: { [$0.title, $0.shortTitle, $0.rawValue].map(key).contains(token) }) { return exact }
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        let left = !words.isDisjoint(with: ["left", "l"]), right = !words.isDisjoint(with: ["right", "r"])
        // Without a side, or with both, it can't be placed.
        guard left != right else { return nil }
        let places: [(Set<String>, InjectionSite, InjectionSite)] = [
            (["abdomen", "abdominal", "stomach", "belly", "tummy"], .abdomenLeft, .abdomenRight),
            (["thigh", "leg", "quad"], .thighLeft, .thighRight),
            (["arm", "deltoid", "delt", "triceps"], .armLeft, .armRight),
            (["glute", "buttock", "buttocks", "butt"], .gluteLeft, .gluteRight)
        ]
        let found = places.filter { !words.isDisjoint(with: $0.0) }
        return found.count == 1 ? (left ? found[0].1 : found[0].2) : nil
    }

    private static let clockPattern = #/(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d{1,9})?)?\s*(?:([ap])\.?m?\.?)?\s*(?:(z)|([+-])(\d{2}):?(\d{2}))?/#.ignoresCase()

    /// "14:30", "2:30 PM", "14:30:05", "14:30:05+01:00", or a full date and time when travel moved the day.
    private static func timestamp(day: String, time: String, calendar: Calendar) -> Date? {
        guard !time.isEmpty, time.utf8.count <= 30 else { return nil }
        if time.contains("T") { return ISO8601DateFormatter().date(from: time) }
        guard let match = time.wholeMatch(of: clockPattern)?.output, var hour = Int(match.1), let minute = Int(match.2), minute < 60 else { return nil }
        if let half = match.4 {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (half.lowercased() == "p" ? 12 : 0)
        }
        let second = match.3.flatMap { Int($0) } ?? 0
        let date = day.split(separator: "-").compactMap { Int($0) }
        guard hour < 24, second < 60, date.count == 3 else { return nil }
        var calendar = calendar
        if match.5 != nil { calendar.timeZone = TimeZone(secondsFromGMT: 0)! }
        if let sign = match.6, let hours = match.7.flatMap({ Int($0) }), let minutes = match.8.flatMap({ Int($0) }) {
            guard hours <= 14, minutes < 60, let zone = TimeZone(secondsFromGMT: (hours * 60 + minutes) * (sign == "-" ? -60 : 60)) else { return nil }
            calendar.timeZone = zone
        }
        return calendar.date(from: DateComponents(year: date[0], month: date[1], day: date[2], hour: hour, minute: minute, second: second))
    }

    private static func splitQuantity(_ value: String) -> (amount: String, unit: String) {
        let amount = value.prefix { $0.isNumber || $0 == "." || $0 == "," }
        let unit = String(value.dropFirst(amount.count)).trimmingCharacters(in: .whitespaces)
        // "2,5" is a decimal comma; "1,000" could be either, so it stays unreadable.
        let digits = amount.split(separator: ",", omittingEmptySubsequences: false)
        let decimal = digits.count == 2 && (1...2).contains(digits[1].count) && !amount.contains(".")
        return (decimal ? digits.joined(separator: ".") : String(amount), unit)
    }

    private static func splitShot(_ name: String) -> (name: String, amount: String) {
        guard name.utf8.count <= 512, let tail = name.range(of: #"\s+[0-9]+(?:[.,][0-9]+)?\s*(?:mg|mcg|µg|μg|iu|ml|units)$"#,
                                                            options: [.regularExpression, .caseInsensitive]) else { return (name, "") }
        return (String(name[..<tail.lowerBound]), String(name[tail]).trimmingCharacters(in: .whitespaces))
    }

    // A bounded RFC 4180 reader. Quoted commas, quotes, CRLF and multiline notes
    // stay in their source cells. Reject malformed quotes instead of shifting columns.
    private static func parse(_ data: Data) throws -> [[String]] {
        guard !data.isEmpty, data.count <= maximumBytes, let value = String(data: data, encoding: .utf8),
              !value.contains("\0") else { throw Problem("Choose a UTF-8 CSV up to 4 MB.") }
        var chars = value.makeIterator()
        var row = [String](), rows = [[String]](), field = ""
        var quoted = false, closed = false
        let malformed = Problem("Check the CSV quotation marks.")
        func finish(_ line: Bool) throws {
            row.append(field)
            field = ""
            closed = false
            guard row.count <= 150, rows.count <= 30_000 else { throw Problem("Choose a smaller file with up to 150 columns and 30,000 rows.") }
            if line {
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
            }
        }
        // Many spreadsheets save "CSV" with semicolons or tabs instead.
        let heading = value.prefix { !$0.isNewline }
        let separator: Character = heading.contains(",") ? "," : heading.contains(";") ? ";" : heading.contains("\t") ? "\t" : ","
        var start = true
        while let c = chars.next() {
            if start { start = false; if c == "\u{feff}" { continue } }
            if quoted {
                if c == "\"" { quoted = false; closed = true } else { field.append(c) }
            } else if c == separator || c.isNewline {
                try finish(c.isNewline)
            } else if c == "\"" && (closed || field.isEmpty) {
                if closed { field.append("\"") }
                quoted = true
                closed = false
            } else {
                guard !closed, c != "\"" else { throw malformed }
                field.append(c)
            }
        }
        guard !quoted else { throw malformed }
        if closed || !field.isEmpty || !row.isEmpty { try finish(true) }
        return rows
    }

    struct Report {
        struct Record {
            let day: String
            var time = ""
            var name = ""
            var amount = ""
            var unit = ""
            var status = ""
            var site = ""
            var weight = ""
            var weightUnit = ""
            var notes = ""
            let kind: String
            var feeling: FeelingEntry?
            var severity = ""
            var cells: [String] { [day, time, name, amount, unit, status, site, weight, weightUnit, notes, kind] }
            var detail: String {
                if let feeling { return feeling.summary }
                return [name, status.capitalized, amount.isEmpty ? "" : "\(amount) \(unit)", site,
                 weight.isEmpty ? "" : "\(weight) \(weightUnit)", notes].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }

        let days: ClosedRange<String>
        let records: [Record]
        var csv: Data {
            let includeRatings = records.contains { $0.feeling != nil }
            let lines = [includeRatings ? fields + feelingFields : fields] + records.map { record -> [String] in
                guard includeRatings else { return record.cells }
                guard let entry = record.feeling else { return record.cells + Array(repeating: "", count: feelingFields.count) }
                let ratings = FeelingEntry.Measure.allCases.map { entry.ratings[$0.rawValue].map(String.init) ?? "" }
                return record.cells + ratings + [entry.symptomFree ? "yes" : "", record.severity]
            }
            return Data(lines.map { $0.map(Self.csvCell).joined(separator: ",") }.joined(separator: "\r\n").utf8)
        }

        private static func csvCell(_ text: String) -> String {
            // Quoting alone does not disable spreadsheet formulas. Shield even
            // whitespace-prefixed expressions; escape literal apostrophes too.
            let check = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let protect = text.hasPrefix("'") || text.first?.isWhitespace == true ||
                check.first.map { "=+-@＝＋－＠".contains($0) } == true
            return "\"" + (protect ? "'" : "") + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }

        init(journal: Journal, days: ClosedRange<String>, doses: Bool, weights: Bool, notes: Bool, sites: Bool,
             checkIns: Bool = false, zone: TimeZone = .current) throws {
            guard !journal.hasSampleData else { throw Problem("Use a personal journal to export records.") }
            self.days = days
            var result = [Record]()
            let peptides = Dictionary(uniqueKeysWithValues: journal.protocolPeptides.filter { !$0.isSample }.map { ($0.id, $0.name) })
            let clock = DateFormatter()
            clock.locale = Locale(identifier: "en_US_POSIX")
            clock.timeZone = zone
            clock.dateFormat = "HH:mm:ssXXXXX"
            let absolute = ISO8601DateFormatter()
            if doses {
                for log in journal.protocolLogs where !log.isSample && days.contains(log.dayKey) {
                    guard let name = peptides[log.peptideID] else { continue }
                    let taken = log.status == .taken
                    let amount = taken ? log.amount.map { String($0) } ?? "" : ""
                    // Travel can move the timestamp to a different civil date.
                    // Preserve both the journal day and the absolute instant.
                    let time = DayIdentity.key(for: log.takenAt, timeZone: zone) == log.dayKey
                        ? clock.string(from: log.takenAt) : absolute.string(from: log.takenAt)
                    result.append(Record(day: log.dayKey, time: time, name: name,
                                         amount: amount, unit: amount.isEmpty ? "" : log.unit.title, status: log.status.rawValue,
                                         site: sites && taken ? log.site?.title ?? "" : "", notes: notes ? log.note : "", kind: "Dose"))
                }
            }
            if weights && journal.showWeight {
                for entry in journal.weights where !entry.isSample {
                    guard let day = entry.dateKey ?? DayIdentity.key(for: entry.date, timeZone: zone), days.contains(day) else { continue }
                    result.append(Record(day: day, weight: String(journal.weightUnit.display(entry.kilograms)),
                                         weightUnit: journal.weightUnit.rawValue, kind: "Weight"))
                }
            }
            if notes {
                for note in journal.journalNotes where !note.isSample && days.contains(note.dateKey) {
                    result.append(Record(day: note.dateKey, name: note.peptideID.flatMap { peptides[$0] } ?? "",
                                         notes: note.text, kind: "Note"))
                }
            }
            if checkIns {
                for var entry in journal.orderedFeelings where days.contains(entry.dayKey) {
                    if !notes { entry.note = "" }
                    let severity = try JSONEncoder().encode(entry.symptoms)
                    result.append(Record(day: entry.dayKey, notes: entry.note, kind: "Check-in", feeling: entry,
                                         severity: String(decoding: severity, as: UTF8.self)))
                }
            }
            records = result.sorted { ($0.day, $0.time) < ($1.day, $1.time) }
        }
    }
}
