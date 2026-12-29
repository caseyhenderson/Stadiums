import AppIntents
import SwiftUI
import WidgetKit

struct ChooseLeagueIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Progress"
    static let description = IntentDescription("Choose which grounds to count.")

    @Parameter(title: "League", default: .all) var league: WidgetLeague
}

struct ProgressEntry: TimelineEntry {
    var date = Date.now
    var league: String?
    /// Nil until the app has been opened.
    var snapshot: WidgetSnapshot?

    var count: WidgetSnapshot.Count? { snapshot?.count(for: league) }

    static let example = ProgressEntry(snapshot: WidgetSnapshot(
        all: .init(visited: 34, total: 93),
        leagues: [.init(league: "International", visited: 1, total: 1), .init(league: "Premier League", visited: 12, total: 20),
                  .init(league: "EFL Championship", visited: 8, total: 24), .init(league: "EFL League One", visited: 9, total: 24),
                  .init(league: "EFL League Two", visited: 4, total: 24)]))
}

struct ProgressProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry { .example }

    func snapshot(for configuration: ChooseLeagueIntent, in context: Context) async -> ProgressEntry {
        let entry = entry(for: configuration)
        // The gallery shows what the widget will look like, even before the app has been opened.
        return context.isPreview && entry.count == nil ? .example : entry
    }

    /// One entry that never runs out. The app asks for a new one whenever a visit changes.
    func timeline(for configuration: ChooseLeagueIntent, in context: Context) async -> Timeline<ProgressEntry> {
        Timeline(entries: [entry(for: configuration)], policy: .never)
    }

    #if os(watchOS)
    /// A watch face can't be asked which league to show, so it offers each one ready made.
    func recommendations() -> [AppIntentRecommendation<ChooseLeagueIntent>] {
        WidgetLeague.allCases.map { league in
            let intent = ChooseLeagueIntent()
            intent.league = league
            return AppIntentRecommendation(intent: intent, description: WidgetLeague.shortName(league.league))
        }
    }
    #endif

    private func entry(for configuration: ChooseLeagueIntent) -> ProgressEntry {
        ProgressEntry(league: configuration.league.league, snapshot: .load())
    }
}

struct ProgressWidget: Widget {
    static let kind = "progress"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: ChooseLeagueIntent.self, provider: ProgressProvider()) { entry in
            ProgressWidgetView(entry: entry)
                .widgetURL(URL(string: "stadiums://progress"))
        }
        .configurationDisplayName("Progress")
        .description("How many grounds you've visited.")
        .supportedFamilies(Self.families)
    }

    #if os(watchOS)
    private static let families: [WidgetFamily] = [.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner]
    #else
    private static let families: [WidgetFamily] = [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
    #endif
}
