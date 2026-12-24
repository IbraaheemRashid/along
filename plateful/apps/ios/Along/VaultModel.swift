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
    /// Cost of one container, in hundredths of the selected currency.
    var priceMinor: Int?
    var currency: String?

    var price: String? {
        guard let currency, let priceMinor else { return nil }
        return Vault.money(priceMinor, currency: currency)
    }

    var validPrice: Bool {
        guard let priceMinor else { return currency == nil }
        return (0...Vault.maxPrice).contains(priceMinor) && Vault.currencies.contains(currency ?? "")
    }

    var normalized: Self? {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let value = Self(lot: clean(lot), source: clean(source), location: clean(location), certificate: clean(certificate),
                         priceMinor: priceMinor, currency: currency)
        return value == Self() ? nil : value
    }

    var isValid: Bool {
        validPrice && [lot, source, location, certificate].allSatisfy {
            JournalValidation.text($0, limit: Self.limit) && $0.rangeOfCharacter(from: .controlCharacters) == nil
        }
    }

    var caption: String {
        [lot.isEmpty ? "" : "Lot \(lot)", location, source].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var description: String {
        [caption, certificate.isEmpty ? "" : "COA \(certificate)", price ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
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
    var history: [VaultChange]?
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
        var parts = [lotTitle]
        if details?.lot.isEmpty == false { parts.append(labelText) }
        if let mixedKey {
            parts.append("Mixed " + DayIdentity.short(key: mixedKey))
        }
        return parts.joined(separator: " · ")
    }

    /// Compact label for the dose sheet and toasts.
    var chipTitle: String { lotTitle }

    /// What the person can read on the vial itself: its lot, or its label amount.
    var lotTitle: String {
        if let lot = details?.lot, !lot.isEmpty { return "Lot \(lot)" }
        return "\(labelText) vial"
    }

    /// Where the vial stands, using only entered amounts and dates.
    var stateLine: String {
        switch state {
        case .unmixed: return "Sealed, \(labelText)"
        case .mixed: return remainingML.map { "\(Vault.ml($0)) ml left" } ?? "Mixed"
        case .finished: return finishedKey.map { "Used up \(DayIdentity.short(key: $0))" } ?? "Used up"
        }
    }

    var displayColor: PeptideColor { color ?? .default(for: Peptide.category(for: peptideName)) }

    /// How full to draw the vial, from the person's own last entry. Nil while unmixed.
    var fillFraction: Double? {
        guard let total = bacWaterAddedML, total > 0 else { return nil }
        return min(1, max(0, (remainingML ?? 0) / total))
    }

    func isValid(now: Date = .now) -> Bool {
        let wasMixed = mixedKey != nil
        guard VaultChange.valid(history, now: now), details?.isValid != false, JournalValidation.text(peptideName, limit: TrackedPeptide.nameLimit, required: true),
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
    var history: [VaultChange]?
    var note = ""
    var isSample = false

    func isValid(now: Date = .now) -> Bool {
        let wasOpened = openedKey != nil
        guard VaultChange.valid(history, now: now), details?.isValid != false, Vault.validML(sizeML), JournalValidation.text(note, limit: VaultLimits.noteLimit),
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

/// Only manual edits need extra storage. Added, opened, mixed and used-up
/// dates come from the item itself so backdated corrections stay accurate.
struct VaultChange: Codable, Equatable {
    enum Kind: String, Codable { case amount, edited, restored, finished }
    static let limit = 40
    let dayKey: String
    let kind: Kind
    var remainingML: Double?

    static func valid(_ history: [Self]?, now: Date) -> Bool {
        guard let history else { return true }
        return history.count <= limit && history.allSatisfy { change in
            guard Vault.pastKey(change.dayKey, now: now) else { return false }
            if change.kind == .amount {
                guard let ml = change.remainingML else { return false }
                return ml.isFinite && (0...VaultLimits.maximumML).contains(ml)
            }
            return change.remainingML == nil
        }
    }

    static func append(_ change: Self, to history: inout [Self]?) {
        history = Array(((history ?? []) + [change]).suffix(limit))
    }
}

struct VaultAlert: Codable, Equatable, Identifiable {
    let peptideName: String
    let threshold: Int
    var id: String { peptideName.lowercased() }

    func count(in journal: Journal) -> Int {
        journal.vault.filter {
            !$0.isSample && $0.state != .finished && $0.peptideName.lowercased() == id
        }.count
    }
}

enum Vault {
    static let currencies = ["AUD", "BRL", "CAD", "CHF", "CNY", "DKK", "EUR", "GBP", "HKD", "INR", "MXN", "NOK", "NZD", "PHP", "PLN", "SEK", "SGD", "USD", "ZAR"]
    static let maxPrice = 99_999_999

    /// No grouping separators, rounding or floating point in money input.
    static func priceMinor(_ raw: String) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(pieces.count), text.contains(where: \.isNumber),
              text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) else { return nil }
        let fraction = pieces.count == 2 ? String(pieces[1]) : ""
        guard fraction.count <= 2, let minor = Int(String(pieces[0]) + fraction + String(repeating: "0", count: 2 - fraction.count)),
              (0...maxPrice).contains(minor) else { return nil }
        return minor
    }

    static func money(_ minor: Int, currency: String) -> String {
        "\(currency) \((Decimal(minor) / 100).formatted(.number.precision(.fractionLength(2))))"
    }

    static func validAlerts(_ alerts: [VaultAlert]?) -> Bool {
        guard let alerts else { return true }
        return alerts.count <= VaultVial.limit && Set(alerts.map(\.id)).count == alerts.count && alerts.allSatisfy {
            JournalValidation.text($0.peptideName, limit: TrackedPeptide.nameLimit, required: true)
                && $0.peptideName == $0.peptideName.trimmingCharacters(in: .whitespacesAndNewlines)
                && (0...VaultVial.limit).contains($0.threshold)
        }
    }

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
    var lowStockAlerts: [VaultAlert] {
        (vaultAlerts ?? []).filter { $0.count(in: self) <= $0.threshold }
    }

    /// Includes saved used-up items. Deleting an item removes its cost.
    var vaultSpending: [String: Int] { vaultSpending(inMonthOf: nil) }

    func vaultSpending(inMonthOf day: String?) -> [String: Int] {
        let month = day?.prefix(7)
        func include(_ key: String, sample: Bool) -> Bool {
            !sample && (month == nil || month == key.prefix(7))
        }
        let prices = vault.filter { include($0.addedKey, sample: $0.isSample) }.compactMap(\.details)
            + bottles.filter { include($0.addedKey, sample: $0.isSample) }.compactMap(\.details)
        return prices.reduce(into: [:]) { totals, price in
            guard price.validPrice, let currency = price.currency, let amount = price.priceMinor else { return }
            totals[currency, default: 0] += amount
        }
    }

    /// A vial can predate the protocol. Prefer identity, then match an untracked name.
    func matches(_ vial: VaultVial, peptide: TrackedPeptide) -> Bool {
        vial.peptideID == peptide.id || (!protocolPeptides.contains { $0.id == vial.peptideID }
            && vial.peptideName.caseInsensitiveCompare(peptide.name) == .orderedSame)
    }

    /// The vial to picture beside a peptide: the latest one mixed, or sealed stock.
    func pictureVial(for peptide: TrackedPeptide) -> VaultVial? {
        vault.filter { $0.state != .finished && matches($0, peptide: peptide) }.max {
            ($0.state == .mixed ? 1 : 0, $0.mixedKey ?? $0.addedKey, $0.shortID)
                < ($1.state == .mixed ? 1 : 0, $1.mixedKey ?? $1.addedKey, $1.shortID)
        }
    }

    /// Any vial the person could have used that day: sealed stock already on hand,
    /// mixed vials still open, and finished vials through their finish date.
    /// Linking never changes amounts.
    func linkableVials(for peptide: TrackedPeptide, on day: String) -> [VaultVial] {
        vault.filter { vial in
            guard matches(vial, peptide: peptide), vial.addedKey <= day else { return false }
            if let finished = vial.finishedKey { return day <= finished }
            if let mixed = vial.mixedKey { return mixed <= day }
            return vial.state == .unmixed
        }.sorted {
            let left = $0.state == .mixed ? 0 : $0.state == .unmixed ? 1 : 2
            let right = $1.state == .mixed ? 0 : $1.state == .unmixed ? 1 : 2
            if left != right { return left < right }
            return ($0.mixedKey ?? $0.addedKey, $0.shortID) > ($1.mixedKey ?? $1.addedKey, $1.shortID)
        }
    }

    /// The vial to link without asking: the only open one, or the only one at all.
    /// Two open vials are never guessed between.
    func obviousVial(for peptide: TrackedPeptide, on day: String) -> VaultVial? {
        let choices = linkableVials(for: peptide, on: day), open = choices.filter { $0.state == .mixed }
        return open.count == 1 ? open[0] : choices.count == 1 ? choices[0] : nil
    }

    var vault: [VaultVial] { vaultVials ?? [] }
    var bottles: [BacWaterBottle] { bacWaterBottles ?? [] }
    var journalNotes: [JournalNote] { notes ?? [] }
}

/// Rebuild the timeline from current dates and each item's recent edits, so
/// correcting a date or deleting private stock also corrects activity.
struct VaultActivity: Identifiable {
    let id: String
    let dayKey: String
    let containerID: UUID
    let name: String
    let lot: String
    let color: PeptideColor?
    let detail: String
    let cost: String?
    let sample: Bool
    var month: String { String(dayKey.prefix(7)) }
    var shortID: String { "#" + containerID.uuidString.prefix(6) }
    var isVial: Bool { color != nil }

    func matches(_ query: String) -> Bool {
        Vault.matches(query, fields: [name, shortID, containerID.uuidString, dayKey, detail, cost, "Lot " + lot])
    }

    static func entries(in journal: Journal) -> [Self] {
        var result = [Self]()
        func append(id: UUID, name: String, color: PeptideColor?, details: VaultDetails?, sample: Bool, added: String,
                    opened: String?, opening: String, finished: String?, history: [VaultChange]?) {
            let lot = details?.lot ?? ""
            func row(_ day: String, _ text: String, _ suffix: String, cost: String? = nil) {
                result.append(Self(id: "\(id).\(suffix)", dayKey: day, containerID: id, name: name, lot: lot,
                                   color: color, detail: text, cost: cost, sample: sample))
            }
            row(added, color == nil ? "Bottle added" : "Vial added", "added", cost: details?.price)
            if let opened { row(opened, opening, "opened") }
            for (index, event) in (history ?? []).enumerated() {
                let text: String
                switch event.kind {
                case .amount:
                    guard let value = event.remainingML else { continue }
                    text = "Amount updated · \(Vault.ml(value)) ml left"
                case .edited: text = "Details edited"
                case .restored: text = "Restored"
                case .finished: text = "Marked as used up"
                }
                row(event.dayKey, text, String(index))
            }
            if let finished { row(finished, "Used up", "finished") }
        }
        for item in journal.vault {
            append(id: item.id, name: item.peptideName, color: item.displayColor, details: item.details, sample: item.isSample, added: item.addedKey,
                   opened: item.mixedKey, opening: "Vial mixed", finished: item.finishedKey, history: item.history)
        }
        for item in journal.bottles {
            append(id: item.id, name: "BAC water", color: nil, details: item.details, sample: item.isSample, added: item.addedKey,
                   opened: item.openedKey, opening: "Bottle opened", finished: item.finishedKey, history: item.history)
        }
        // Within a day, whatever happened to a vial comes after the batch was added.
        func rank(_ entry: Self) -> Int { entry.id.hasSuffix(".added") ? 0 : 1 }
        return result.reversed().sorted { ($0.dayKey, rank($0)) > ($1.dayKey, rank($1)) }
    }
}
