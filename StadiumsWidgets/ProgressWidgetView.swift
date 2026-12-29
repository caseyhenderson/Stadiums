import SwiftUI
import WidgetKit

struct ProgressWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: ProgressEntry

    var body: some View {
        content
            // The system takes this away where it doesn't belong, such as the Lock Screen and StandBy.
            .containerBackground(.background, for: .widget)
    }

    @ViewBuilder private var content: some View {
        if let count = entry.count {
            switch family {
            #if os(iOS)
            case .systemMedium: AllLeagues(count: count, leagues: entry.snapshot?.leagues ?? [])
            case .systemSmall: SmallProgress(count: count)
            #endif
            default: AccessoryProgress(count: count)
            }
        } else {
            NotReady()
        }
    }
}

/// Shown until the app has been opened, because "0 of 93" would be wrong.
private struct NotReady: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryCircular {
            Image(systemName: "sportscourt")
                .font(.title2)
                .accessibilityLabel("Open Stadiums to see your progress")
        } else {
            Text("Open Stadiums to see your progress")
                .font(family == .accessoryRectangular ? .headline : .subheadline)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
        }
    }
}

#if os(iOS)
private struct SmallProgress: View {
    let count: WidgetSnapshot.Count

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: count.fraction)
                    .stroke(count.color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // Keeps the chosen tint on a tinted Home Screen, while the rest goes white.
                    .widgetAccentable()
                VStack(spacing: 0) {
                    Text(count.visited, format: .number).font(.title.bold())
                    Text("of \(count.total)").font(.caption).foregroundStyle(.secondary)
                }
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(14)
            }
            .padding(5)
            Text(WidgetLeague.shortName(count.league))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement()
        .accessibilityLabel(count.spoken)
    }
}

private struct AllLeagues: View {
    let count: WidgetSnapshot.Count
    let leagues: [WidgetSnapshot.Count]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(WidgetLeague.shortName(count.league)).font(.headline)
                Spacer()
                Text("\(count.visited) of \(count.total)").font(.headline)
            }
            .accessibilityElement()
            .accessibilityLabel(count.spoken)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                ForEach(leagues, id: \.league) { league in
                    GridRow {
                        Text(WidgetLeague.shortName(league.league))
                        ProgressView(value: league.fraction).tint(league.color).widgetAccentable()
                        Text("\(league.visited) of \(league.total)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(league.spoken)
                }
            }
            .font(.caption)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        // Any larger and the leagues wouldn't all fit.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
#endif

/// The Lock Screen and Apple Watch sizes.
private struct AccessoryProgress: View {
    @Environment(\.widgetFamily) private var family
    let count: WidgetSnapshot.Count

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("\(name): \(count.visited) of \(count.total)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline).widgetAccentable()
                Text("\(count.visited) of \(count.total)")
                ProgressView(value: count.fraction).widgetAccentable()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement()
            .accessibilityLabel(count.spoken)
        #if os(watchOS)
        case .accessoryCorner:
            Text(count.visited, format: .number)
                .font(.title.bold())
                .widgetCurvesContent()
                .widgetLabel {
                    Gauge(value: count.fraction) {
                        Text(name)
                    } currentValueLabel: {
                        Text("\(count.visited) of \(count.total)")
                    }
                }
                .accessibilityLabel(count.spoken)
        #endif
        default:
            Gauge(value: count.fraction) {
                Text(name)
            } currentValueLabel: {
                Text(count.visited, format: .number)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            .accessibilityElement()
            .accessibilityLabel(count.spoken)
        }
    }

    private var name: String { WidgetLeague.shortName(count.league) }
}

extension WidgetSnapshot.Count {
    var fraction: Double { total > 0 ? min(Double(visited) / Double(total), 1) : 0 }

    var spoken: String { "\(WidgetLeague.shortName(league)), \(visited) of \(total) visited" }

    /// The same colours as the profile.
    var color: Color {
        switch WidgetLeague(rawValue: league ?? "") {
        case .premierLeague: .purple
        case .championship: .blue
        case .leagueOne: .green
        case .leagueTwo: .orange
        case .international: .red
        case .all, nil: .accentColor
        }
    }
}
