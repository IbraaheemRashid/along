import Foundation

/// Vault records: vials and bac water the person has on hand. Every amount is
/// one the person entered. Along never deducts doses, never subtracts bac water
/// when a vial is mixed, and never calculates concentration or suggests a
/// reconstitution volume.
enum VaultLimits {
    static let maximumML = 1000.0
    static let noteLimit = 300
    static let maximumBatch = 50
}

/// Private, free-text label details. A certificate reference is text only.
struct VaultDetails: Codable, Hashable {
    static let limit = 80
    var lot = ""
    var source = ""
    var location = ""
    var certificate = ""

    var normalized: Self? {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let value = Self(lot: clean(lot), source: clean(source), location: clean(location), certificate: clean(certificate))
        return value == Self() ? nil : value
    }

    var isValid: Bool {
        [lot, source, location, certificate].allSatisfy {
            JournalValidation.text($0, limit: Self.limit) && $0.rangeOfCharacter(from: .controlCharacters) == nil
        }
    }

    var caption: String {
        [lot.isEmpty ? "" : "Lot \(lot)", location, source].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var description: String {
        [caption, certificate.isEmpty ? "" : "COA \(certificate)"].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct VaultVial: Codable, Identifiable, Equatable {
    enum State: String, Codable, CaseIterable { case unmixed, mixed, finished }
    static let limit = 500

    var id = UUID()
    var peptideID: UUID
    /// Snapshot so the vial still reads correctly if the peptide is removed.
    var peptideName: String
    var color: PeptideColor?
    /// What is printed on the vial, e.g. 10 mg.
    var labelAmount: Double
    var labelUnit: DoseUnit
    var state: State = .unmixed
    var addedKey: String
    var mixedKey: String?
    /// Recorded exactly as the person entered it when mixing. Never suggested.
    var bacWaterAddedML: Double?
    /// The exact amount the person last entered. A finished vial keeps its
    /// last entry so restoring it returns to what the person last saw.
    var remainingML: Double?
    var remainingUpdatedAt: Date?
    /// Chosen by the person, never suggested.
    var discardByKey: String?
    var finishedKey: String?
    var details: VaultDetails?
    var note = ""
    var isSample = false

    func matches(_ query: String) -> Bool {
        query.isEmpty || Vault.matches(query, fields: [peptideName, labelText, mixedKey == nil ? nil : shortID, note, details?.description, addedKey, mixedKey, discardByKey, finishedKey])
    }

    // The printed amount can have more decimal places than the liquid display.
    var labelNumber: String { labelAmount.formatted(.number.grouping(.never).precision(.fractionLength(0...20))) }
    var labelText: String { "\(labelNumber) \(labelUnit.title)" }
    var shortID: String { String(id.uuidString.prefix(6)) }
    var linkTitle: String {
        var parts = [labelText + " label"]
        if let lot = details?.lot, !lot.isEmpty { parts.append("Lot \(lot)") }
        if let mixedKey {
            parts.append("Mixed " + DayIdentity.formatted(key: mixedKey, rawDate: .now, style: .dateTime.month(.abbreviated).day()))
        }
        parts.append("#\(shortID)")
        return parts.joined(separator: " · ")
    }

    var displayColor: PeptideColor { color ?? .default(for: Peptide.category(for: peptideName)) }

    func isValid(now: Date = .now) -> Bool {
        let wasMixed = mixedKey != nil
        guard details?.isValid != false, JournalValidation.text(peptideName, limit: TrackedPeptide.nameLimit, required: true),
              JournalValidation.text(note, limit: VaultLimits.noteLimit),
              labelAmount.isFinite, labelAmount > 0, labelAmount <= TrackedPeptide.maximumAmount,
              Vault.pastKey(addedKey, now: now), Vault.optionalPastKey(mixedKey, now: now),
              Vault.optionalPastKey(finishedKey, now: now), discardByKey.map(DayIdentity.isValid) ?? true,
              remainingUpdatedAt.map({ $0.timeIntervalSinceReferenceDate.isFinite }) ?? true,
              (remainingUpdatedAt == nil) || (remainingML != nil) else { return false }
        // Mixing records the date and the bac water together.
        guard wasMixed == (bacWaterAddedML != nil) else { return false }
        if let total = bacWaterAddedML {
            guard Vault.validML(total), let remaining = remainingML ?? (state == .finished ? 0 : nil),
                  remaining.isFinite, remaining >= 0, remaining <= total else { return false }
        }
        switch state {
        case .unmixed:
            return !wasMixed && remainingML == nil && discardByKey == nil && finishedKey == nil
        case .mixed:
            return wasMixed && remainingML != nil && finishedKey == nil
        case .finished:
            return finishedKey != nil && (remainingML == nil || wasMixed) && (discardByKey == nil || wasMixed)
        }
    }
}

struct BacWaterBottle: Codable, Identifiable, Equatable {
    enum State: String, Codable, CaseIterable { case unopened, open, finished }
    static let limit = 200

    var id = UUID()
    func matches(_ query: String) -> Bool {
        query.isEmpty || Vault.matches(query, fields: ["BAC water", Vault.ml(sizeML), note, details?.description, addedKey, openedKey, discardByKey, finishedKey])
    }

    var sizeML: Double
    var state: State = .unopened
    var addedKey: String
    var openedKey: String?
    /// The exact amount the person last entered. Kept when finished.
    var remainingML: Double?
    var remainingUpdatedAt: Date?
    var discardByKey: String?
    var finishedKey: String?
    var details: VaultDetails?
    var note = ""
    var isSample = false

    func isValid(now: Date = .now) -> Bool {
        let wasOpened = openedKey != nil
        guard details?.isValid != false, Vault.validML(sizeML), JournalValidation.text(note, limit: VaultLimits.noteLimit),
              Vault.pastKey(addedKey, now: now), Vault.optionalPastKey(openedKey, now: now),
              Vault.optionalPastKey(finishedKey, now: now), discardByKey.map(DayIdentity.isValid) ?? true,
              remainingUpdatedAt.map({ $0.timeIntervalSinceReferenceDate.isFinite }) ?? true,
              (remainingUpdatedAt == nil) || (remainingML != nil),
              remainingML.map({ $0.isFinite && $0 >= 0 && $0 <= sizeML }) ?? true else { return false }
        switch state {
        case .unopened:
            return !wasOpened && remainingML == nil && discardByKey == nil && finishedKey == nil
        case .open:
            return wasOpened && remainingML != nil && finishedKey == nil
        case .finished:
            return finishedKey != nil && (remainingML == nil || wasOpened) && (discardByKey == nil || wasOpened)
        }
    }
}

/// A standalone note in Progress, optionally about one peptide.
struct JournalNote: Codable, Identifiable, Equatable {
    static let textLimit = 300
    static let limit = 5_000

    var id = UUID()
    var dateKey: String
    var text: String
    var peptideID: UUID?
    var isSample = false

    func isValid(now: Date = .now) -> Bool {
        Vault.pastKey(dateKey, now: now) && JournalValidation.text(text, limit: Self.textLimit, required: true)
    }
}

enum VaultStock {
    case vials([VaultVial])
    case bottles([BacWaterBottle])
}

enum Vault {
    static func matches(_ query: String, fields: [String?]) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || fields.contains { $0?.localizedStandardContains(term) == true }
    }

    /// Only group interchangeable sealed containers. Free text may contain delimiters.
    private struct StockKey: Hashable {
        var peptideID: UUID?
        var name: String?
        var amount: Double
        var unit: DoseUnit?
        var added: String
        var details: VaultDetails?
        var note: String
        var sample: Bool
    }

    static func vialGroups(_ all: [VaultVial]) -> [[VaultVial]] {
        let stock = all.filter { $0.state == .unmixed }
        return Dictionary(grouping: stock) {
            StockKey(peptideID: $0.peptideID, name: $0.peptideName, amount: $0.labelAmount, unit: $0.labelUnit,
                     added: $0.addedKey, details: $0.details, note: $0.note, sample: $0.isSample)
        }.values.sorted { ($0[0].addedKey, $0[0].peptideName, $0[0].id.uuidString)
            < ($1[0].addedKey, $1[0].peptideName, $1[0].id.uuidString) }
    }

    static func bottleGroups(_ all: [BacWaterBottle]) -> [[BacWaterBottle]] {
        Dictionary(grouping: all.filter { $0.state == .unopened }) {
            StockKey(amount: $0.sizeML, added: $0.addedKey, details: $0.details, note: $0.note, sample: $0.isSample)
        }.values.sorted { ($0[0].addedKey, $0[0].id.uuidString) < ($1[0].addedKey, $1[0].id.uuidString) }
    }

    static func validML(_ value: Double) -> Bool { value.isFinite && value > 0 && value <= VaultLimits.maximumML }
    static func pastKey(_ key: String, now: Date) -> Bool { DayIdentity.isValid(key) && DayIdentity.isNotFuture(key, now: now) }
    static func optionalPastKey(_ key: String?, now: Date) -> Bool { key.map { pastKey($0, now: now) } ?? true }

    /// Locale-formatted millilitres with up to two decimals and no trailing zeros.
    static func ml(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)).locale(locale))
    }

    /// Parses what the person typed, accepting either a comma or a point.
    static func parse(_ text: String, locale: Locale = .current) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard normalized.filter({ $0 == "." }).count <= 1, normalized.allSatisfy({ $0.isNumber || $0 == "." }),
              let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
}

extension Journal {
    /// A vial can predate the protocol. Prefer identity, then match an untracked name.
    func matches(_ vial: VaultVial, peptide: TrackedPeptide) -> Bool {
        vial.peptideID == peptide.id || (!protocolPeptides.contains { $0.id == vial.peptideID }
            && vial.peptideName.caseInsensitiveCompare(peptide.name) == .orderedSame)
    }

    func linkableVials(for peptide: TrackedPeptide, on day: String) -> [VaultVial] {
        vault.filter { vial in
            guard let mixed = vial.mixedKey, mixed <= day, vial.finishedKey.map({ day <= $0 }) ?? true else { return false }
            return matches(vial, peptide: peptide)
        }.sorted { ($0.mixedKey ?? "", $0.shortID) > ($1.mixedKey ?? "", $1.shortID) }
    }

    var vault: [VaultVial] { vaultVials ?? [] }
    var bottles: [BacWaterBottle] { bacWaterBottles ?? [] }
    var journalNotes: [JournalNote] { notes ?? [] }
}
