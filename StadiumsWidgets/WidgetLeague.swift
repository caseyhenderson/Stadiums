import AppIntents

/// The league shown, chosen by holding the widget and tapping Edit.
///
/// The names match `Stadium.Category`, which widgets don't include. A test checks they stay the same.
enum WidgetLeague: String, AppEnum, CaseIterable {
    case all
    case international = "International"
    case premierLeague = "Premier League"
    case championship = "EFL Championship"
    case leagueOne = "EFL League One"
    case leagueTwo = "EFL League Two"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "League"
    static let caseDisplayRepresentations: [WidgetLeague: DisplayRepresentation] = [
        .all: "All grounds",
        .international: "International",
        .premierLeague: "Premier League",
        .championship: "Championship",
        .leagueOne: "League One",
        .leagueTwo: "League Two",
    ]

    /// Nil for every ground.
    var league: String? { self == .all ? nil : rawValue }

    /// Short enough for a small widget.
    static func shortName(_ league: String?) -> String {
        league?.replacingOccurrences(of: "EFL ", with: "") ?? "All grounds"
    }
}
