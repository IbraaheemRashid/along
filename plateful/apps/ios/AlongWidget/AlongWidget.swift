import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration Intent (iOS 17+)

struct AlongWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Along Today"
    static var description = IntentDescription("View today's schedule and next dose time, with optional Privacy Mode.")

    @Parameter(title: "Privacy Mode", default: false)
    var hideCompoundNames: Bool
}

// MARK: - Timeline

struct AlongWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: AlongWidgetSnapshot
    let hideCompoundNames: Bool
}

struct AlongTimelineProvider: AppIntentTimelineProvider {
    typealias Entry = AlongWidgetEntry
    typealias Intent = AlongWidgetConfigurationIntent

    func placeholder(in context: Context) -> AlongWidgetEntry {
        AlongWidgetEntry(
            date: .now,
            snapshot: .placeholder(now: .now),
            hideCompoundNames: false
        )
    }

    func snapshot(for configuration: AlongWidgetConfigurationIntent, in context: Context) async -> AlongWidgetEntry {
        let now = Date.now
        let saved = AlongWidgetStore.load()?.resolved(for: now)
        let snapshot: AlongWidgetSnapshot
        if let saved {
            snapshot = saved
        } else if context.isPreview {
            snapshot = .placeholder(now: now)
        } else {
            snapshot = .empty(now: now)
        }
        return AlongWidgetEntry(
            date: now,
            snapshot: snapshot,
            hideCompoundNames: configuration.hideCompoundNames
        )
    }

    func timeline(for configuration: AlongWidgetConfigurationIntent, in context: Context) async -> Timeline<AlongWidgetEntry> {
        let now = Date.now
        let snapshot = (AlongWidgetStore.load() ?? .empty(now: now)).resolved(for: now)
        let entry = AlongWidgetEntry(
            date: now,
            snapshot: snapshot,
            hideCompoundNames: configuration.hideCompoundNames
        )
        return Timeline(entries: [entry], policy: .after(nextRefreshDate(after: now, snapshot: snapshot)))
    }

    private func nextRefreshDate(after now: Date, snapshot: AlongWidgetSnapshot) -> Date {
        let calendar = Calendar.current
        let nextDay = calendar.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(3600)
        var target = min(nextDay, now.addingTimeInterval(1800))
        if let nextDose = snapshot.nextDoseTime, nextDose > now {
            target = min(target, nextDose.addingTimeInterval(60))
        }
        return max(target, now.addingTimeInterval(300))
    }
}

// MARK: - Daybook Palette (Widget Extension)

private enum WidgetDaybook {
    private static func color(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(
                red: CGFloat((value >> 16) & 255) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255,
                alpha: 1
            )
        })
    }

    static let paper = color(0xf6f2e8, 0x192020)
    static let surface = color(0xfffcf4, 0x242e2c)
    static let ink = color(0x172c2c, 0xf3efe3)
    static let muted = color(0x51615a, 0xb8c3bc)
    static let cobalt = color(0x203f9f, 0xb3c6ff)
    static let onCobalt = color(0xffffff, 0x172b54)
    static let sage = color(0xeaf0e1, 0x2c382e)
    static let track = color(0xe6e0d1, 0x303b39)
    static let edge = color(0x524830, 0xffffff).opacity(0.13)
}

// MARK: - Shared Components

private struct WidgetDoseRing<Center: View>: View {
    var fraction: Double?
    var lineWidth: CGFloat = 5
    var tint: Color = WidgetDaybook.cobalt
    var track: Color = WidgetDaybook.track
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            if let fraction {
                Circle()
                    .stroke(track, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: min(1, max(0, fraction)))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(fraction > 0 ? 1 : 0)
                    .widgetAccentable()
            } else {
                Circle()
                    .stroke(
                        track,
                        style: StrokeStyle(lineWidth: max(1.25, lineWidth * 0.35), dash: [3, 3])
                    )
            }
            center
        }
    }
}

private struct SamplePill: View {
    var body: some View {
        Text("Sample")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(WidgetDaybook.cobalt)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(WidgetDaybook.sage, in: Capsule())
    }
}

// MARK: - Entry Router

struct AlongWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AlongWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            AlongSmallWidgetView(entry: entry)
                .containerBackground(WidgetDaybook.paper, for: .widget)
        case .systemMedium:
            AlongMediumWidgetView(entry: entry)
                .containerBackground(WidgetDaybook.paper, for: .widget)
        case .accessoryCircular:
            AlongAccessoryCircularView(entry: entry)
                .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            AlongAccessoryRectangularView(entry: entry)
                .containerBackground(.clear, for: .widget)
        default:
            AlongSmallWidgetView(entry: entry)
                .containerBackground(WidgetDaybook.paper, for: .widget)
        }
    }
}

// MARK: - Small Home Screen Widget

private struct AlongSmallWidgetView: View {
    let entry: AlongWidgetEntry
    private var snapshot: AlongWidgetSnapshot { entry.snapshot }

    private var nextTimeText: String? {
        snapshot.nextDoseTime?.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("Today")
                            .font(.system(.title3, design: .serif, weight: .regular))
                            .tracking(-0.4)
                            .foregroundStyle(WidgetDaybook.ink)
                        if entry.hideCompoundNames {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(WidgetDaybook.muted)
                                .accessibilityLabel("Privacy Mode on")
                        }
                    }
                    if snapshot.isSample {
                        SamplePill()
                    }
                }
                Spacer(minLength: 4)
                WidgetDoseRing(fraction: snapshot.progressFraction, lineWidth: 4.5) {
                    if snapshot.isAllRecordedToday {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(WidgetDaybook.cobalt)
                            .widgetAccentable()
                    } else if snapshot.scheduledToday > 0 {
                        Text("\(snapshot.recordedToday)/\(snapshot.scheduledToday)")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(WidgetDaybook.ink)
                    } else {
                        Text("–")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(WidgetDaybook.muted)
                    }
                }
                .frame(width: 38, height: 38)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 3) {
                if let nextTimeText {
                    if entry.hideCompoundNames {
                        if let day = snapshot.nextDoseDayLabel, day != "Today" {
                            Text(day)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(WidgetDaybook.muted)
                        }
                        Text("Next dose · \(nextTimeText)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(WidgetDaybook.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("Scheduled dose")
                            .font(.caption)
                            .foregroundStyle(WidgetDaybook.muted)
                            .lineLimit(1)
                    } else {
                        let dayPrefix = (snapshot.nextDoseDayLabel == nil || snapshot.nextDoseDayLabel == "Today")
                            ? "Next"
                            : snapshot.nextDoseDayLabel!
                        Text("\(dayPrefix) · \(nextTimeText)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(WidgetDaybook.cobalt)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .widgetAccentable()
                        Text(snapshot.nextDoseName ?? "Scheduled dose")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WidgetDaybook.ink)
                            .lineLimit(1)
                        if let amount = snapshot.nextDoseAmount {
                            Text(amount)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(WidgetDaybook.muted)
                                .lineLimit(1)
                        }
                    }
                } else if snapshot.isAllRecordedToday {
                    Text("All logged")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetDaybook.ink)
                    Text("Today’s schedule is recorded")
                        .font(.caption)
                        .foregroundStyle(WidgetDaybook.muted)
                        .lineLimit(2)
                } else {
                    Text("Along")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetDaybook.ink)
                    Text(snapshot.dayKey.isEmpty ? "Open Along for today’s schedule" : "Open to view your protocol")
                        .font(.caption)
                        .foregroundStyle(WidgetDaybook.muted)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                snapshot.isAllRecordedToday ? WidgetDaybook.sage : WidgetDaybook.surface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(WidgetDaybook.edge, lineWidth: 0.6)
            )

            if snapshot.scheduledToday > 0 {
                if snapshot.isAllRecordedToday {
                    Text("Done · \(snapshot.recordedToday)/\(snapshot.scheduledToday)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(WidgetDaybook.cobalt)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(WidgetDaybook.sage, in: Capsule())
                } else {
                    Text("\(snapshot.recordedToday) of \(snapshot.scheduledToday) logged today")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(WidgetDaybook.muted)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(smallAccessibilityLabel)
    }

    private var smallAccessibilityLabel: String {
        let countText: String
        if snapshot.scheduledToday > 0 {
            countText = "\(snapshot.recordedToday) of \(snapshot.scheduledToday) doses logged today."
        } else if snapshot.dayKey.isEmpty {
            countText = "Open Along for today’s schedule."
        } else {
            countText = "No doses scheduled today."
        }
        guard let nextTimeText else { return "Along. \(countText)" }
        if entry.hideCompoundNames {
            return "Along. Next dose at \(nextTimeText). \(countText)"
        }
        let name = snapshot.nextDoseName ?? "Scheduled dose"
        return "Along. Next dose: \(name) at \(nextTimeText). \(countText)"
    }
}

// MARK: - Medium Home Screen Widget

private struct AlongMediumWidgetView: View {
    let entry: AlongWidgetEntry
    private var snapshot: AlongWidgetSnapshot { entry.snapshot }

    private var nextTimeText: String? {
        snapshot.nextDoseTime?.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        HStack(spacing: 14) {
            leftColumn
                .frame(width: 108)

            Rectangle()
                .fill(WidgetDaybook.edge)
                .frame(width: 0.8)
                .padding(.vertical, 4)

            rightColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("Today")
                    .font(.system(.title3, design: .serif, weight: .regular))
                    .tracking(-0.4)
                    .foregroundStyle(WidgetDaybook.ink)
                if entry.hideCompoundNames {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(WidgetDaybook.muted)
                }
            }

            if snapshot.isSample {
                SamplePill()
            }

            Spacer(minLength: 0)

            WidgetDoseRing(fraction: snapshot.progressFraction, lineWidth: 5.5) {
                if snapshot.isAllRecordedToday {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(WidgetDaybook.cobalt)
                        .widgetAccentable()
                } else if snapshot.scheduledToday > 0 {
                    VStack(spacing: 0) {
                        Text("\(snapshot.recordedToday)/\(snapshot.scheduledToday)")
                            .font(.system(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(WidgetDaybook.ink)
                    }
                } else {
                    Text("–")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(WidgetDaybook.muted)
                }
            }
            .frame(width: 52, height: 52)

            Spacer(minLength: 0)

            if snapshot.isAllRecordedToday {
                Text("All logged")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetDaybook.cobalt)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(WidgetDaybook.sage, in: Capsule())
            } else if let nextTimeText {
                Text("Next · \(nextTimeText)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetDaybook.cobalt)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .widgetAccentable()
            } else if snapshot.scheduledToday > 0 {
                Text("\(snapshot.recordedToday) of \(snapshot.scheduledToday) logged")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(WidgetDaybook.muted)
                    .lineLimit(1)
            } else {
                Text("Along")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(WidgetDaybook.muted)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !snapshot.upcomingToday.isEmpty {
                ForEach(snapshot.upcomingToday.prefix(3)) { dose in
                    doseRow(dose)
                }
                Spacer(minLength: 0)
            } else if let nextTimeText {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.hideCompoundNames ? "Next dose · \(nextTimeText)" : (snapshot.nextDoseName ?? "Scheduled dose"))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(WidgetDaybook.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if entry.hideCompoundNames {
                        Text(snapshot.nextDoseDayLabel.map { "\($0) · Scheduled dose" } ?? "Scheduled dose")
                            .font(.caption)
                            .foregroundStyle(WidgetDaybook.muted)
                            .lineLimit(1)
                    } else {
                        let dayLabel = snapshot.nextDoseDayLabel ?? "Upcoming"
                        let detail = snapshot.nextDoseAmount.map { "\(dayLabel) · \(nextTimeText) · \($0)" }
                            ?? "\(dayLabel) · \(nextTimeText)"
                        Text(detail)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(WidgetDaybook.muted)
                            .lineLimit(2)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WidgetDaybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(WidgetDaybook.edge, lineWidth: 0.6)
                )
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.dayKey.isEmpty ? "Open Along for today’s schedule" : "No doses scheduled today")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetDaybook.ink)
                    Text(snapshot.dayKey.isEmpty ? "Open Along to refresh your schedule or log a dose." : "Open Along to review your protocol or log a dose.")
                        .font(.caption)
                        .foregroundStyle(WidgetDaybook.muted)
                        .lineLimit(2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WidgetDaybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(WidgetDaybook.edge, lineWidth: 0.6)
                )
                Spacer(minLength: 0)
            }
        }
    }

    private func doseRow(_ dose: AlongWidgetDose) -> some View {
        let title = entry.hideCompoundNames ? "Scheduled dose" : dose.name
        let amount = entry.hideCompoundNames ? nil : dose.amount

        return HStack(spacing: 8) {
            Image(systemName: dose.isLogged ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(dose.isLogged ? WidgetDaybook.cobalt : WidgetDaybook.muted)
                .widgetAccentable()

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetDaybook.ink)
                    .lineLimit(1)
                if let amount {
                    Text(amount)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(WidgetDaybook.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Text(dose.timeLabel)
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(dose.isLogged ? WidgetDaybook.cobalt : WidgetDaybook.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, amount == nil ? 7 : 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            dose.isLogged ? WidgetDaybook.sage : WidgetDaybook.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(WidgetDaybook.edge, lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(doseAccessibilityLabel(dose))
    }

    private func doseAccessibilityLabel(_ dose: AlongWidgetDose) -> String {
        let state = dose.isLogged ? "Logged" : "Scheduled"
        if entry.hideCompoundNames {
            return "\(state) dose at \(dose.timeLabel)"
        }
        if let amount = dose.amount {
            return "\(dose.name), \(amount), \(state) at \(dose.timeLabel)"
        }
        return "\(dose.name), \(state) at \(dose.timeLabel)"
    }
}

// MARK: - Lock Screen Circular Widget (Always Minimal & Privacy-Safe)

private struct AlongAccessoryCircularView: View {
    let entry: AlongWidgetEntry
    private var snapshot: AlongWidgetSnapshot { entry.snapshot }

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            WidgetDoseRing(
                fraction: snapshot.progressFraction,
                lineWidth: 4,
                tint: .primary,
                track: .primary.opacity(0.22)
            ) {
                if snapshot.isAllRecordedToday {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                } else if snapshot.scheduledToday > 0 {
                    Text("\(snapshot.recordedToday)/\(snapshot.scheduledToday)")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.8)
                } else {
                    Text("–")
                        .font(.system(size: 15, weight: .medium))
                }
            }
            .padding(4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            snapshot.scheduledToday > 0
                ? "Along: \(snapshot.recordedToday) of \(snapshot.scheduledToday) doses logged today"
                : (snapshot.dayKey.isEmpty ? "Open Along for today’s schedule" : "Along: no doses scheduled today")
        )
    }
}

// MARK: - Lock Screen Rectangular Widget

private struct AlongAccessoryRectangularView: View {
    let entry: AlongWidgetEntry
    private var snapshot: AlongWidgetSnapshot { entry.snapshot }

    private var nextTimeText: String? {
        snapshot.nextDoseTime?.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        HStack(spacing: 8) {
            WidgetDoseRing(
                fraction: snapshot.progressFraction,
                lineWidth: 3.2,
                tint: .primary,
                track: .primary.opacity(0.22)
            ) {
                if snapshot.isAllRecordedToday {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                } else if snapshot.scheduledToday > 0 {
                    Text("\(snapshot.recordedToday)")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                } else {
                    Text("–")
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text("Along")
                        .font(.system(.caption, design: .serif, weight: .semibold))
                    if snapshot.scheduledToday > 0 {
                        Text("· \(snapshot.recordedToday)/\(snapshot.scheduledToday)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    if entry.hideCompoundNames {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                if let nextTimeText {
                    let prefix = (snapshot.nextDoseDayLabel == nil || snapshot.nextDoseDayLabel == "Today")
                        ? "Next · \(nextTimeText)"
                        : "Next · \(snapshot.nextDoseDayLabel!) \(nextTimeText)"
                    Text(prefix)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(entry.hideCompoundNames ? "Scheduled dose" : (snapshot.nextDoseName ?? "Scheduled dose"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if snapshot.isAllRecordedToday {
                    Text("All logged today")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(snapshot.recordedToday) of \(snapshot.scheduledToday) recorded")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if snapshot.dayKey.isEmpty {
                    Text("Open Along")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("for today’s schedule")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("No doses scheduled")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("Open Along")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rectangularAccessibilityLabel)
    }

    private var rectangularAccessibilityLabel: String {
        guard let nextTimeText else {
            if snapshot.isAllRecordedToday {
                return "Along. All \(snapshot.scheduledToday) scheduled doses logged today."
            }
            return snapshot.dayKey.isEmpty
                ? "Open Along for today’s schedule."
                : "Along. No doses scheduled today."
        }
        if entry.hideCompoundNames {
            return "Along. Next dose at \(nextTimeText). Scheduled dose."
        }
        let name = snapshot.nextDoseName ?? "Scheduled dose"
        return "Along. Next dose: \(name) at \(nextTimeText)."
    }
}

// MARK: - Widget & Bundle

struct AlongTodayWidget: Widget {
    let kind = "AlongTodayWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: AlongWidgetConfigurationIntent.self,
            provider: AlongTimelineProvider()
        ) { entry in
            AlongWidgetEntryView(entry: entry)
                .widgetURL(URL(string: "along://today"))
        }
        .configurationDisplayName("Today")
        .description("Keep today's protocol and next scheduled time at a glance, with optional Privacy Mode.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
        ])
    }
}

@main
struct AlongWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlongTodayWidget()
    }
}
