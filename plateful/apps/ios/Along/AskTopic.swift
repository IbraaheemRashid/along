import Foundation

/// The model chooses a question type. Only this app can read the journal or assemble a reply.
enum AskTopic: String, CaseIterable, Codable {
    case nextScheduled, lastLogged, lastSite, todayLog, inventory
    case logHelp, historyHelp, sitesHelp, reminders, vaultHelp, scheduleHelp, notes, backup
    case peptideDefinition, urgent, medical, unknown

    var example: String {
        switch self {
        case .nextScheduled: "What’s next on my schedule?"
        case .lastLogged: "When was my last logged dose?"
        case .lastSite: "Which site did I record last?"
        case .todayLog: "What have I logged today?"
        case .inventory: "How many vials and bottles have I saved?"
        case .logHelp: "How do I log a dose?"
        case .historyHelp: "How do I correct a past entry?"
        case .sitesHelp: "Where can I see my site history?"
        case .reminders: "How do I set a reminder?"
        case .vaultHelp: "How do I track a BAC water bottle?"
        case .scheduleHelp: "How do I edit my schedule?"
        case .notes: "Where can I write a note?"
        case .backup: "How do I back up my records?"
        case .peptideDefinition: "What is a peptide?"
        case .urgent: "I can’t breathe"
        case .medical: "What should I take or do about a symptom?"
        case .unknown: "Something else"
        }
    }

    var suggestions: [Self] {
        switch self {
        case .lastLogged, .todayLog: [.lastSite, .historyHelp]
        case .lastSite, .sitesHelp: [.lastLogged, .sitesHelp].filter { $0 != self }
        case .nextScheduled, .scheduleHelp: [.reminders, .todayLog]
        case .inventory, .vaultHelp: [.inventory, .vaultHelp].filter { $0 != self }
        case .historyHelp, .logHelp: [.todayLog, .notes]
        default: [.nextScheduled, .lastLogged, .vaultHelp]
        }
    }

    static func normalized(_ input: String) -> String {
        let folded = input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
        return folded.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func guide(_ input: String, after previous: Self?) -> Self {
        let query = " " + normalized(input) + " "
        func has(_ words: String...) -> Bool { words.contains { query.contains(" " + $0 + " ") } }
        if has(
            "can t breathe", "cannot breathe", "can not breathe",
            "struggling to breathe", "severe difficulty breathing", "gasping for air",
            "trouble breathing", "shortness of breath", "throat swelling", "swollen throat",
            "anaphylaxis", "chest pain", "passing out"
        ) { return .urgent }
        if has(
            "should i", "should my", "can i take", "can i mix", "how much should",
            "dosing advice", "dose should", "side effect", "side effects", "symptoms",
            "reconstitute", "reconstitution", "overdose", "how many units", "safe to",
            "where to inject",
            "dosage", "how much", "bac water to add", "mix ratio",
            "best site", "best place", "which site to",
            "nausea", "dizzy", "swelling", "rash", "redness",
            "double up", "missed a dose", "too much"
        ) { return .medical }
        if let previous, [.nextScheduled, .lastLogged, .lastSite, .todayLog, .inventory].contains(previous),
           query.hasPrefix(" and for ") || query.hasPrefix(" what about ") {
            return previous
        }
        if let direct = allCases.first(where: { normalized($0.example) == normalized(input) }) { return direct }
        if has("what is a peptide", "what are peptides", "define peptide") { return .peptideDefinition }
        if has("backup", "back up", "export", "restore") { return .backup }
        if has("reminder", "reminders", "notification", "notifications", "alert", "alerts") { return .reminders }
        if has("note", "notes") { return .notes }
        if has("site", "spot", "sites", "spots", "where") && (has("last", "most recent") || (previous == .lastLogged && has("where", "which spot"))) { return .lastSite }
        if has("sites", "site", "rotation", "body map", "spot") { return .sitesHelp }
        if has("how many", "inventory", "in stock", "on hand", "in my vault") && has("inventory", "vials", "bottles", "vault", "supplies") { return .inventory }
        if has("vault", "vial", "vials", "bottle", "bottles", "bac water") { return .vaultHelp }
        if has("correct", "correction", "history", "calendar", "past entry", "edit a dose", "edit that", "fix that") { return .historyHelp }
        if has("next", "upcoming") && (has("scheduled", "schedule", "dose", "planned", "one") || previous == .lastLogged) { return .nextScheduled }
        if has("today", "today s") && has("log", "logged", "taken", "recorded", "scheduled", "plan") { return .todayLog }
        if has("last", "latest", "most recent") && has("logged", "dose", "took", "take", "shot", "injection", "record") { return .lastLogged }
        if has("schedule", "schedules", "add a peptide", "change my time") { return .scheduleHelp }
        if has("log", "record", "logging", "mark") && has("dose", "injection", "taken", "skipped") { return .logHelp }
        return .unknown
    }

    func reply(in journal: Journal, at now: Date, peptideID: UUID? = nil, siteOfLastDose: Bool = false) -> String {
        let peptides = journal.protocolPeptides.filter { peptideID == nil || $0.id == peptideID }
        let logs = journal.protocolLogs.filter { peptideID == nil || $0.peptideID == peptideID }
        let only = peptides.first.flatMap { peptideID != nil ? $0.name : nil }
        let scope = only ?? "any peptide"
        switch self {
        case .nextScheduled:
            guard let next = ProtocolSchedule.nextDose(after: now, peptides: peptides, logs: logs) else {
                return "Your schedule has no upcoming dose for \(scope) in the next 60 days. Open the Protocol tab to review it."
            }
            return "Next on your schedule is \(next.slot.peptide.name), \(next.at.formatted(date: .abbreviated, time: .shortened))."
        case .lastLogged, .lastSite:
            let taken = logs.filter { $0.status == .taken && $0.takenAt <= now }
            let candidates = self == .lastSite && !siteOfLastDose ? taken.filter { $0.site != nil || $0.spot != nil } : taken
            guard let last = candidates.max(by: { ($0.takenAt, $0.id.uuidString) < ($1.takenAt, $1.id.uuidString) }) else {
                return self == .lastSite ? "There’s no recorded injection site for \(scope) yet." : "There’s no logged dose for \(scope) yet."
            }
            let name = peptides.first { $0.id == last.peptideID }?.name ?? "a previously tracked peptide"
            let timestamp = last.takenAt.formatted(date: .abbreviated, time: .shortened)
            if self == .lastSite && last.spot == nil && last.site == nil {
                return "There’s no site saved on that \(name) entry from \(timestamp)."
            }
            if self == .lastSite, let site = last.spot?.phrase ?? last.site?.title {
                return "Your last recorded site was \(site), for \(name) on \(timestamp)."
            }
            return "Your last logged dose was \(name), on \(timestamp)."
        case .todayLog:
            let day = DayIdentity.key(for: now) ?? ""
            let today = logs.filter { $0.dayKey == day }
            let taken = today.filter { $0.status == .taken }.count, skipped = today.count - taken
            let left = ProtocolSchedule.slots(on: day, peptides: peptides, logs: logs).filter { !$0.isExtra && $0.log == nil }.count
            let of = only.map { " of \($0)" } ?? ""
            let done = today.isEmpty ? "Nothing\(of.isEmpty ? "" : " for \(only!)") is logged today yet."
                : "Today you’ve logged \(taken) \(taken == 1 ? "dose" : "doses")\(of) and skipped \(skipped)."
            return "\(done) \(left == 0 ? "Nothing else is planned." : "\(left) more \(left == 1 ? "is" : "are") on your schedule.")"
        case .inventory:
            let vials = journal.vault.filter { vial in
                peptideID == nil || peptides.contains { journal.matches(vial, peptide: $0) }
            }
            let mixed = vials.filter { $0.state == .mixed }.count
            let sealed = vials.filter { $0.state == .unmixed }.count
            let open = journal.bottles.filter { $0.state == .open }.count
            let unopened = journal.bottles.filter { $0.state == .unopened }.count
            let count = mixed + sealed, water = open + unopened
            guard count + water > 0 else { return "There are no vials or BAC water bottles on hand in your Vault." }
            let stock = count == 0 ? "You have no \(only.map { "\($0) " } ?? "")vials on hand."
                : "You have \(count) \(only.map { "\($0) " } ?? "")\(count == 1 ? "vial" : "vials") on hand: \(mixed) mixed, \(sealed) unmixed."
            let bottles = water == 0 ? "There’s no BAC water on hand."
                : "BAC water: \(open) open, \(unopened) unopened."
            return "\(stock) \(bottles) Used-up items aren’t counted."
        case .logHelp: return "Open Today and find the scheduled entry. Tap Log dose to mark it taken, or tap the row to record the time, site and a note, or to skip it. Use Log an extra dose for an entry outside the saved schedule."
        case .historyHelp: return "Open Progress → History, choose the date, then tap the entry you want to review or edit."
        case .sitesHelp: return "Open Progress → Sites to see the spots you’ve recorded. You can add a site when you open a dose entry."
        case .reminders: return "Open the Protocol tab, choose a peptide and check its schedule and reminder switch. Then open your profile on Today, choose Reminders and check that Along has permission to notify you."
        case .vaultHelp: return "Open Vault and use the add button to record a vial or BAC water bottle. You update each container yourself. Logging a dose leaves the inventory as you entered it."
        case .scheduleHelp: return "Open the Protocol tab and choose a peptide to edit the days and times you want to track. Save the schedule to see it on Today."
        case .notes: return "Open Progress → Notes to write or find a note. To attach a note to a particular dose, open that entry from Today or History."
        case .backup: return "Open your profile on Today and choose Backup & restore to save or bring back your journal. Export a report makes a PDF or CSV you can share."
        case .peptideDefinition: return "A peptide is a molecule made of amino acids linked together. Amino acids are also the building blocks of proteins."
        case .urgent: return "If you’re having trouble breathing, chest pain, throat swelling, or feel like you might pass out, call your local emergency number immediately."
        case .medical: return "A pharmacist or prescriber can help with doses, mixing, symptoms and treatment decisions. I can look up what you recorded or show you where to edit your tracker."
        case .unknown: return "I couldn’t match that to an Along question. Try asking about a saved dose, your schedule, a tracker feature, or what a peptide is."
        }
    }

    static func mentionedPeptide(in text: String, journal: Journal) -> UUID? {
        let words = " " + normalized(text) + " "
        return journal.protocolPeptides.sorted { $0.name.count > $1.name.count }
            .first { words.contains(" " + normalized($0.name) + " ") }?.id
    }
}
