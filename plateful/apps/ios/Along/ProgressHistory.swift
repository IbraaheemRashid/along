import SwiftUI

/// Every dose by day: search or ask, a month to browse, then the latest entries.
struct ProgressHistoryView: View {
    @Environment(JournalStore.self) private var store
    @Binding var peptideID: UUID?
    var openDay: (String) -> Void
    var edit: (DoseLog) -> Void
    @State private var query = ""
    @FocusState private var asking: Bool

    private struct Answer { let topic: AskTopic; let text: String }

    private var peptides: [TrackedPeptide] { store.journal.protocolPeptides }
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var logs: [DoseLog] {
        store.journal.protocolLogs.filter { peptideID == nil || $0.peptideID == peptideID }.sorted { $0.takenAt > $1.takenAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            searchBar
            let answer = answer
            if let answer { answerCard(answer) }
            if peptides.isEmpty {
                ProgressEmptyCard(title: "No doses yet", text: "Add a peptide in Protocol, then log a dose from Today. Every entry is kept here.")
            } else {
                let matches = trimmed.isEmpty ? [] : store.matchingDoses(logs, text: trimmed)
                // Matches move up under the search bar so they stay visible above the keyboard.
                let searching = !trimmed.isEmpty && (!matches.isEmpty || answer == nil)
                if searching { doses(matches, searching: true) }
                VStack(alignment: .leading, spacing: 10) {
                    if peptides.count > 1 {
                        ProgressPeptideFilter(peptides: peptides, selection: $peptideID, prefix: "progress.history.filter")
                    }
                    HistoryMonth(peptideID: peptideID, openDay: openDay)
                }
                if !searching { doses(logs, searching: false) }
            }
        }
    }

    // MARK: Search or ask

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            DaybookSearchField(placeholder: "Search doses, sites or lots", text: $query, identifier: "progress.ask.field", focus: $asking)
                .tutorialSpot(.week, chrome: .search)
            if asking && query.isEmpty {
                SetupFlowLayout(spacing: 8) {
                    quickAsk("Last dose", .lastLogged)
                    quickAsk("Last site", .lastSite)
                    quickAsk("Next due", .nextScheduled)
                    quickAsk("Stock", .inventory)
                }
            }
        }
    }

    private func quickAsk(_ title: String, _ topic: AskTopic) -> some View {
        AlongChip(title: title, selected: false, identifier: "progress.ask.quick.\(topic.rawValue)") {
            query = topic.example
            asking = false
        }
    }

    /// A deterministic journal lookup: safety topics always answer, plain
    /// search words only filter the log.
    private var answer: Answer? {
        let input = trimmed
        guard !input.isEmpty else { return nil }
        let topic = AskTopic.guide(input, after: nil)
        let firstWord = AskTopic.normalized(input).split(separator: " ").first.map(String.init) ?? ""
        let isQuestion = input.hasSuffix("?") || ["what", "when", "which", "where", "how", "why", "can", "should", "do", "does", "did", "is", "are"].contains(firstWord)
        guard topic != .unknown || isQuestion else { return nil }
        let mentioned = AskTopic.mentionedPeptide(in: input, journal: store.journal)
        return Answer(topic: topic, text: topic.reply(in: store.journal, at: max(store.referenceDate, .now), peptideID: mentioned ?? peptideID))
    }

    private func answerCard(_ answer: Answer) -> some View {
        let urgent = answer.topic == .urgent
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: urgent ? "exclamationmark.triangle.fill" : "book.closed.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(urgent ? Color.red : Daybook.cobalt)
                .accessibilityHidden(true)
            Text(answer.text)
                .font(urgent ? .subheadline.weight(.semibold) : .subheadline)
                .foregroundStyle(Daybook.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("progress.ask.reply")
        }
        .padding(16)
        .daybookCard(fill: Daybook.tint, raised: false, radius: 18)
    }

    // MARK: Doses

    private func doses(_ records: [DoseLog], searching: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: searching ? "Matching doses" : "Recent doses", trailing: searching && !records.isEmpty ? "\(records.count)" : nil)
            if records.isEmpty {
                Text(searching ? "No matching doses." : "Doses you log appear here.")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(records.prefix(4).enumerated()), id: \.element.id) { index, log in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID)) { edit(log) }
                    }
                    if records.count > 4 {
                        Divider().overlay(Daybook.edge)
                        NavigationLink {
                            DoseHistoryView(initialPeptide: peptideID, initialQuery: searching ? trimmed : "", onEdit: edit)
                        } label: {
                            SeeAllLabel(title: searching ? "See all \(records.count) matches" : "See all \(records.count) doses")
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("progress.history.see-all")
                    }
                }
                .padding(.horizontal, 16)
                .daybookCard()
            }
        }
    }
}

/// The last row of a shortened list.
struct SeeAllLabel: View {
    var title: String
    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).accessibilityHidden(true)
        }
        .foregroundStyle(Daybook.cobalt)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// Shown where a segment has nothing to draw yet.
struct ProgressEmptyCard: View {
    var title: String
    var text: String
    var symbol = "chart.bar.fill"
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Daybook.cobalt)
                .iconFrame(56).background(Daybook.tint, in: Circle())
            Text(title).font(.headline).foregroundStyle(Daybook.ink)
            Text(text).font(.subheadline).foregroundStyle(Daybook.muted)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24).padding(.vertical, 28).frame(maxWidth: .infinity)
        .daybookCard()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Month

/// One month of records. All peptides: a dot per peptide logged that day, and a
/// green ground when everything planned has a record. One peptide: the day fills
/// in its colour. Tap a day to see or add its doses.
private struct HistoryMonth: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    var peptideID: UUID?
    var openDay: (String) -> Void
    @State private var offset = 0

    private struct Cell: Identifiable {
        let id: String
        let inMonth: Bool
        var taken: [TrackedPeptide] = []
        var skipped = false
        /// Share of the day's planned doses that were logged. Nil without a plan.
        var fraction: Double?
    }

    private var month: Date {
        let calendar = DayIdentity.week
        let today = DayIdentity.date(for: store.todayKey) ?? .now
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        return calendar.date(byAdding: .month, value: offset, to: start) ?? start
    }

    private func cells(for month: Date) -> [Cell] {
        let calendar = DayIdentity.week
        let shown = store.journal.protocolPeptides.filter { peptideID == nil || $0.id == peptideID }
        let monthKey = (DayIdentity.key(for: month) ?? "").prefix(7)
        let logs = Dictionary(grouping: store.journal.protocolLogs.filter { $0.dayKey.hasPrefix(monthKey) && (peptideID == nil || $0.peptideID == peptideID) }, by: \.dayKey)
        return DayIdentity.monthGrid(containing: month, calendar: calendar).map { key in
            guard key.hasPrefix(monthKey) else { return Cell(id: key, inMonth: false) }
            let day = logs[key] ?? []
            let taken = Set(day.filter { $0.status == .taken }.map(\.peptideID))
            var cell = Cell(id: key, inMonth: true)
            cell.taken = shown.filter { taken.contains($0.id) }
            cell.skipped = day.contains { $0.status == .skipped }
            if key <= store.todayKey {
                let planned = ProtocolSchedule.slots(on: key, peptides: shown, logs: day).filter { !$0.isExtra }
                if !planned.isEmpty { cell.fraction = Double(planned.filter(\.isTaken).count) / Double(planned.count) }
            }
            return cell
        }
    }

    var body: some View {
        let month = month
        let cells = cells(for: month)
        let calendar = DayIdentity.week
        VStack(alignment: .leading, spacing: 14) {
            header(month, cells: cells)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { weekday in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[weekday - 1])
                        .font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted)
                        .frame(maxWidth: .infinity).padding(.bottom, 2)
                        .accessibilityHidden(true)
                }
                ForEach(cells) { cell in
                    if cell.inMonth {
                        Button { openDay(cell.id) } label: { day(cell) }
                            .buttonStyle(SetupPressStyle())
                            .disabled(cell.id > store.todayKey)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(spoken(cell))
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("progress.day.\(cell.id)")
                    } else {
                        Color.clear.frame(height: 46).accessibilityHidden(true)
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            if store.journal.protocolPeptides.count > ProgressPeptideFilter.chipLimit, peptideID == nil { legend(cells) }
        }
        .padding(16)
        .daybookCard()
        .sensoryFeedback(.selection, trigger: offset)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.calendar")
    }

    private func header(_ month: Date, cells: [Cell]) -> some View {
        let monthKey = (DayIdentity.key(for: month) ?? "").prefix(7)
        let records = store.journal.protocolLogs.filter { $0.dayKey.hasPrefix(monthKey) && (peptideID == nil || $0.peptideID == peptideID) }
        let taken = records.filter { $0.status == .taken }.count, skipped = records.count - taken
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                Text((taken == 0 ? "No doses logged" : taken == 1 ? "1 dose logged" : "\(taken) doses logged") + (skipped > 0 ? ", \(skipped) skipped" : ""))
                    .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                    .accessibilityIdentifier("progress.month.summary")
            }
            .padding(.leading, 4)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            HStack(spacing: 0) {
                if offset != 0 {
                    Button("Today") { offset = 0 }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(minWidth: 52, minHeight: 44).contentShape(Rectangle())
                        .accessibilityIdentifier("progress.month.today")
                }
                step(-1, "chevron.left", "Previous month", "progress.month.prev")
                step(1, "chevron.right", "Next month", "progress.month.next").disabled(offset >= 0).opacity(offset >= 0 ? 0.3 : 1)
            }
            .buttonStyle(SetupPressStyle())
        }
    }

    private func step(_ change: Int, _ symbol: String, _ title: String, _ identifier: String) -> some View {
        Button { offset += change } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                .iconFrame(44).contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }

    private func day(_ cell: Cell) -> some View {
        let isToday = cell.id == store.todayKey
        let future = cell.id > store.todayKey
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let number = DayIdentity.formatted(key: cell.id, rawDate: .now, style: .dateTime.day())
        let solo = peptideID == nil ? nil : cell.taken.first?.displayColor
        let complete = (cell.fraction ?? 0) >= 1
        return VStack(spacing: 4) {
            Text(number).font(.subheadline.weight(isToday ? .heavy : .semibold)).monospacedDigit()
                .foregroundStyle(solo != nil && complete ? .white : isToday ? Daybook.cobalt : future ? Daybook.muted.opacity(0.6) : Daybook.ink)
            HStack(spacing: 2.5) {
                if solo == nil {
                    ForEach(cell.taken.prefix(cell.taken.count > 4 ? 3 : 4)) { Circle().fill($0.displayColor.color).frame(width: 5.5, height: 5.5) }
                    if cell.taken.count > 4 { Text("+").font(.system(size: 8, weight: .heavy)).foregroundStyle(Daybook.muted) }
                }
                if cell.skipped { Capsule().fill(solo != nil && complete ? .white : Daybook.muted.opacity(0.75)).frame(width: 6, height: 2) }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity).frame(height: 46)
        .background {
            if let solo { shape.fill(solo.cap.opacity(complete ? 1 : 0.28)) }
            else if peptideID == nil && complete { shape.fill(Daybook.sage) }
        }
        .overlay { if isToday { shape.strokeBorder(Daybook.cobalt, lineWidth: 1.8) } }
        .contentShape(Rectangle())
    }

    private func spoken(_ cell: Cell) -> String {
        var text = DayIdentity.formatted(key: cell.id, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide))
        if cell.skipped { text += ", skipped dose" }
        if !cell.taken.isEmpty { text += ", \(cell.taken.map(\.name).joined(separator: ", ")) taken" }
        return text
    }

    /// Only needed when the filter above is a menu, because its chips already name each colour.
    private func legend(_ cells: [Cell]) -> some View {
        let used = store.journal.protocolPeptides.filter { peptide in cells.contains { $0.taken.contains { $0.id == peptide.id } } }
        return SetupFlowLayout(spacing: 12) {
            ForEach(used) { peptide in
                HStack(spacing: 6) {
                    PeptideDot(color: peptide.displayColor)
                    Text(peptide.name).font(.footnote.weight(.medium)).foregroundStyle(Daybook.ink)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour key: \(used.map(\.name).joined(separator: ", "))")
        .accessibilityIdentifier("progress.calendar.legend")
    }
}
