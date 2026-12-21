import Foundation

/// CSV is an exchange format, not a backup. A preview contains a staged
/// journal, never an in-place mutation. No date ordering or units are guessed.
enum TrackerTransfer {
    struct Problem: LocalizedError, Equatable {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    struct Options: Equatable {
        enum DateOrder: String, CaseIterable { case iso = "YYYY-MM-DD", day = "D/M/YYYY", month = "M/D/YYYY" }
        var order = DateOrder.iso
        var weightUnit: WeightUnit?
        var confirmTaken = false
    }

    struct Preview {
        let original: Journal
        var result: Journal
        var issues = [String]()
        var ignored = [String]()
        var examples = [String]()
        var doseCount: Int { result.protocolLogs.count - original.protocolLogs.count }
        var noteCount: Int { result.journalNotes.count - original.journalNotes.count }
        var weightCount: Int { result.weights.count - original.weights.count }
        var feelingCount: Int { (result.feelings?.count ?? 0) - (original.feelings?.count ?? 0) }
        var count: Int { doseCount + noteCount + weightCount + feelingCount }
        var addedNames: [String] { result.protocolPeptides.dropFirst(original.protocolPeptides.count).map(\.name) }

        func confirmed(against journal: Journal, now: Date = .now) throws -> Journal {
            guard original == journal, count > 0 else { throw Problem("Your Along data has changed. Review the file again.") }
            _ = try JournalBackup.make(from: result, now: now).encoded(now: now)
            return result
        }
    }

    static let maximumBytes = 4 * 1024 * 1024
    private static let fields = ["Date", "Time", "Peptide", "Dose", "Dose unit", "Status", "Site", "Weight", "Weight unit", "Notes", "Type"]
    private static let feelingFields = FeelingEntry.Measure.allCases.map(\.rawValue) + ["No symptoms", "Symptom severity"]
    /// Along exports made before Skin and Pain existed (December 2026) still import.
    private static let legacyMeasures: [FeelingEntry.Measure] = [.mood, .energy, .sleep, .recovery, .appetite]
    private static let legacyFeelingFields = legacyMeasures.map(\.rawValue) + ["No symptoms", "Symptom severity"]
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
    private static func key(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func preview(_ data: Data, journal: Journal, options: Options = Options(), now: Date = .now,
                        zone: TimeZone = .current) throws -> Preview {
        guard !journal.hasSampleData else { throw Problem("Import is unavailable with sample data.") }
        let rows = try parse(data)
        guard let headers = rows.first, rows.count > 1 else { throw Problem("Choose a CSV with a header row and at least one record.") }
        let keys = headers.map(key)
        let mapping = try aliases.enumerated().map { index, names -> Int? in
            let matches = keys.indices.filter { names.contains(keys[$0]) }
            guard matches.count < 2 else { throw Problem("Keep only one \(fields[index]) column.") }
            return matches.first
        }
        guard mapping[0] != nil, [2, 7, 9].contains(where: { mapping[$0] != nil }) else {
            throw Problem("Include a Date column and at least one of Shot, Peptide, Weight or Notes.")
        }
        let clocks = ["HH:mm:ssXXXXX", "HH:mm:ss", "HH:mm", "h:mm a"].map { pattern in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = DayIdentity.calendar(in: zone)
            formatter.timeZone = zone
            formatter.isLenient = false
            formatter.dateFormat = "yyyy-MM-dd " + pattern
            return formatter
        }
        var plan = Preview(original: journal, result: journal)
        plan.ignored = headers.indices.filter { !mapping.contains($0) }.map { String(headers[$0].prefix(50)) }
        let feelingMeasures: [FeelingEntry.Measure]? = headers == fields + feelingFields ? FeelingEntry.Measure.allCases
            : headers == fields + legacyFeelingFields ? legacyMeasures : nil
        let hasFeelingColumns = feelingMeasures != nil
        let along = headers == fields || hasFeelingColumns
        if hasFeelingColumns { plan.ignored = [] }
        var feelingDays = Set(journal.orderedFeelings.map(\.dayKey))
        let today = DayIdentity.key(for: now, timeZone: zone) ?? ""
        var byName = Dictionary(grouping: journal.protocolPeptides, by: { $0.name.lowercased() })
        var weights = Set(journal.weights.compactMap { $0.dateKey ?? DayIdentity.key(for: $0.date, timeZone: zone) })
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
            func cell(_ column: Int) -> String {
                guard let i = mapping[column] else { return "" }
                let raw = row[i]
                let text = along && raw.hasPrefix("'") ? String(raw.dropFirst()) : raw
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            func header(_ column: Int) -> String { mapping[column].map { keys[$0] } ?? "" }
            guard let date = dateKey(cell(0), order: options.order), date <= today,
                  let day = DayIdentity.date(for: date, timeZone: zone) else { issue("Invalid or future date"); continue }
            let type = cell(10).lowercased()
            if type == "check-in", hasFeelingColumns {
                let extra = row.dropFirst(fields.count)
                var item = FeelingEntry(dayKey: date, note: cell(9))
                for (measure, value) in zip(feelingMeasures ?? [], extra) where !value.isEmpty {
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
                guard feelingDays.insert(date).inserted else { issue("Check-in already recorded for this date"); continue }
                if plan.result.feelings == nil { plan.result.feelings = [] }
                plan.result.feelings?.append(item)
                example("\(date) · \(item.summary.prefix(80))")
                continue
            }
            guard ["", "weight", "dose", "shot", "note"].contains(type) else { issue("Unsupported record type"); continue }
            let name = cell(2)
            let note = cell(9).replacingOccurrences(of: "\r\n", with: "\n")
            let hasDose = type == "dose" || type == "shot" || (type != "note" && (!name.isEmpty || !cell(3).isEmpty))
            if !cell(7).isEmpty {
                let weight = splitQuantity(cell(7))
                let labelled = header(7).replacingOccurrences(of: "weight", with: "")
                let label = ["kg", "lb", "lbs"].contains(labelled) ? labelled : ""
                let units = [weight.unit, cell(8), label].map { $0.lowercased() }.filter { !$0.isEmpty }
                    .map { $0 == "lbs" ? "lb" : $0 }
                let unit = units.isEmpty ? options.weightUnit : WeightUnit(rawValue: units[0])
                if let unit, Set(units).count <= 1, let raw = Double(weight.amount), JournalValidation.weight(unit.kilograms(raw)) {
                    if weights.insert(date).inserted {
                        weightRows.append(WeightEntry(date: day, kilograms: unit.kilograms(raw), dateKey: date))
                        example("\(date) · \(weight.amount) \(unit.rawValue)")
                    } else { issue("Weight already recorded for this date") }
                } else { issue("Check weight and specify kg or lb") }
            }
            if hasDose {
                do {
                    var peptideName = name
                    var amount = cell(3)
                    guard name.utf8.count <= 512 else { throw Problem("Check peptide name") }
                    if amount.isEmpty,
                       let tail = name.range(of: #"\s+[0-9]+(?:\.[0-9]+)?\s*(?:mg|mcg|µg|μg|iu|ml|units)$"#,
                                             options: [.regularExpression, .caseInsensitive]) {
                        peptideName = String(name[..<tail.lowerBound])
                        amount = String(name[tail]).trimmingCharacters(in: .whitespaces)
                    }
                    guard JournalValidation.text(peptideName, limit: TrackedPeptide.nameLimit, required: true),
                          !peptideName.contains("\n"), !peptideName.contains("\t") else { throw Problem("Check peptide name") }
                    let status: DoseLog.Status
                    switch cell(5).lowercased() {
                    case "taken", "true", "1", "yes", "completed": status = .taken
                    case "skipped": status = .skipped
                    case "" where options.confirmTaken: status = .taken
                    case "": throw Problem("Confirm the missing status or add a Status column")
                    default: throw Problem("Dose not marked taken or skipped")
                    }
                    guard let moment = timestamp(day: date, time: cell(1), clocks: clocks), moment <= now else {
                        throw Problem("Use a valid past time, e.g. 14:30")
                    }
                    let matches = byName[peptideName.lowercased()] ?? []
                    guard matches.count <= 1 else { throw Problem("More than one peptide matches this name") }
                    let tracked = matches.first ?? TrackedPeptide(name: peptideName, schedule: .unscheduled, startKey: date,
                                                                isPaused: true, doseRemindersEnabled: false)
                    var log = DoseLog(peptideID: tracked.id, dayKey: date, status: status, takenAt: moment, note: note)
                    if !amount.isEmpty {
                        let part = splitQuantity(amount)
                        let label = ["dosemg": "mg", "dosemcg": "mcg"][header(3)] ?? ""
                        let units = [part.unit, cell(4), label].map { $0.lowercased() }.filter { !$0.isEmpty }
                            .map { ["µg", "μg"].contains($0) ? "mcg" : $0 }
                        guard status == .taken, Set(units).count == 1, let unit = DoseUnit(rawValue: units[0]),
                              let value = Double(part.amount), value > 0 else { throw Problem("Check dose amount, unit or status") }
                        log.amount = value
                        log.unit = unit
                    }
                    if !cell(6).isEmpty {
                        let token = key(cell(6))
                        log.site = InjectionSite.allCases.first {
                            [$0.title, $0.shortTitle, $0.rawValue, $0.title.components(separatedBy: ", ").reversed().joined()].map(key).contains(token)
                        }
                        guard log.site != nil, status == .taken else { throw Problem("Unrecognised or conflicting site") }
                    }
                    guard log.isValid(now: now), tracked.isValid else { throw Problem("Invalid dose details") }
                    guard doses.insert(DoseKey(id: tracked.id, date: moment)).inserted else {
                        throw Problem("Dose already recorded for this peptide and minute")
                    }
                    if matches.isEmpty {
                        byName[peptideName.lowercased()] = [tracked]
                        newPeptides.append(tracked)
                    }
                    newLogs.append(log)
                    example("\(date) \(cell(1)) · \(peptideName) · \(log.amountText ?? status.rawValue)")
                } catch { issue(error.localizedDescription) }
            } else if !note.isEmpty {
                let matches = byName[name.lowercased()] ?? []
                if !name.isEmpty && matches.count != 1 { issue("Note needs an existing peptide or a blank Peptide column"); continue }
                let item = JournalNote(dateKey: date, text: note, peptideID: matches.first?.id)
                guard item.isValid(now: now) else { issue("Check note length and characters"); continue }
                guard notes.insert(NoteKey(day: date, peptide: item.peptideID, text: note)).inserted else { issue("Duplicate note"); continue }
                newNotes.append(item)
                example("\(date) · \(note.prefix(60))")
            } else if cell(7).isEmpty { issue("No supported records") }
        }
        guard journal.protocolPeptides.count + newPeptides.count <= TrackedPeptide.limit,
              journal.protocolLogs.count + newLogs.count <= DoseLog.limit,
              journal.weights.count + weightRows.count <= JournalBackup.maximumRecords,
              feelingDays.count <= JournalBackup.maximumRecords,
              journal.journalNotes.count + newNotes.count <= JournalNote.limit else {
            throw Problem("This import would exceed Along’s history limits. Choose a smaller file.")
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

    private static func dateKey(_ value: String, order: Options.DateOrder) -> String? {
        if DayIdentity.isValid(value) { return value }
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard order != .iso, parts.count == 3, parts[2].count == 4, parts.allSatisfy({ $0.count <= 4 && $0.allSatisfy(\.isNumber) }),
              let a = Int(parts[0]), let b = Int(parts[1]), let y = Int(parts[2]) else { return nil }
        let result = String(format: "%04d-%02d-%02d", y, order == .day ? b : a, order == .day ? a : b)
        return DayIdentity.isValid(result) ? result : nil
    }

    private static func timestamp(day: String, time: String, clocks: [DateFormatter]) -> Date? {
        guard !time.isEmpty, time.utf8.count <= 30 else { return nil }
        if time.contains("T") { return ISO8601DateFormatter().date(from: time) }
        for clock in clocks {
            if let date = clock.date(from: "\(day) \(time)") { return date }
        }
        return nil
    }

    private static func splitQuantity(_ value: String) -> (amount: String, unit: String) {
        let amount = value.prefix { $0.isNumber || $0 == "." }
        return (String(amount), String(value.dropFirst(amount.count)).trimmingCharacters(in: .whitespaces))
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
        var start = true
        while let c = chars.next() {
            if start { start = false; if c == "\u{feff}" { continue } }
            if quoted {
                if c == "\"" { quoted = false; closed = true } else { field.append(c) }
            } else if c == "," || c.isNewline {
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
            guard !journal.hasSampleData else { throw Problem("Switch from sample data to export records.") }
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
