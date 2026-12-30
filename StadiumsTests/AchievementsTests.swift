import XCTest
import SwiftData
@testable import Stadiums

@MainActor
final class AchievementsTests: XCTestCase {
    private let stadiums = StadiumRelease.bundled.stadiums
    private var defaults: UserDefaults!
    private let suite = "AchievementsTests"

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func date(_ text: String) throws -> Date {
        try Date("\(text)T15:00:00Z", strategy: .iso8601)
    }

    private func ground(_ name: String) throws -> Stadium {
        try XCTUnwrap(stadiums.first { $0.name == name })
    }

    private func badge(_ id: String, in journey: Journey) throws -> Achievement {
        try XCTUnwrap(journey.achievements.first { $0.id == id })
    }

    private func makeApp() throws -> (UserData, VisitLog) {
        let userData = UserData(stadiums: stadiums, storage: FavouritesStorage(defaults: defaults))
        let log = try VisitLog(userData: userData, configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return (userData, log)
    }

    /// Badges are worked out just after a change.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }

    func testIDsAreUniqueAndUnchanged() {
        let ids = Journey(visits: [], stadiums: stadiums, home: nil).achievements.map(\.id)
        // Earned badges are saved under these, so none may change or go.
        XCTAssertEqual(ids, [
            "grounds-1", "grounds-10", "grounds-20", "grounds-30", "grounds-40", "grounds-50", "grounds-60", "grounds-70", "grounds-80",
            "grounds-90", "grounds-all", "mighty-rovers",
            "league-international", "league-premier", "league-championship", "league-one", "league-two",
            "miles-100", "miles-500", "miles-1000", "miles-2500", "miles-5000", "miles-10000", "miles-25000",
            "goals-25", "goals-100", "goals-250", "seasons-5", "seasons-10", "return-5",
        ])
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testTheDateIsTheVisitThatReachedTheTarget() throws {
        // Logged out of order, with two visits to the first ground.
        let visits = try stadiums.prefix(10).enumerated().reversed().map { index, stadium in
            Visit(stadiumID: stadium.id, date: try date("2020-01-\(10 + index)"))
        } + [Visit(stadiumID: stadiums[0].id, date: try date("2024-01-01"))]
        let journey = Journey(visits: visits, stadiums: stadiums, home: nil)
        XCTAssertEqual(journey.grounds, 10)
        XCTAssertEqual(try badge("grounds-1", in: journey).reached, try date("2020-01-10"))
        XCTAssertEqual(try badge("grounds-10", in: journey).reached, try date("2020-01-19"))
        let next = try badge("grounds-20", in: journey)
        XCTAssertNil(next.reached)
        XCTAssertEqual(next.progress, 10)
    }

    func testAVisitWithNoDateCountsFromWhenItWasAdded() throws {
        let visit = Visit(stadiumID: stadiums[0].id)
        XCTAssertEqual(try badge("grounds-1", in: Journey(visits: [visit], stadiums: stadiums, home: nil)).reached, visit.created)
    }

    func testMilesAreThereAndBackForEveryVisit() throws {
        let anfield = try ground("Anfield"), oldTrafford = try ground("Old Trafford")
        let home = HomeTown(name: "Liverpool", coordinates: anfield.coordinates)
        // One with no date still counts.
        let visits = [Visit(stadiumID: oldTrafford.id), Visit(stadiumID: oldTrafford.id, date: try date("2024-01-01")), Visit(stadiumID: anfield.id)]
        let journey = Journey(visits: visits, stadiums: stadiums, home: home)
        // Old Trafford is about 29 miles from Anfield, so two trips there and back are 116.
        XCTAssertEqual(Double(try XCTUnwrap(journey.miles)), 116, accuracy: 12)
        XCTAssertNotNil(try badge("miles-100", in: journey).reached)
        XCTAssertNil(try badge("miles-500", in: journey).reached)
        XCTAssertNil(Journey(visits: visits, stadiums: stadiums, home: nil).miles)
    }

    func testGoalsSeasonsAndReturnVisits() throws {
        let visits = try (0..<5).map { year in
            let visit = Visit(stadiumID: stadiums[0].id, date: try date("\(2015 + year)-09-01"))
            visit.homeScore = 3
            visit.awayScore = 2
            return visit
        } + [Visit(stadiumID: stadiums[1].id)]
        let journey = Journey(visits: visits, stadiums: stadiums, home: nil)
        XCTAssertEqual(journey.goals, 25)
        XCTAssertEqual(journey.seasons, 5)
        for id in ["goals-25", "seasons-5", "return-5"] {
            XCTAssertEqual(try badge(id, in: journey).reached, try date("2019-09-01"), id)
        }
    }

    func testHomeIsTheChosenClubsGroundUntilItsChanged() throws {
        let (userData, _) = try makeApp()
        XCTAssertNil(userData.home, "Doncaster Rovers are only shown because nothing has been chosen")
        userData.setFavouriteClub(Club(id: "everton", name: "Everton"))
        let everton = try XCTUnwrap(stadiums.first { $0.clubID == "everton" })
        XCTAssertEqual(userData.home?.coordinates, everton.coordinates)
        let leeds = HomeTown(name: "Leeds", coordinates: Coordinates(latitude: 53.8, longitude: -1.55))
        userData.profile.homeTown = leeds
        XCTAssertEqual(userData.home, leeds)
        XCTAssertEqual(UserData(stadiums: stadiums, storage: FavouritesStorage(defaults: defaults)).home, leeds, "It's saved")
        userData.profile.homeTown = nil
        XCTAssertEqual(UserData(stadiums: stadiums, storage: FavouritesStorage(defaults: defaults)).home?.coordinates, everton.coordinates)
    }

    func testAnyoneWhoVisitsDoncasterEarnsTheMightyRovers() throws {
        let keepmoat = try ground("Keepmoat Stadium")
        let visits = [Visit(stadiumID: keepmoat.id, date: try date("2024-03-02")), Visit(stadiumID: keepmoat.id, date: try date("2023-08-05"))]
        XCTAssertEqual(try badge("mighty-rovers", in: Journey(visits: visits, stadiums: stadiums, home: nil)).reached, try date("2023-08-05"))
        XCTAssertNotNil(try badge("mighty-rovers", in: Journey(visits: visits, stadiums: [], home: nil)).reached, "Even if its ground leaves the data")
        let elsewhere = try badge("mighty-rovers", in: Journey(visits: [Visit(stadiumID: stadiums[0].id)], stadiums: stadiums, home: nil))
        XCTAssertNil(elsewhere.reached)
        XCTAssertEqual(elsewhere.progress, 0)
    }

    func testEarlierVisitsAreQuietAndNewOnesAreCelebratedOnce() async throws {
        let (userData, log) = try makeApp()
        log.markVisited(stadiumID: stadiums[0].id)
        let first = Achievements(userData: userData, log: log, defaults: defaults)
        XCTAssertNotNil(first.earned["grounds-1"])
        XCTAssertTrue(first.toCelebrate.isEmpty)

        for stadium in stadiums[1..<10] { log.markVisited(stadiumID: stadium.id) }
        try await settle()
        XCTAssertEqual(first.toCelebrate.map(\.id), ["grounds-10"])
        first.finishCelebrating()
        XCTAssertTrue(first.toCelebrate.isEmpty)
        XCTAssertTrue(Achievements(userData: userData, log: log, defaults: defaults).toCelebrate.isEmpty, "Not again at the next launch")
    }

    func testAddingManyGroundsAtOnceKeepsEarlierVisits() async throws {
        let (userData, log) = try makeApp()
        log.markVisited(stadiumID: stadiums[0].id)
        let achievements = Achievements(userData: userData, log: log, defaults: defaults)
        try log.markVisited(stadiumIDs: Set(stadiums[0..<12].map(\.id)))
        try await settle()
        XCTAssertEqual(log.visits.count, 12, "The first ground isn't added twice")
        XCTAssertEqual(userData.favouriteIDs.count, 12)
        XCTAssertTrue(log.visits.allSatisfy { $0.date == nil })
        XCTAssertTrue(achievements.toCelebrate.contains { $0.id == "grounds-10" }, "One message covers them all")
    }

    func testRemovingAMistakeRemovesItsBadge() async throws {
        let (userData, log) = try makeApp()
        let achievements = Achievements(userData: userData, log: log, defaults: defaults)
        log.markVisited(stadiumID: stadiums[0].id)
        try await settle()
        XCTAssertNotNil(achievements.earned["grounds-1"])
        log.deleteAll(stadiumID: stadiums[0].id)
        try await settle()
        XCTAssertNil(achievements.earned["grounds-1"])
        XCTAssertTrue(achievements.toCelebrate.isEmpty)
    }

    func testALeagueBadgeIsKeptWhenTheLeagueOrHomeTownChanges() async throws {
        let (userData, log) = try makeApp()
        userData.profile.homeTown = HomeTown(name: "Plymouth", coordinates: Coordinates(latitude: 50.37, longitude: -4.14))
        let league = stadiums.filter { $0.category == .premierleague }
        for stadium in league { log.markVisited(stadiumID: stadium.id) }
        let achievements = Achievements(userData: userData, log: log, defaults: defaults)
        let earned = try XCTUnwrap(achievements.earned["league-premier"])
        XCTAssertNotNil(achievements.earned["miles-5000"])

        // Next season's ground hasn't been visited, and the new home is much closer.
        var changed = stadiums
        let promoted = try XCTUnwrap(changed.firstIndex { $0.category == .championship })
        changed[promoted].category = .premierleague
        userData.setStadiums(changed)
        userData.profile.homeTown = HomeTown(name: "Birmingham", coordinates: Coordinates(latitude: 52.48, longitude: -1.9))
        try await settle()
        XCTAssertNil(try badge("league-premier", in: achievements.journey).reached)
        XCTAssertEqual(achievements.earned["league-premier"], earned)
        XCTAssertNotNil(achievements.earned["miles-5000"])

        // Removing an unrelated visit later doesn't take it away either.
        log.deleteAll(stadiumID: league[0].id)
        try await settle()
        XCTAssertEqual(achievements.earned["league-premier"], earned)
        XCTAssertEqual(Achievements(userData: userData, log: log, defaults: defaults).earned["league-premier"], earned, "It's saved")
    }
}
