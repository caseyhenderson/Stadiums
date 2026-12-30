import XCTest
@testable import Stadiums

/// The supplied results, and what's done with one.
final class MatchResultsTests: XCTestCase {
    private let derby = MatchResult(kickOff: 1200, competition: "league", division: "Premier League", homeTeam: "Liverpool", awayTeam: "Everton",
                                    homeScore: 1, awayScore: 0)

    func testFindsTheMatchAtAGroundOnADay() async {
        let results = MatchResults.shared
        let found = await results.match(at: 1083, on: "2025-04-02")
        XCTAssertEqual(found, derby)
        XCTAssertEqual(found?.occasion, "20:00, Premier League")
        let noMatch = await results.match(at: 1083, on: "2025-04-03")
        XCTAssertNil(noMatch)
        let unknownGround = await results.match(at: 83, on: "2025-04-02")
        XCTAssertNil(unknownGround, "Only whole ground numbers match")
    }

    /// The first and last lines, which are the easiest to lose.
    func testReadsTheWholeFile() async throws {
        let lines = try lines()
        for line in [lines.first, lines.last] {
            let parts = try XCTUnwrap(line)
            let found = await MatchResults.shared.match(at: try XCTUnwrap(Int(parts[0])), on: parts[1])
            XCTAssertEqual(found?.awayTeam, parts[6])
        }
    }

    func testClubsAreAtTheGroundTheyUsedThatDay() async {
        func home(_ ground: Int, _ day: String) async -> String? { await MatchResults.shared.match(at: ground, on: day)?.homeTeam }
        let wembley = await home(1002, "2019-01-13"), stAndrews = await home(1052, "2020-10-02")
        XCTAssertEqual(wembley, "Tottenham Hotspur")
        XCTAssertEqual(stAndrews, "Coventry City")
        let beforeItOpened = try? lines().first { $0[0] == "1090" }?[1]
        XCTAssertEqual(beforeItOpened, "2019-04-03", "Nothing before Tottenham's ground opened")
    }

    func testEveryLineMakesSense() throws {
        let lines = try lines()
        XCTAssertGreaterThan(lines.count, 29_000)
        let grounds = Set(stadiumData.map { String($0.id) }), clubs = Set(Club.all(in: stadiumData).map(\.name))
        XCTAssertEqual(Set(lines.map { $0[0] }), grounds, "Every ground has results")
        XCTAssertEqual(Set(lines.map { $0[0] + $0[1] }).count, lines.count, "One match a day at each ground")
        for line in lines {
            XCTAssertEqual(line.count, 9)
            XCTAssertNotNil(line[1].wholeMatch(of: #/20[12]\d-[01]\d-[0-3]\d/#))
            XCTAssertTrue(line[2].isEmpty || (660...1260).contains(Int(line[2]) ?? 0), "Kick-off \(line)")
            let competition = try XCTUnwrap(Competition(rawValue: line[3]))
            XCTAssertEqual(Stadium.Category(rawValue: line[4]) == nil, [.faCup, .leagueCup].contains(competition), "\(line)")
            XCTAssertTrue(clubs.contains(line[5]), "\(line[5]) must be spelled as in the app")
            XCTAssertTrue((0...12).contains(Int(line[7]) ?? -1) && (0...12).contains(Int(line[8]) ?? -1), "\(line)")
        }
    }

    func testAMissingOrDamagedFileFindsNothing() async throws {
        let damaged = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data("not results".utf8).write(to: damaged)
        defer { try? FileManager.default.removeItem(at: damaged) }
        for file in [nil, damaged] {
            let found = await MatchResults(file: file).match(at: 1083, on: "2025-04-02")
            XCTAssertNil(found)
        }
    }

    func testAsksOnlyWhenNothingEnteredWouldChange() throws {
        var details = VisitDetails(newVisitTo: try XCTUnwrap(stadiumData.first { $0.id == 1083 }))
        XCTAssertTrue(details.couldBe(derby))
        details.awayTeam = "Everton"
        XCTAssertTrue(details.couldBe(derby), "It still needs the score")
        details.awayTeam = "York City"
        XCTAssertFalse(details.couldBe(derby))
        details.awayTeam = ""
        details.homeScore = 2
        XCTAssertFalse(details.couldBe(derby))
    }

    func testFillingInCanBeUndoneWithoutLosingAnythingElse() throws {
        var before = VisitDetails(newVisitTo: try XCTUnwrap(stadiumData.first { $0.id == 1083 }))
        before.note = "Freezing"
        before.extras.seat = "106"
        let after = before.filledIn(from: derby)
        XCTAssertEqual([after.homeTeam, after.awayTeam, after.note, after.extras.seat], ["Liverpool", "Everton", "Freezing", "106"])
        XCTAssertEqual([after.homeScore, after.awayScore, after.extras.kickOff], [1, 0, 1200])
        XCTAssertEqual([after.extras.competition, after.extras.division], ["league", "Premier League"])
        XCTAssertTrue(after.isBetween(derby))
        XCTAssertEqual(after.undoing(from: before, to: after), before)
    }

    private func lines() throws -> [[String]] {
        let file = try XCTUnwrap(Bundle.main.url(forResource: "results.csv", withExtension: "zlib"))
        let text = try (Data(contentsOf: file) as NSData).decompressed(using: .zlib) as Data
        return String(decoding: text, as: UTF8.self).split(separator: "\n").map {
            $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        }
    }
}
