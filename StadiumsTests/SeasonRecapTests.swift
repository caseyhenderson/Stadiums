import XCTest
@testable import Stadiums

@MainActor
final class SeasonRecapTests: XCTestCase {
    private func visit(_ stadiumID: Int, _ date: String?, _ home: String = "", _ away: String = "", _ score: (Int, Int)? = nil) throws -> Visit {
        // Midday, so the time zone can't move it to another day.
        let visit = Visit(stadiumID: stadiumID, date: try date.map { try Date("\($0)T12:00:00Z", strategy: .iso8601) })
        (visit.homeTeam, visit.awayTeam) = (home, away)
        (visit.homeScore, visit.awayScore) = (score?.0, score?.1)
        return visit
    }

    func testCountsOneSeasonFromJulyToJune() throws {
        let visits = try [visit(1, "2025-06-30"), visit(1, "2025-07-01"), visit(2, "2025-12-26"), visit(2, "2026-06-30"),
                          visit(3, "2026-07-01"), visit(4, nil)]
        XCTAssertEqual(SeasonRecap.seasons(in: visits), ["2026–27", "2025–26", "2024–25"])
        let recap = try XCTUnwrap(SeasonRecap(season: "2025–26", in: visits))
        XCTAssertEqual(recap.visits, 3)
        XCTAssertEqual(recap.grounds, 2)
        XCTAssertEqual(recap.newGrounds, 1, "The first ground was visited the season before")
        XCTAssertEqual(recap.months, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(SeasonRecap(season: "2019–20", in: visits))
        XCTAssertNil(SeasonRecap(season: "", in: []))
    }

    func testAGroundWithAnUndatedVisitIsntCalledNew() throws {
        let visits = try [visit(1, "2025-08-10"), visit(1, nil), visit(2, "2025-08-17")]
        XCTAssertEqual(SeasonRecap(season: "2025–26", in: visits)?.newGrounds, 1)
    }

    func testGoalsAndBiggestWinUseOnlyFullScores() throws {
        let half = try visit(1, "2025-08-01", "Everton", "Leeds United")
        half.homeScore = 9
        let visits = try [visit(1, "2025-08-10", "Everton", "Fulham", (3, 3)), visit(1, "2025-08-17", "Everton", "Burnley", (2, 0)),
                          visit(1, "2025-08-24", "Everton", "Arsenal", (1, 3)), visit(1, "2025-08-31", "Everton", "Chelsea"), half]
        let recap = try XCTUnwrap(SeasonRecap(season: "2025–26", in: visits))
        XCTAssertEqual(recap.goals, 12)
        XCTAssertEqual(recap.matchesWithScores, 3)
        XCTAssertEqual(recap.biggestWin, "Everton 1–3 Arsenal", "The same margin with more goals")
        XCTAssertEqual(recap.mostSeenText, "Everton, 5 matches")

        let draw = try SeasonRecap(season: "2025–26", in: [visit(1, "2025-08-10", "Everton", "Fulham", (0, 0))])
        XCTAssertNil(draw?.biggestWin)
        XCTAssertEqual(draw?.goals, 0)
        XCTAssertNil(draw?.mostSeenText, "Seen once isn't worth saying")
    }

    func testTiesForMostSeen() throws {
        let two = try [visit(1, "2025-08-10", "Everton", "Fulham"), visit(1, "2025-08-17", "Fulham", "Everton")]
        XCTAssertEqual(SeasonRecap(season: "2025–26", in: two)?.mostSeenText, "Everton and Fulham, 2 matches each")
        let four = try two + [visit(1, "2025-09-10", "Leeds United", "Burnley"), visit(1, "2025-09-17", "Burnley", "Leeds United")]
        XCTAssertNil(SeasonRecap(season: "2025–26", in: four)?.mostSeenText)
    }

    func testMonthNamesStartWithJuly() {
        let english = Locale(identifier: "en_GB")
        XCTAssertEqual(SeasonRecap.monthNames(\.veryShortStandaloneMonthSymbols, locale: english).joined(), "JASONDJFMAMJ")
        XCTAssertEqual(SeasonRecap.monthNames(\.standaloneMonthSymbols, locale: english).first, "July")
    }

    func testThePictureIsTheRightSize() throws {
        let recap = try XCTUnwrap(SeasonRecap(season: "2025–26", in: [visit(1, "2025-08-10", "Everton", "Fulham", (4, 0))]))
        let picture = try XCTUnwrap(RecapPicture(recap, photo: nil))
        let image = try XCTUnwrap(UIImage(data: picture.png)?.cgImage)
        XCTAssertEqual([image.width, image.height], [1080, 1350])
    }
}
