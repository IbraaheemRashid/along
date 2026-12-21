import Charts
import SwiftUI

extension JournalStore {
    var checkInMeasures: [FeelingEntry.Measure] { WeeklyCheckIn.measures(for: journal) }
    var fourWeekStatus: FourWeekSummary.Status {
        FourWeekSummary.status(feelings: journal.feelings ?? [], measures: checkInMeasures,
                               peptides: scheduledPeptides, logs: journal.protocolLogs,
                               today: todayKey, now: max(referenceDate, .now), includeSamples: journal.hasSampleData)
    }
}

/// Today's once-a-week question. Each tap saves straight away, so three
/// measures take three taps. Dismissing hides it until next week; a missed
/// week is simply not recorded.
struct WeeklyCheckInCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.alongReducedMotion) private var reduceMotion
    @AppStorage("weeklyCheckIn.dismissedWeek") private var dismissedWeek = ""
    /// The questions for this sitting, fixed once the first answer is saved.
    @State private var session: [FeelingEntry.Measure]?
    @State private var index = 0
    @State private var isFirst = false
    @State private var finished = false
    @State private var failed = false
    @State private var saved = 0

    private var isDue: Bool {
        WeeklyCheckIn.isDue(feelings: store.journal.feelings ?? [], measures: store.checkInMeasures,
                            today: store.todayKey, dismissedWeek: dismissedWeek.isEmpty ? nil : dismissedWeek)
    }

    var body: some View {
        if session != nil || isDue {
            let measures = session ?? store.checkInMeasures
            let first = session == nil ? WeeklyCheckIn.isFirstCheckIn(store.journal.feelings ?? []) : isFirst
            AppCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        AppSectionTitle(title: first ? "Your first check-in" : "Quick check-in",
                                        trailing: finished ? nil : "\(min(index + 1, measures.count)) of \(measures.count)")
                    }
                    if finished {
                        Label(first ? "Saved. This is what your 4-week summary compares against." : "Saved. See you next week.",
                              systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("checkin.saved")
                    } else if measures.indices.contains(index) {
                        question(measures[index], measures: measures, first: first)
                    }
                    if failed {
                        Text("That answer couldn’t be saved. Your other check-ins are unchanged.")
                            .font(.caption).foregroundStyle(Daybook.muted)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("checkin.card")
            .sensoryFeedback(.selection, trigger: saved)
            .transition(.opacity)
        }
    }

    private func question(_ measure: FeelingEntry.Measure, measures: [FeelingEntry.Measure], first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How’s your \(measure.phrase) this week?")
                .font(.headline).foregroundStyle(Daybook.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button { answer(measure, value, measures: measures, first: first) } label: {
                        Text("\(value)")
                            .font(.body.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(Daybook.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Daybook.edge))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("\(value), \(measure.scale[value - 1])")
                    .accessibilityIdentifier("checkin.rating.\(value)")
                }
            }
            HStack {
                Text(measure.scale[0])
                Spacer()
                Text(measure.scale[4])
            }
            .font(.caption).foregroundStyle(Daybook.muted)
            .accessibilityHidden(true)
            HStack {
                Button(index + 1 < measures.count ? "Skip this one" : "Skip") { advance(measures: measures, first: first) }
                    .accessibilityIdentifier("checkin.skip")
                Spacer()
                if session == nil {
                    Button("Not this week") {
                        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.2)) {
                            dismissedWeek = WeeklyCheckIn.weekStart(of: store.todayKey) ?? ""
                        }
                    }
                    .accessibilityIdentifier("checkin.dismiss")
                }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.muted)
        }
    }

    private func answer(_ measure: FeelingEntry.Measure, _ rating: Int, measures: [FeelingEntry.Measure], first: Bool) {
        var ok = false
        let today = store.todayKey
        let saved = store.updateJournal { ok = $0.recordCheckIn(measure, rating: rating, dayKey: today) }
        failed = !(saved && ok)
        guard !failed else { return }
        self.saved += 1
        advance(measures: measures, first: first)
    }

    private func advance(measures: [FeelingEntry.Measure], first: Bool) {
        if session == nil { session = measures; isFirst = first }
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.2)) {
            if index + 1 < measures.count { index += 1 } else { finished = true }
        }
        guard finished else { return }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(reduceMotion ? nil : DaybookMotion.out(0.25)) { session = nil; index = 0; finished = false }
        }
    }
}

/// On Today once the 4-week summary is ready.
struct FourWeekCard: View {
    let summary: FourWeekSummary
    var isExample = false
    /// The summary is part of Along Plus. Locked, the card says it's ready and opens the paywall.
    var locked = false
    @State private var showing = false
    @State private var showPlus = false

    var body: some View {
        Button { if locked { showPlus = true } else { showing = true } } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    AppSectionTitle(title: "Your 4 weeks")
                    if isExample { ExampleBadge() }
                }
                if locked {
                    Text("Your 4-week summary is ready. It compares your check-ins from before you started with the last 4 weeks.")
                        .font(.subheadline).foregroundStyle(Daybook.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let line = summary.lines.first(where: { $0.average != nil }) ?? summary.lines.first {
                    Text(FourWeekSummary.sentence(for: line))
                        .font(.subheadline).foregroundStyle(Daybook.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Text(locked ? "See it with Along Plus" : "See your summary").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("fourweek.card")
        .sheet(isPresented: $showing) { FourWeekSummaryView(summary: summary, isExample: isExample).alongSheet() }
        .sheet(isPresented: $showPlus) { MembershipView(canClose: true) }
    }
}

/// Progress → Check-ins: what's needed before the summary is ready.
struct FourWeekCountdown: View {
    let status: FourWeekSummary.Status

    var body: some View {
        switch status {
        case .noBaseline:
            note("Check in once a week. After 4 weeks, Along shows how your own check-ins have changed.")
        case let .waiting(daysLeft, checkInsLeft):
            note(FourWeekSummary.countdown(daysLeft: daysLeft, checkInsLeft: checkInsLeft))
        case .ready:
            EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "calendar")
            .font(.subheadline).foregroundStyle(Daybook.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard(fill: Daybook.sage, raised: false)
            .accessibilityIdentifier("fourweek.countdown")
    }
}

struct ExampleBadge: View {
    var body: some View {
        Text("Example data")
            .font(.caption2.weight(.semibold)).foregroundStyle(Daybook.cobalt)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Daybook.sage, in: Capsule())
            .accessibilityIdentifier("fourweek.example")
    }
}

struct FourWeekSummaryView: View {
    let summary: FourWeekSummary
    var isExample = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @State private var shareImage: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FourWeekSummaryContent(summary: summary, isExample: isExample)
                }
                .padding(20)
            }
            .appBackground()
            .navigationTitle("Your 4 weeks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("fourweek.done")
                }
                ToolbarItem(placement: .primaryAction) {
                    if let shareImage {
                        ShareLink(item: shareImage, preview: SharePreview("Your 4 weeks in Along", image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share as image")
                        .accessibilityIdentifier("fourweek.share")
                    }
                }
            }
        }
        .task { render() }
    }

    /// The shared image carries the same caveat as the screen.
    @MainActor private func render() {
        let card = FourWeekSummaryContent(summary: summary, isExample: isExample, forSharing: true)
            .padding(24)
            .frame(width: 390)
            .background(Daybook.paper)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: card)
        renderer.scale = displayScale
        if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
    }
}

/// Shared by the sheet and the share image.
struct FourWeekSummaryContent: View {
    let summary: FourWeekSummary
    var isExample = false
    var forSharing = false

    private var range: String {
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        return DayIdentity.formatted(key: summary.start, rawDate: .distantPast, style: style) + " – "
            + DayIdentity.formatted(key: summary.end, rawDate: .distantPast, style: style)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(forSharing ? "My 4 weeks in Along" : "Your check-ins")
                        .font(.title2.bold()).foregroundStyle(Daybook.ink)
                    Spacer()
                    if isExample { ExampleBadge() }
                }
                Text(range).font(.subheadline).foregroundStyle(Daybook.muted)
            }
            ForEach(summary.lines, id: \.measure) { line in
                AppCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: line.measure.rawValue,
                                        trailing: line.count == 0 ? nil : "\(line.count) \(line.count == 1 ? "check-in" : "check-ins")")
                        FourWeekSparkline(line: line)
                        Text(FourWeekSummary.sentence(for: line))
                            .font(.subheadline).foregroundStyle(Daybook.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("fourweek.line.\(line.measure.rawValue)")
            }
            if !summary.doses.isEmpty {
                AppCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        AppSectionTitle(title: "Doses logged")
                        ForEach(summary.doses, id: \.name) { item in
                            Text(FourWeekSummary.doseLine(item))
                                .font(.subheadline).monospacedDigit().foregroundStyle(Daybook.ink)
                        }
                        if let overlap = summary.overlapNote {
                            Text(overlap).font(.caption).foregroundStyle(Daybook.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("fourweek.overlap")
                        }
                    }
                }
            }
            Text(summary.caveat)
                .font(.footnote).foregroundStyle(Daybook.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("fourweek.caveat")
        }
    }
}

/// Before-you-started point, then one point per week. Missing weeks are gaps.
struct FourWeekSparkline: View {
    let line: FourWeekSummary.Line

    private struct Point: Identifiable {
        var id: Int { slot }
        var slot: Int
        var label: String
        var value: Double
        var run: Int
    }

    private var points: [Point] {
        var result: [Point] = []
        var run = 0
        let values: [Double?] = [line.before.map(Double.init)] + line.weekly
        let labels = ["Before"] + (1...line.weekly.count).map { "Wk \($0)" }
        for (slot, value) in values.enumerated() {
            guard let value else { run += 1; continue }
            result.append(Point(slot: slot, label: labels[slot], value: value, run: slot == 0 ? -1 : run))
        }
        return result
    }

    var body: some View {
        Chart(points) { point in
            if point.run >= 0 {
                LineMark(x: .value("Week", point.label), y: .value(line.measure.rawValue, point.value), series: .value("Run", point.run))
                    .foregroundStyle(Daybook.cobalt)
            }
            PointMark(x: .value("Week", point.label), y: .value(line.measure.rawValue, point.value))
                .foregroundStyle(point.slot == 0 ? Daybook.muted : Daybook.cobalt)
        }
        .chartXScale(domain: ["Before"] + (1...line.weekly.count).map { "Wk \($0)" })
        .chartYScale(domain: 1...5)
        .chartYAxis { AxisMarks(values: [1, 3, 5]) }
        .frame(height: 90)
        .accessibilityHidden(true)
    }
}
