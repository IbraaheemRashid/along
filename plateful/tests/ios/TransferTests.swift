import Foundation

@main struct TransferTests {
    static func main() throws {
        var checks = 0
        func expect(_ value: Bool, _ label: String) { precondition(value, label); checks += 1 }
        func rejects(_ body: () throws -> Void) {
            do { try body(); preconditionFailure("Unexpected import") } catch { checks += 1 }
        }
        let now = Date.now
        let day = "2025-01-14"
        let zone = TimeZone(secondsFromGMT: 0)!
        let empty = Journal()
        let options = TrackerTransfer.Options(order: .day, weightUnit: .lb, confirmTaken: true)
        func stage(_ text: String, _ journal: Journal = empty, _ settings: TrackerTransfer.Options = .init()) throws -> TrackerTransfer.Preview {
            try TrackerTransfer.preview(Data(text.utf8), journal: journal, options: settings, now: now, zone: zone)
        }
        let csv = "\u{feff}Date,Time,Shot,Taken,Weight (kg),Site,Notes,Extra\r\n"
            + "\(day),08:32,Example 2.5mg,Yes,84.5,Left thigh,\"One, two\n\"\"three\"\"\",A\r\n"
            + "\(day),08:32,Example 2.5mg,Yes,82,Left thigh,,\r\n"
            + "\(day),09:22,Other 2mg,No,,,,\r\n"
            + "\(day),,, ,,,\"=NOT_A_FORMULA\",\r\n"
        let plan = try stage(csv)
        expect(plan.count == 3 && plan.issues.count == 2 && plan.known == 1 && plan.ignored == ["Extra"], "Combined CSV and duplicates")
        expect(plan.addedNames == ["Example"] && plan.result.protocolPeptides[0].isPaused, "Only valid rows create paused history")
        expect(plan.result.protocolPeptides[0].schedule == .unscheduled && plan.result.showWeight == empty.showWeight, "No scheduling or preference changes")
        let log = plan.result.protocolLogs[0]
        expect(log.site == .thighLeft && log.amount == 2.5 && log.unit == .mg, "Combined shot extraction")
        expect(log.note == "One, two\n\"three\"", "RFC CSV field preservation")
        let saved = try plan.confirmed(against: empty, now: now)
        let second = try stage(csv, saved)
        expect(second.count == 0 && second.result == saved, "Repeated import is idempotent")
        rejects { _ = try plan.confirmed(against: saved) }
        rejects { _ = try stage("Date,Notes\n\(day),\"oops") }
        rejects { _ = try stage("Date,Weight,Weight (kg)\n\(day),77,78") }
        rejects { _ = try stage("Other,Notes\n\(day),hi") }
        rejects { _ = try stage(csv, Journal.sample()) }
        let bare = "Date,Weight,Time,Medication,Dose\n14/1/2025,160,8:23 AM,Example,2.5 mg"
        let unconfirmed = try stage(bare)
        expect(unconfirmed.count == 0, "Ambiguous dates require confirmation")
        let configured = try stage(bare, empty, options)
        expect(configured.count == 2 && configured.result.weights[0].dateKey == day, "Explicit order, unit, status")
        let invalid = try stage("Date,Time,Peptide,Dose,Dose unit,Status,Weight\n\(day),10:00,A,5,,taken,61\n\(day),11:00,B,1mg,IU,taken,\n\(day),,C,4,mg,taken,\n2099-01-01,08:00,D,2,mg,taken,\n\(day),07:00,E,5,mg,,")
        expect(invalid.count == 0 && invalid.addedNames.isEmpty, "No guesses, future plans or mismatched units")
        var real = saved
        real.showWeight = true
        let hidden = try TrackerTransfer.Report(journal: real, days: day...day, doses: true, weights: false, notes: false, sites: false, zone: zone)
        let safe = String(decoding: hidden.csv, as: UTF8.self)
        expect(hidden.records.count == 1 && !safe.contains("84.5") && !safe.contains("One") && !safe.contains("thigh"), "Privacy defaults")
        let all = try TrackerTransfer.Report(journal: real, days: day...day, doses: true, weights: true, notes: true, sites: true, zone: zone)
        let exported = String(decoding: all.csv, as: UTF8.self)
        expect(exported.contains("\"'=NOT_A_FORMULA\""), "Formula injection shield")
        let roundTrip = try stage(exported)
        expect(roundTrip.count == 3 && roundTrip.result.journalNotes.first?.text == "=NOT_A_FORMULA" && roundTrip.result.protocolLogs.first?.note == log.note, "CSV reimport")
        let excluded = try TrackerTransfer.Report(journal: real, days: "2025-01-20"..."2025-01-20", doses: true, weights: true, notes: true, sites: true)
        expect(excluded.records.isEmpty, "Inclusive date bounds")
        rejects { _ = try TrackerTransfer.Report(journal: Journal.sample(), days: day...day, doses: true, weights: true, notes: true, sites: true) }
        real.feelings = [FeelingEntry(dayKey: day, ratings: ["Energy": 4], symptoms: ["Nausea": 1], note: "Private text")]
        let checkIns = try TrackerTransfer.Report(journal: real, days: day...day, doses: false, weights: false, notes: false, sites: false, checkIns: true)
        expect(checkIns.records.count == 1 && checkIns.records[0].detail.contains("Nausea") && !checkIns.records[0].detail.contains("Private text"), "Feelings and free-text are separate permissions")
        let redacted = try TrackerTransfer.preview(checkIns.csv, journal: empty)
        expect(redacted.feelingCount == 1 && redacted.result.orderedFeelings.first?.note == "" &&
               redacted.result.orderedFeelings.first?.symptoms["Nausea"] == 1, "Redacted check-in CSV preserves structured symptoms")
        real.feelings?.append(FeelingEntry(dayKey: "2025-01-15", symptomFree: true))
        let mixed = try TrackerTransfer.Report(journal: real, days: day..."2025-01-15", doses: true, weights: true, notes: true, sites: true, checkIns: true)
        let reviewed = try TrackerTransfer.preview(mixed.csv, journal: empty, zone: zone)
        let restored = try reviewed.confirmed(against: empty)
        expect(reviewed.count == 5 && restored.orderedFeelings == real.orderedFeelings, "Check-ins round trip with explicit consent for notes")
        let repeated = try TrackerTransfer.preview(mixed.csv, journal: restored, zone: zone)
        expect(repeated.count == 0 && repeated.result == restored, "Duplicate check-ins leave previous entries alone")
        expect(repeated.known == 5 && repeated.issues.isEmpty, "Records the journal already has are counted, not listed as problems")
        let bad = String(decoding: mixed.csv, as: UTF8.self).replacingOccurrences(of: "Nausea\"\":1", with: "Nausea\"\":9")
        expect(try stage(bad).feelingCount == 1, "Reject invalid symptom severity")
        let onlyDoses = try TrackerTransfer.Report(journal: real, days: day...day, doses: true, weights: false, notes: true, sites: true)
        expect(!String(decoding: onlyDoses.csv, as: UTF8.self).contains("Nausea"), "Check-ins are off by default")
        let extra = try stage("Date,Time,Medication,Dose (mg),Status\n\(day),12:00,EXAMPLE,1,taken\n\(day),13:00,EXAMPLE,,skipped", saved)
        expect(extra.addedNames.isEmpty && extra.doseCount == 2 && extra.result.protocolLogs.last?.status == .skipped && extra.result.protocolPeptides == saved.protocolPeptides, "Existing protocol reused, explicit skip retained")
        let explicit = try stage("Date,Time,Peptide,Dose,Unit,Taken\n\(day),11:22:30+01:00,Example,5,IU,true")
        expect(explicit.result.protocolLogs.first?.takenAt == ISO8601DateFormatter().date(from: day + "T10:22:30Z"), "Explicit offset preserved")
        let conflict = try stage("Date,Weight (kg),Weight Unit\n\(day),100,lb")
        expect(conflict.count == 0 && conflict.issues.count == 1, "Contradictory unit labels never override each other")
        rejects { _ = try TrackerTransfer.preview(Data(repeating: 65, count: TrackerTransfer.maximumBytes + 1), journal: empty) }
        let abroad = try TrackerTransfer.Report(journal: explicit.result, days: day...day, doses: true, weights: false,
                                                 notes: false, sites: false, zone: TimeZone(secondsFromGMT: 14 * 3600)!)
        let home = try TrackerTransfer.preview(abroad.csv, journal: empty, now: now, zone: zone)
        expect(home.result.protocolLogs.first?.takenAt == explicit.result.protocolLogs.first?.takenAt &&
               home.result.protocolLogs.first?.dayKey == day, "Travel preserves the journal day and absolute time")
        let sameKind = try stage("Date,Time,Peptide,Status\n\(day),09:00,Tirzepatide,taken\n\(day),09:05,Semaglutide,taken\n\(day),09:10,BPC-157,taken")
        expect(sameKind.addedNames.count == 3 && Set(sameKind.result.protocolPeptides.map(\.displayColor)).count == 3, "Imported peptides can be told apart")
        // Dates as other apps and spreadsheets write them.
        let instant = ISO8601DateFormatter().date(from: day + "T08:32:00Z")!
        for cell in ["\(day) 08:32", "\(day)T08:32:00Z", "\(day)T08:32:00.000Z", "\(day)T09:32:00+01:00", "2025/01/14 8:32 AM",
                     "\"1/14/2025, 8:32\u{202f}AM\"", "1/14/25 8:32:00 AM", "\"Jan 14, 2025 at 8:32 AM\"", "14 January 2025 08:32", "14.01.2025 08:32"] {
            let read = try stage("Date,Medication,Status\n\(cell),Example,taken")
            expect(read.result.protocolLogs.first?.takenAt == instant && read.result.protocolLogs.first?.dayKey == day, "Date cell with a time: \(cell)")
        }
        for (clock, utc) in [("8:05", "08:05:00"), ("12:05 am", "00:05:00"), ("12:05 PM", "12:05:00"), ("8:05p.m.", "20:05:00"), ("08:05:09", "08:05:09"), ("08:05:09-0230", "10:35:09")] {
            let read = try stage("Date,Time,Medication,Status\n\(day),\(clock),Example,taken")
            expect(read.result.protocolLogs.first?.takenAt == ISO8601DateFormatter().date(from: "\(day)T\(utc)Z"), "Reads the time \(clock)")
        }
        for clock in ["24:00", "13:00 PM", "0:30 am", "8:60", "8", "noon", "8:05 xm", "08:05:09+99:00"] {
            let read = try stage("Date,Time,Medication,Status\n\(day),\(clock),Example,taken")
            expect(read.count == 0 && read.issues.count == 1, "Refuses the time \(clock)")
        }
        let late = try TrackerTransfer.preview(Data("Date,Medication,Status\n\(day)T23:30:00Z,Example,taken".utf8), journal: empty,
                                               now: now, zone: TimeZone(secondsFromGMT: 2 * 3600)!)
        expect(late.result.protocolLogs.first?.dayKey == "2025-01-15", "A timestamp belongs to the day it was here")
        let either = "Date,Time,Medication,Taken\n2/1/2025,08:00,Example,yes\n3/1/2025,08:00,Example,yes"
        let unclear = try stage(either)
        expect(unclear.count == 0 && unclear.asks == [.dates] && unclear.waiting == 2 && unclear.order == .iso, "Dates that read both ways are asked about, not guessed")
        let settled = try stage(either + "\n14/1/2025,08:00,Example,yes")
        expect(settled.order == .day && settled.asks == [.dates] && settled.waiting == 0 &&
               settled.result.protocolLogs.map(\.dayKey) == ["2025-01-02", "2025-01-03", day], "One unambiguous date settles the order for the file")
        expect(try stage(either + "\n14/1/2025,08:00,Example,yes\n1/14/2025,08:00,Example,yes").order == .iso, "Conflicting dates settle nothing")
        // Only the questions this file raises, and nothing added until they are answered.
        let sparse = "Date,Medication,Dose,Weight\n\(day),Example,2.5,80"
        let asked = try stage(sparse)
        expect(asked.count == 0 && asked.asks == [.taken, .time, .doseUnit, .weightUnit] && asked.waiting == 2, "Every question at once, one per waiting record")
        var answers = TrackerTransfer.Options(weightUnit: .kg, time: DoseTime(hour: 8, minute: 0), confirmTaken: true)
        let partly = try stage(sparse, empty, answers)
        expect(partly.weightCount == 1 && partly.doseCount == 0 && partly.waiting == 1 && partly.asks == asked.asks, "What is settled can be added; answered questions stay changeable")
        answers.doseUnit = .mg
        let answered = try stage(sparse, empty, answers)
        expect(answered.count == 2 && answered.waiting == 0 && answered.issues.isEmpty && answered.result.protocolLogs[0].amount == 2.5 &&
               answered.result.protocolLogs[0].takenAt == ISO8601DateFormatter().date(from: day + "T08:00:00Z"), "Answers complete the import")
        expect(plan.asks.isEmpty && plan.waiting == 0, "A complete file raises no questions")
        let everything = try stage("Date,Medication,Dose,Weight\n2/1/2025,Example,2.5,80\n3/1/2025,,,81")
        expect(everything.asks == Set(TrackerTransfer.Question.allCases) && everything.waiting == 3 && everything.issues.isEmpty,
               "Unclear dates don’t hide the other questions")
        expect(everything.example?.text == "2/1/2025" && everything.example?.dayFirst == "2025-01-02" && everything.example?.monthFirst == "2025-02-01",
               "Offers both readings of a real date from the file")
        let hopeless = try stage("Date,Medication,Dose,Status\nsoon,Example,2.5,\n2999-01-01,Example,2.5,\n\(day) 25:99,Example,2.5,\n\(day),Example,2.5,lost")
        expect(hopeless.asks.isEmpty && hopeless.waiting == 0 && hopeless.issues.count == 4, "Rows that can’t be added raise no questions")
        // Sites by any name, and nothing lost when the name is unknown.
        func placed(_ text: String) throws -> DoseLog? {
            try stage("Date,Time,Medication,Taken,Site,Notes\n\(day),08:00,Example,yes,\(text),Hi").result.protocolLogs.first
        }
        for (text, site) in [("Stomach - Upper Left", InjectionSite.abdomenLeft), ("Stomach - Right Mid", .abdomenRight), ("R thigh", .thighRight),
                             ("Buttock (left)", .gluteLeft), ("Upper arm right", .armRight), ("\"Abdomen, left\"", .abdomenLeft)] {
            expect(try placed(text)?.site == site, "Recognises \(text)")
        }
        for text in ["Nose", "Stomach", "Left or right thigh"] {
            let log = try placed(text)
            expect(log != nil && log?.site == nil && log?.note == "Hi\nSite: \(text)", "Keeps the dose and the words for \(text)")
        }
        let long = try stage("Date,Time,Medication,Taken,Site,Notes\n\(day),08:00,Example,yes,Nose,\(String(repeating: "a", count: 600))")
        expect(long.doseCount == 1 && long.issues.count == 2 && long.result.protocolLogs[0].note.count == DoseLog.noteLimit &&
               long.result.protocolLogs[0].note.hasSuffix("a…\nSite: Nose"), "A long note is shortened, and the dose and site are kept")
        let columns = try stage("Date,Shot Notes,Comment\n\(day),One,Two")
        expect(columns.result.journalNotes.first?.text == "One\nTwo", "Several note columns are read together")
        let european = try stage("Date;Weight (kg);Time;Medication;Dose;Status\n14.01.2025;80,5;08:00;Example;2,5 mg;taken\n15.01.2025;80,4;08:00;Example;1,000 mg;taken")
        expect(european.result.weights.map(\.kilograms) == [80.5, 80.4] && european.result.protocolLogs.map(\.amount) == [2.5], "Semicolons and decimal commas, but no guessing at 1,000")
        let skip = try stage("Date,Time,Medication,Dose,Status,Site\n\(day),08:00,Example,2.5,skipped,Left thigh")
        expect(skip.doseCount == 1 && skip.result.protocolLogs[0].amount == nil && skip.result.protocolLogs[0].site == nil, "A skipped dose keeps no amount or site")
        print("PASS: \(checks) tracker transfer checks")
    }
}
