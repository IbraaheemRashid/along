import AppIntents
import SwiftUI
import WidgetKit

struct AlongWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AlongWidgetEntry

    var body: some View {
        switch family {
        case .systemMedium: MediumView(entry: entry)
        case .accessoryCircular: CircularView(entry: entry)
        case .accessoryRectangular: RectangularView(entry: entry)
        case .accessoryInline: InlineView(entry: entry)
        default: SmallView(entry: entry)
        }
    }
}

// MARK: - Words

private extension AlongWidgetEntry {
    var isPrivate: Bool { hidesNames || moment.isPrivate }
    func name(_ dose: AlongWidgetDose) -> String { isPrivate ? "Scheduled dose" : dose.name ?? "Scheduled dose" }
    func amount(_ dose: AlongWidgetDose) -> String? { isPrivate ? nil : dose.amount }
    func tint(_ dose: AlongWidgetDose) -> Color? {
        isPrivate ? nil : dose.tint.map { Color(red: $0.red, green: $0.green, blue: $0.blue) }
    }
    /// "8:00 PM" today, "Tomorrow, 8:00 AM" otherwise.
    func when(_ dose: AlongWidgetDose, day: String? = nil) -> String {
        [day, dose.at.timeText].compactMap { $0 }.joined(separator: ", ")
    }
    var count: String { "\(moment.recorded) of \(moment.today.count)" }
}

private extension Date {
    var timeText: String { formatted(date: .omitted, time: .shortened) }
}

// MARK: - Small

private struct SmallView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: AlongWidgetEntry
    private var moment: AlongWidgetMoment { entry.moment }

    var body: some View {
        content
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .containerBackground(for: .widget) { HeroBackground() }
    }

    @ViewBuilder private var content: some View {
        switch moment.phase {
        case .due: if let dose = moment.next { due(dose) }
        case .done:
            message("All done for today", detail: comingUp) {
                EmblemStamp(symbol: "checkmark", rim: "All logged", size: 66, ink: .white).rotationEffect(.degrees(-9))
            }
        case .rest:
            message("No doses today", detail: comingUp) { symbol("moon.stars.fill") }
        case .noPlan:
            message("Nothing scheduled", detail: "Set days and times in Along.") { symbol("calendar") }
        case .unknown:
            message("Open Along", detail: "Your plan will show here.") { symbol("list.clipboard.fill") }
        }
    }

    private var comingUp: String? {
        moment.next.map { "Next: \(entry.when($0, day: moment.nextDay))" }
    }

    private func due(_ dose: AlongWidgetDose) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text.caps(moment.isSample ? "Sample dose" : "Next dose").font(.caption2.weight(.bold)).tracking(0.7).opacity(0.8)
                        .lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 1)
                    Text(entry.name(dose)).font(.headline.weight(.bold)).tracking(-0.2)
                        .lineLimit(2).minimumScaleFactor(0.8).privacySensitive()
                    if let amount = entry.amount(dose) {
                        Text(amount).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
                    }
                    Text(dose.at.timeText).font(.footnote.weight(.medium)).opacity(0.9).lineLimit(1)
                }
                .monospacedDigit()
                Spacer(minLength: 0)
                DoseEmblem(entry: entry, dose: dose, height: 58)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 6)
            LogButton(dose: dose, name: entry.name(dose), badge: moment.today.count > 1 ? entry.count : nil)
        }
    }

    private func message(_ title: String, detail: String?, @ViewBuilder art: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) {
                art()
                Spacer(minLength: 0)
                if moment.isSample { SampleTag() }
            }
            Spacer(minLength: 0)
            Text(title).font(.headline.weight(.bold)).tracking(-0.2).lineLimit(2).minimumScaleFactor(0.85)
            if let detail { Text(detail).font(.caption.weight(.medium)).monospacedDigit().opacity(0.88).lineLimit(2) }
        }
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 20, weight: .semibold))
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.18), in: Circle())
            .accessibilityHidden(true)
    }
}

private struct HeroBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Rectangle().fill(Daybook.hero(scheme))
            .overlay { PostmarkWaves(spacing: 13).stroke(.white.opacity(0.10), lineWidth: 1.6) }
    }
}

/// The dose's vial, in its own colour. Tinted Home Screens flatten drawings to
/// one shade, so they get a symbol; a private widget gets nothing that names it.
private struct DoseEmblem: View {
    @Environment(\.widgetRenderingMode) private var mode
    let entry: AlongWidgetEntry
    let dose: AlongWidgetDose
    var height: CGFloat

    var body: some View {
        if let tint = entry.tint(dose), let name = dose.name, mode == .fullColor {
            VialDrawing(fraction: 0.62, tint: tint, monogram: VaultArt.monogram(for: name))
                .frame(height: height)
                .rotationEffect(.degrees(7))
                .shadow(color: .black.opacity(0.25), radius: 5, x: -2, y: 4)
        } else {
            Image(systemName: entry.isPrivate ? "bell.fill" : "cross.vial.fill")
                .font(.system(size: height * 0.32, weight: .semibold))
                .frame(width: height * 0.62, height: height * 0.62)
                .background(.white.opacity(0.18), in: Circle())
                .widgetAccentable()
                .accessibilityHidden(true)
        }
    }
}

private struct LogButton: View {
    @Environment(\.widgetRenderingMode) private var mode
    let dose: AlongWidgetDose
    let name: String
    var badge: String?

    var body: some View {
        Button(intent: LogDoseIntent(dose: dose.id)) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark").font(.footnote.weight(.black))
                Text("Log").font(.subheadline.weight(.bold))
                if let badge {
                    Spacer(minLength: 2)
                    Text(badge).font(.caption.weight(.semibold)).monospacedDigit().opacity(0.7)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity).frame(height: 38)
            .foregroundStyle(mode == .fullColor ? Color(red: 0.118, green: 0.263, blue: 0.784) : .white)
            .background(.white.opacity(mode == .fullColor ? 1 : 0.22), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(name), \(dose.at.timeText)")
        .accessibilityHint(badge.map { "\($0) logged today" } ?? "")
    }
}

private struct SampleTag: View {
    var body: some View {
        Text.caps("Sample").font(.system(size: 8, weight: .heavy)).tracking(0.5)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.white.opacity(0.24), in: Capsule())
    }
}

// MARK: - Medium

private struct MediumView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var hasBackground
    let entry: AlongWidgetEntry
    private static let stub: CGFloat = 118
    private var moment: AlongWidgetMoment { entry.moment }
    private var ink: Color { hasBackground && mode == .fullColor ? Daybook.ink : .white }

    var body: some View {
        HStack(spacing: 0) {
            stub.frame(width: Self.stub)
            list
                .padding(.leading, 15).padding(.trailing, 10).padding(.vertical, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .containerBackground(for: .widget) { ticket }
    }

    /// A ticket: a cobalt stub torn along a perforated line.
    private var ticket: some View {
        HStack(spacing: 0) {
            HeroBackground().frame(width: Self.stub).clipped()
            Daybook.surface
        }
        .overlay(alignment: .leading) {
            Line().stroke(Daybook.surface, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [0.1, 9.2]))
                .frame(width: 5).offset(x: Self.stub - 2.5)
        }
    }

    private var stub: some View {
        VStack(spacing: 9) {
            if moment.phase == .done {
                EmblemStamp(symbol: "checkmark", rim: "All logged", size: 82, ink: .white).rotationEffect(.degrees(-9))
            } else {
                ZStack {
                    Circle().stroke(.white.opacity(0.24), lineWidth: 7)
                    Circle().trim(from: 0, to: moment.fraction ?? 0)
                        .stroke(.white, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .opacity(moment.recorded > 0 ? 1 : 0)
                        .widgetAccentable()
                    centre
                }
                .frame(width: 70, height: 70)
            }
            VStack(spacing: 1) {
                Text(caption.title).font(.caption2.weight(.bold)).opacity(0.8)
                Text(caption.value).font(.subheadline.weight(.bold)).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(moment.today.isEmpty ? "No doses today" : "\(entry.count) logged today"). \(caption.title) \(caption.value)")
    }

    @ViewBuilder private var centre: some View {
        switch moment.phase {
        case .due, .done:
            VStack(spacing: -2) {
                Text(moment.recorded, format: .number).font(.system(size: 25, weight: .heavy))
                Text("of \(moment.today.count)").font(.system(size: 11, weight: .bold)).opacity(0.85)
            }
            .monospacedDigit()
        case .rest: Image(systemName: "moon.stars.fill").font(.system(size: 24, weight: .semibold))
        case .noPlan: Image(systemName: "calendar").font(.system(size: 24, weight: .semibold))
        case .unknown: Image(systemName: "list.clipboard.fill").font(.system(size: 24, weight: .semibold))
        }
    }

    private var caption: (title: String, value: String) {
        guard let next = moment.next else {
            return moment.phase == .done ? ("Today", "All done") : ("Along", moment.phase == .unknown ? "Open app" : "No schedule")
        }
        return (moment.nextDay.map { "Next, \($0)" } ?? "Next dose", next.at.timeText)
    }

    @ViewBuilder private var list: some View {
        let isToday = !moment.today.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text.caps(isToday ? "Today" : moment.upcoming.isEmpty ? "Along" : "Coming up")
                    .font(.caption2.weight(.bold)).tracking(0.8).foregroundStyle(ink.opacity(0.62))
                Spacer()
                if moment.isSample {
                    Text.caps("Sample").font(.system(size: 8, weight: .heavy)).tracking(0.5).foregroundStyle(ink.opacity(0.7))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(ink.opacity(0.1), in: Capsule())
                } else if moment.today.count > shown.count {
                    Text("+\(moment.today.count - shown.count) more").font(.caption2.weight(.semibold)).foregroundStyle(ink.opacity(0.62))
                }
            }
            .padding(.trailing, 6)
            Spacer(minLength: 2)
            if isToday {
                ForEach(shown) { row($0) }
            } else if moment.upcoming.isEmpty {
                Text(moment.phase == .unknown ? "Open Along to see your plan here." : "Set days and times in Along and they’ll show up here.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(ink)
            } else {
                ForEach(moment.upcoming.prefix(3)) { row($0.dose, day: $0.day) }
            }
            Spacer(minLength: 0)
        }
    }

    /// Three rows fit. Doses still to log come first when there are more.
    private var shown: [AlongWidgetDose] {
        guard moment.today.count > 3 else { return moment.today }
        let first = moment.today.filter { !$0.isRecorded } + moment.today.filter(\.isRecorded).reversed()
        return first.prefix(3).sorted { $0.at < $1.at }
    }

    private func row(_ dose: AlongWidgetDose, day: String? = nil) -> some View {
        HStack(spacing: 9) {
            Link(destination: URL(string: day == nil ? "along://dose/\(dose.id)" : "along://today") ?? URL(string: "along://today")!) {
                HStack(spacing: 9) {
                    badge(dose)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.name(dose)).font(.footnote.weight(.semibold)).foregroundStyle(ink).privacySensitive()
                        Text(detail(dose, day: day)).font(.caption2.weight(.medium)).monospacedDigit()
                            .foregroundStyle(ink.opacity(0.66))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            if day == nil { mark(dose) }
        }
        .frame(height: 38)
    }

    private func detail(_ dose: AlongWidgetDose, day: String?) -> String {
        if let recorded = dose.recordedAt { return dose.isSkipped ? "Skipped" : "Taken \(recorded.timeText)" }
        return [entry.when(dose, day: day), entry.amount(dose)].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private func badge(_ dose: AlongWidgetDose) -> some View {
        let tint = mode == .fullColor ? entry.tint(dose) ?? Daybook.action : .white.opacity(0.22)
        ZStack {
            Circle().fill(tint)
            if let name = dose.name, !entry.isPrivate {
                Text(VaultArt.monogram(for: name)).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(.white)
            } else {
                Image(systemName: "bell.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: 27, height: 27)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(_ dose: AlongWidgetDose) -> some View {
        if dose.isRecorded {
            Image(systemName: dose.isSkipped ? "minus.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(mode == .fullColor ? (dose.isSkipped ? Daybook.muted : Daybook.leaf) : .white)
                .frame(width: 40, height: 38)
                .accessibilityLabel(dose.isSkipped ? "Skipped" : "Taken")
        } else {
            Button(intent: LogDoseIntent(dose: dose.id)) {
                Circle().strokeBorder(mode == .fullColor ? Daybook.cobalt : .white, lineWidth: 2)
                    .frame(width: 23, height: 23)
                    .frame(width: 40, height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log \(entry.name(dose)), \(dose.at.timeText)")
        }
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY + 5))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

// MARK: - Lock Screen

private struct CircularView: View {
    let entry: AlongWidgetEntry
    private var moment: AlongWidgetMoment { entry.moment }

    var body: some View {
        Gauge(value: moment.fraction ?? 0) {
            Text("Doses")
        } currentValueLabel: {
            switch moment.phase {
            case .due: Text("\(moment.recorded)/\(moment.today.count)").monospacedDigit()
            case .done: Image(systemName: "checkmark").fontWeight(.bold)
            case .rest: Image(systemName: "moon.stars.fill")
            case .noPlan, .unknown: Image(systemName: "calendar")
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(moment.today.isEmpty ? "Along, no doses today" : "Along, \(entry.count) doses logged today")
    }
}

private struct RectangularView: View {
    let entry: AlongWidgetEntry
    private var moment: AlongWidgetMoment { entry.moment }

    private var lines: (eyebrow: String, title: String, detail: String?) {
        switch moment.phase {
        case .due:
            guard let next = moment.next else { return ("Along", "Today", nil) }
            return (moment.today.count > 1 ? "\(entry.count) logged" : "Next dose", entry.name(next),
                    [next.at.timeText, entry.amount(next)].compactMap { $0 }.joined(separator: " · "))
        case .done: return ("Along", "All done for today", moment.next.map { "Next: \(entry.when($0, day: moment.nextDay))" })
        case .rest: return ("Along", "No doses today", moment.next.map { "Next: \(entry.when($0, day: moment.nextDay))" })
        case .noPlan: return ("Along", "Nothing scheduled", nil)
        case .unknown: return ("Along", "Open Along", "to see your plan here")
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Capsule().frame(width: 3).widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text(lines.eyebrow).font(.caption.weight(.semibold)).widgetAccentable()
                Text(lines.title).font(.headline).privacySensitive(moment.phase == .due)
                if let detail = lines.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .combine)
    }
}

private struct InlineView: View {
    let entry: AlongWidgetEntry
    private var moment: AlongWidgetMoment { entry.moment }

    var body: some View {
        Label(text, systemImage: moment.phase == .done ? "checkmark.circle" : "cross.vial")
            .privacySensitive(moment.phase == .due)
            .containerBackground(.clear, for: .widget)
    }

    private var text: String {
        switch moment.phase {
        case .due: moment.next.map { "\(entry.isPrivate ? "Dose" : entry.name($0)) \($0.at.timeText)" } ?? "Along"
        case .done: "All done for today"
        case .rest: "No doses today"
        case .noPlan, .unknown: "Along"
        }
    }
}
