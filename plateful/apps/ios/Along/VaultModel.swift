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
    var note = ""
    var isSample = false

    var displayColor: PeptideColor { color ?? .default(for: Peptide.category(for: peptideName)) }

    func isValid(now: Date = .now) -> Bool {
        let wasMixed = mixedKey != nil
        guard JournalValidation.text(peptideName, limit: TrackedPeptide.nameLimit, required: true),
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
    var sizeML: Double
    var state: State = .unopened
    var addedKey: String
    var openedKey: String?
    /// The exact amount the person last entered. Kept when finished.
    var remainingML: Double?
    var remainingUpdatedAt: Date?
    var discardByKey: String?
    var finishedKey: String?
    var note = ""
    var isSample = false

    func isValid(now: Date = .now) -> Bool {
        let wasOpened = openedKey != nil
        guard Vault.validML(sizeML), JournalValidation.text(note, limit: VaultLimits.noteLimit),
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

enum Vault {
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
    var vault: [VaultVial] { vaultVials ?? [] }
    var bottles: [BacWaterBottle] { bacWaterBottles ?? [] }
    var journalNotes: [JournalNote] { notes ?? [] }
}
