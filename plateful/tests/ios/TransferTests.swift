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
        expect(plan.count == 3 && plan.issues.count == 3 && plan.ignored == ["Extra"], "Combined CSV and duplicates")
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
        let legacyCSV = """
        Date,Time,Peptide,Dose,Dose unit,Status,Site,Weight,Weight unit,Notes,Type,Mood,Energy,Sleep quality,Recovery,Appetite,No symptoms,Symptom severity
        \(day),,,,,,,,,,Check-in,,4,,,,,"{""Nausea"":1}"
        """
        let legacy = try TrackerTransfer.preview(Data(legacyCSV.utf8), journal: empty)
        expect(legacy.feelingCount == 1 && legacy.result.orderedFeelings.first?.ratings == ["Energy": 4]
               && legacy.result.orderedFeelings.first?.symptoms["Nausea"] == 1, "Exports from before Skin and Pain still import their check-ins")
        real.feelings?.append(FeelingEntry(dayKey: "2025-01-15", ratings: ["Skin": 3, "Pain": 1], symptomFree: true))
        let mixed = try TrackerTransfer.Report(journal: real, days: day..."2025-01-15", doses: true, weights: true, notes: true, sites: true, checkIns: true)
        let reviewed = try TrackerTransfer.preview(mixed.csv, journal: empty, zone: zone)
        let restored = try reviewed.confirmed(against: empty)
        expect(reviewed.count == 5 && restored.orderedFeelings == real.orderedFeelings, "Check-ins round trip with explicit consent for notes")
        let repeated = try TrackerTransfer.preview(mixed.csv, journal: restored, zone: zone)
        expect(repeated.count == 0 && repeated.result == restored, "Duplicate check-ins leave previous entries alone")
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
        print("PASS: \(checks) tracker transfer checks")
    }
}
