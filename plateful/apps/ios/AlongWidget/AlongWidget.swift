import AppIntents
import SwiftUI
import WidgetKit

struct AlongWidgetConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Today’s doses"
    static let description = IntentDescription("Your next dose and today’s plan.")

    @Parameter(title: "Hide names and amounts", default: false)
    var hideCompoundNames: Bool
}

struct AlongWidgetEntry: TimelineEntry {
    let date: Date
    let moment: AlongWidgetMoment
    var hidesNames = false
}

struct AlongTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> AlongWidgetEntry {
        AlongWidgetEntry(date: .now, moment: AlongWidgetSnapshot.example().moment(at: .now))
    }

    func snapshot(for configuration: AlongWidgetConfigurationIntent, in context: Context) async -> AlongWidgetEntry {
        let now = Date.now
        // The gallery shows the example until there is a plan to show.
        var snapshot = AlongWidgetStore.load() ?? AlongWidgetSnapshot(days: [])
        if context.isPreview, snapshot.days.allSatisfy(\.doses.isEmpty) { snapshot = .example(now: now) }
        return AlongWidgetEntry(date: now, moment: snapshot.moment(at: now), hidesNames: configuration.hideCompoundNames)
    }

    func timeline(for configuration: AlongWidgetConfigurationIntent, in context: Context) async -> Timeline<AlongWidgetEntry> {
        let snapshot = AlongWidgetStore.load() ?? AlongWidgetSnapshot(days: [])
        let entries = snapshot.changes(after: .now).map {
            AlongWidgetEntry(date: $0, moment: snapshot.moment(at: $0), hidesNames: configuration.hideCompoundNames)
        }
        // The app reloads this whenever the plan changes, so days ahead are enough.
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct AlongTodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AlongTodayWidget", intent: AlongWidgetConfigurationIntent.self, provider: AlongTimelineProvider()) { entry in
            AlongWidgetEntryView(entry: entry).widgetURL(URL(string: "along://today"))
        }
        .configurationDisplayName("Today’s doses")
        .description("See what’s next and log it from your Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

@main
struct AlongWidgetBundle: WidgetBundle {
    var body: some Widget { AlongTodayWidget() }
}
