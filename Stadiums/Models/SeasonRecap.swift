import Foundation

/// What someone did in one season, worked out from their visits. Anything they didn't record is left out, not guessed.
struct SeasonRecap: Equatable {
    var season: String
    var visits: Int
    var grounds: Int
    /// Grounds they hadn't been to before.
    var newGrounds: Int
    /// Goals in the matches with a score.
    var goals: Int
    var matchesWithScores: Int
    /// "Everton 4–0 Fulham". Nil if no recorded match was won.
    var biggestWin: String?
    /// More than one when teams tie. Empty if nobody was seen twice, or too many tie to be interesting.
    var mostSeen: [String]
    var timesSeen: Int
    /// Visits in each month, from July to June.
    var months: [Int]

    /// Seasons with a dated visit, newest first.
    static func seasons(in visits: [Visit]) -> [String] {
        Set(visits.compactMap(\.season)).sorted(by: >)
    }

    /// Needs every visit, not just this season's, to know which grounds were new. Nil if there were none in the season.
    init?(season: String, in all: [Visit]) {
        let visits = all.filter { $0.season == season }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        guard !visits.isEmpty else { return nil }
        self.season = season
        self.visits = visits.count
        let grounds = Set(visits.map(\.stadiumID))
        self.grounds = grounds.count
        // A visit without a date may have come first, so that ground can't be called new.
        let seenBefore = Set(all.filter { visit in visit.season.map { $0 < season } ?? true }.map(\.stadiumID))
        newGrounds = grounds.subtracting(seenBefore).count

        let scores = visits.compactMap { visit in
            visit.homeScore.flatMap { home in visit.awayScore.map { (visit: visit, home: home, away: $0) } }
        }
        matchesWithScores = scores.count
        goals = scores.reduce(0) { $0 + $1.home + $1.away }
        // The widest margin, then the most goals, then the latest.
        var best: (margin: Int, goals: Int, text: String?) = (0, 0, nil)
        for (visit, home, away) in scores where home != away {
            let margin = abs(home - away)
            if (margin, home + away) > (best.margin, best.goals) { best = (margin, home + away, visit.matchText) }
        }
        biggestWin = best.text

        let teams = visits.flatMap { visit in
            Dictionary(visit.teams.map { ($0.key, $0.name) }, uniquingKeysWith: { first, _ in first }).map { (key: $0.key, name: $0.value) }
        }
        let seen = Dictionary(grouping: teams, by: \.key)
        let most = seen.values.map(\.count).max() ?? 0
        let names = seen.values.filter { $0.count == most }.map { $0[0].name }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let isInteresting = most > 1 && names.count <= 2
        mostSeen = isInteresting ? names : []
        timesSeen = isInteresting ? most : 0

        var months = Array(repeating: 0, count: 12)
        let calendar = Calendar(identifier: .gregorian)
        for date in visits.compactMap(\.date) { months[(calendar.component(.month, from: date) + 5) % 12] += 1 }
        self.months = months
    }
}

extension SeasonRecap {
    /// "3 visits", or "1 visit".
    static func count(_ number: Int, _ singular: String, _ plural: String) -> String {
        "\(number) \(number == 1 ? singular : plural)"
    }

    var mostSeenText: String? {
        mostSeen.isEmpty ? nil : "\(mostSeen.formatted(.list(type: .and))), \(timesSeen) matches\(mostSeen.count > 1 ? " each" : "")"
    }

    /// Month names in season order, starting with July.
    static func monthNames(_ style: KeyPath<Calendar, [String]>, locale: Locale = .current) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        // Without a locale, the names come out as numbers.
        calendar.locale = locale
        let names = calendar[keyPath: style]
        return Array(names[6...] + names[..<6])
    }
}
