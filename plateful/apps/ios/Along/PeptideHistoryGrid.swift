import SwiftUI

/// Weeks as columns, weekdays as rows, in the peptide's own colour. It starts
/// at the person's first week and fills the rest of the card with what is
/// planned, so a new peptide never opens on an empty chart.
struct PeptideHistoryGrid: View {
    @Environment(JournalStore.self) private var store
    var peptide: TrackedPeptide
    private static let weeks = 14

    private struct Column: Identifiable {
        let id: String
        let month: String?
        let cells: [(key: String, state: PeptideDayState)]
    }

    private var columns: [Column] {
        let today = store.todayKey
        let calendar = DayIdentity.week
        let logs = Dictionary(grouping: store.journal.protocolLogs.filter { $0.peptideID == peptide.id }, by: \.dayKey)
        let first = min(logs.keys.min() ?? today, peptide.startKey, today)
        // Civil weeks between the first record and now, counted from week starts.
        let firstWeek = DayIdentity.weekKeys(containing: first, calendar: calendar).first ?? today
        let thisWeek = DayIdentity.weekKeys(containing: today, calendar: calendar).first ?? today
        let elapsed = (ProtocolSchedule.days(from: firstWeek, to: thisWeek) ?? 0) / 7
        let start = max(0, elapsed - (Self.weeks - 2))
        var previousMonth: Substring?
        return (start..<(start + Self.weeks)).compactMap { index -> Column? in
            guard let anchor = ProtocolSchedule.key(firstWeek, adding: index * 7) else { return nil }
            let keys = (0..<7).compactMap { ProtocolSchedule.key(anchor, adding: $0) }
            // Name a column after the month that begins in it.
            let month = (keys.first { $0.hasSuffix("-01") } ?? anchor).prefix(7)
            defer { previousMonth = month }
            let label = month == previousMonth ? nil : DayIdentity.formatted(key: "\(month)-01", rawDate: .now, style: .dateTime.month(.abbreviated))
            return Column(id: anchor, month: label, cells: keys.map { key in
                (key, PeptideDayState(peptide, on: key, logs: logs[key] ?? [], today: today))
            })
        }
    }

    var body: some View {
        let columns = columns
        let color = peptide.displayColor.color
        let symbols = DayIdentity.week.veryShortStandaloneWeekdaySymbols
        let order = DayIdentity.weekdays(in: DayIdentity.week)
        HStack(alignment: .bottom, spacing: 6) {
            VStack(spacing: 4) {
                ForEach(Array(order.enumerated()), id: \.offset) { row, weekday in
                    Text(row.isMultiple(of: 2) ? symbols[weekday - 1] : " ")
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(Daybook.muted)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 12)
            .padding(.top, 18)
            HStack(alignment: .top, spacing: 4) {
                ForEach(columns) { column in
                    VStack(spacing: 4) {
                        // The label can run past its narrow column, so it is drawn as an overlay.
                        Color.clear.frame(height: 14).overlay(alignment: .leading) {
                            if let month = column.month {
                                Text(month).font(.system(size: 10, weight: .bold)).foregroundStyle(Daybook.muted).fixedSize()
                            }
                        }
                        ForEach(column.cells, id: \.key) { cell in
                            HistorySquare(state: cell.state, color: color, isToday: cell.key == store.todayKey)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(columns))
        .accessibilityIdentifier("peptide.detail.grid")
    }

    private func summary(_ columns: [Column]) -> String {
        let days = columns.flatMap(\.cells).filter {
            switch $0.state { case .logged, .partial: true; default: false }
        }.count
        return "Day by day: \(days) \(days == 1 ? "day" : "days") with a logged dose"
    }
}

/// One day in the history grid and its key.
struct HistorySquare: View {
    @Environment(\.colorScheme) private var scheme
    var state: PeptideDayState
    var color: Color
    var isToday = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            switch state {
            case .none: shape.fill(Daybook.well.opacity(0.38))
            case .planned: shape.fill(color.opacity(scheme == .dark ? 0.32 : 0.16))
            case .logged: shape.fill(color)
            case .partial: shape.fill(color.opacity(0.55))
            case .skipped:
                shape.fill(Daybook.well)
                Capsule().fill(Daybook.muted.opacity(0.8)).frame(width: 7, height: 1.6)
            case .noRecord: shape.strokeBorder(Daybook.muted.opacity(0.35), lineWidth: 1)
            case .onBreak:
                shape.fill(Daybook.well.opacity(0.38))
                Image(systemName: "pause.fill").font(.system(size: 6, weight: .bold)).foregroundStyle(Daybook.muted.opacity(0.7))
            }
            if isToday { shape.strokeBorder(Daybook.ink, lineWidth: 1.6) }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
