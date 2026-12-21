import Foundation

/// The free plan and Along Plus. `hasPlus` must come from a verified
/// `BillingEntitlement` (BillingStore.isEntitled); nothing else unlocks Plus.
///
/// Without Plus, only the first active peptide (in the order they were added)
/// is scheduled. The others are "Paused, Plus needed": worked out when read,
/// never stored, never deleted. Their history stays exactly as it was.
enum AlongPlus {
    static let freeActivePeptides = 1
    static let pausedLabel = "Paused, Plus needed"

    enum Feature: CaseIterable {
        case unlimitedPeptides, fourWeekSummary, backup, export, vials, siteHistory

        var title: String {
            switch self {
            case .unlimitedPeptides: "Every peptide you take"
            case .fourWeekSummary: "Your 4-week summary"
            case .backup: "Backups"
            case .export: "CSV export"
            case .vials: "Vials and bac water"
            case .siteHistory: "Injection site history"
            }
        }

        var detail: String {
            switch self {
            case .unlimitedPeptides: "Track more than one peptide, each on its own schedule with its own reminders."
            case .fourWeekSummary: "See how your own check-ins changed since you started."
            case .backup: "Save a full backup of your records and restore it on any iPhone."
            case .export: "Take your dose history to a spreadsheet."
            case .vials: "Keep a simple log of your vials and bac water."
            case .siteHistory: "See where you recorded your recent injections."
            }
        }

        var symbol: String {
            switch self {
            case .unlimitedPeptides: "square.stack.3d.up"
            case .fourWeekSummary: "chart.line.uptrend.xyaxis"
            case .backup: "externaldrive"
            case .export: "tablecells"
            case .vials: "testtube.2"
            case .siteHistory: "mappin.and.ellipse"
            }
        }
    }

    /// Real (non-sample) peptides the person hasn't paused themselves.
    static func active(_ peptides: [TrackedPeptide]) -> [TrackedPeptide] {
        peptides.filter { !$0.isPaused && !$0.isSample }
    }

    static func pausedForPlan(_ peptides: [TrackedPeptide], hasPlus: Bool) -> Set<UUID> {
        guard !hasPlus else { return [] }
        return Set(active(peptides).dropFirst(freeActivePeptides).map(\.id))
    }

    static func canAddActivePeptide(_ peptides: [TrackedPeptide], hasPlus: Bool) -> Bool {
        hasPlus || active(peptides).count < freeActivePeptides
    }

    /// The peptides as schedules, reminders and Today should see them. A plan-paused
    /// peptide is paused from today on; earlier days keep their real schedule.
    static func scheduled(_ peptides: [TrackedPeptide], hasPlus: Bool, today: String) -> [TrackedPeptide] {
        let paused = pausedForPlan(peptides, hasPlus: hasPlus)
        guard !paused.isEmpty else { return peptides }
        return peptides.map { peptide in
            guard paused.contains(peptide.id) else { return peptide }
            var copy = peptide
            var history = copy.previousSchedules ?? []
            if history.last.map({ $0.until < today }) ?? true {
                history.append(PreviousSchedule(until: today, startKey: copy.startKey, schedule: copy.schedule, isPaused: false))
            }
            copy.previousSchedules = history
            copy.isPaused = true
            return copy
        }
    }
}
