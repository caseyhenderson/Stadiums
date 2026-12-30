import Foundation

/// A match someone may have been at.
struct MatchResult: Equatable, Sendable {
    /// Minutes after midnight. Empty if it isn't known.
    var kickOff: Int?
    var competition: String
    /// Empty for a cup match.
    var division: String
    var homeTeam: String
    var awayTeam: String
    var homeScore: Int
    var awayScore: Int

    /// "15:00, EFL League One", or "FA Cup" without a kick-off.
    var occasion: String {
        let name = switch Competition(rawValue: competition) {
        case .league: division
        case .playOff: "\(division) play-off"
        case .faCup: "FA Cup"
        case .leagueCup: "League Cup"
        default: String?.none
        }
        let time = kickOff.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }
        return [time, name].compactMap(\.self).joined(separator: ", ")
    }
}

/// The results supplied with the app, from August 2010. `scripts/make-results.py` makes the file, and says what's in it.
///
/// An actor does its work away from the main thread, one call at a time, so the form stays smooth while the file opens. It
/// replaces a background `DispatchQueue`.
actor MatchResults {
    static let shared = MatchResults(file: Bundle.main.url(forResource: "results.csv", withExtension: "zlib"))

    private let file: URL?
    /// Starts with a new line, so every match has one before it.
    private lazy var results: Data? = file.flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? (($0 as NSData).decompressed(using: .zlib) as Data) }
        .map { Data("\n".utf8) + $0 }

    init(file: URL?) {
        self.file = file
    }

    /// The match at a ground on a day, such as "2024-08-17". No ground has two in one day.
    func match(at stadiumID: Int, on day: String) -> MatchResult? {
        guard let results, let start = results.range(of: Data("\n\(stadiumID),\(day),".utf8))?.lowerBound else { return nil }
        let line = String(decoding: results[(start + 1)...].prefix { $0 != UInt8(ascii: "\n") }, as: UTF8.self)
        let parts = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 9, let homeScore = Int(parts[7]), let awayScore = Int(parts[8]) else { return nil }
        return MatchResult(kickOff: Int(parts[2]), competition: parts[3], division: parts[4], homeTeam: parts[5], awayTeam: parts[6],
                           homeScore: homeScore, awayScore: awayScore)
    }
}

extension VisitDetails {
    /// Whether to ask "Was it this one?". Never if it would change a team or score that someone has entered.
    func couldBe(_ match: MatchResult) -> Bool {
        homeScore == nil && awayScore == nil && (awayTeam.isEmpty || isBetween(match))
    }

    /// Whether this is still about a match that was filled in.
    func isBetween(_ match: MatchResult) -> Bool {
        homeTeam == match.homeTeam && awayTeam == match.awayTeam
    }

    func filledIn(from match: MatchResult) -> VisitDetails {
        var details = self
        details.homeTeam = match.homeTeam
        details.awayTeam = match.awayTeam
        details.homeScore = match.homeScore
        details.awayScore = match.awayScore
        details.extras.kickOff = match.kickOff
        details.extras.competition = match.competition
        details.extras.division = match.division
        return details
    }
}
