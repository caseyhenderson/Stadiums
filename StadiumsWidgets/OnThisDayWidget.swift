import SwiftUI
import WidgetKit

/// A visit from this day in an earlier year, or the latest one.
struct OnThisDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "onThisDay", provider: OnThisDayProvider()) { entry in
            OnThisDayView(entry: entry)
                .widgetURL(URL(string: "stadiums://journal"))
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("On This Day")
        .description("A visit from this day in the past, or your latest one.")
        .supportedFamilies([.systemSmall, .systemMedium])
        // Keeps it off the iPad's Lock Screen and StandBy, where anyone nearby could read it.
        .containerBackgroundRemovable(false)
    }
}

struct OnThisDayEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?

    static let example = OnThisDayEntry(date: .now, snapshot: WidgetSnapshot(
        all: .init(visited: 1, total: 93), leagues: [],
        memories: [.init(date: Calendar.current.date(byAdding: .year, value: -3, to: .now) ?? .now,
                         ground: "Anfield", match: "Liverpool 2–1 Everton")]))
}

struct OnThisDayProvider: TimelineProvider {
    func placeholder(in context: Context) -> OnThisDayEntry { .example }

    func getSnapshot(in context: Context, completion: @escaping (OnThisDayEntry) -> Void) {
        let entry = OnThisDayEntry(date: .now, snapshot: .load())
        completion(context.isPreview && entry.snapshot?.memories.isEmpty != false ? .example : entry)
    }

    /// One entry for each of the next seven days, so it changes at midnight without the app being opened.
    func getTimeline(in context: Context, completion: @escaping (Timeline<OnThisDayEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let today = Calendar.current.startOfDay(for: .now)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        completion(Timeline(entries: days.map { OnThisDayEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

private struct OnThisDayView: View {
    let entry: OnThisDayEntry

    var body: some View {
        if let (memory, years) = entry.snapshot?.memory(on: entry.date) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title(years))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .widgetAccentable()
                Text(memory.ground)
                    .font(.headline)
                    .lineLimit(2)
                if let match = memory.match {
                    // Joined by invisible characters, or a score can be split over two lines.
                    Text(match.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}")).font(.subheadline).lineLimit(2)
                }
                Spacer(minLength: 0)
                Text(memory.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(Color.quiet)
            }
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Any larger and the ground and match wouldn't both fit.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .combine)
        } else {
            Text(entry.snapshot == nil ? "Open Stadiums to see your visits" : "Add a date to a visit to see it here")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
        }
    }

    private func title(_ years: Int?) -> String {
        guard let years else { return "Latest visit" }
        return years == 1 ? "1 year ago today" : "\(years) years ago today"
    }
}
