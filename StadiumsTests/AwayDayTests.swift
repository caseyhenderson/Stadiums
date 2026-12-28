import XCTest
@testable import Stadiums

final class AwayDayTests: XCTestCase {
    private let stadiums = StadiumRelease.bundled.stadiums

    private func ground(_ name: String) throws -> Stadium {
        try XCTUnwrap(stadiums.first { $0.name == name })
    }

    func testNearestFirstAndWithinTheLimit() throws {
        let anfield = try ground("Anfield")
        let day = AwayDay(from: StartingPlace(anfield), stadiums: stadiums, visited: [], includesVisited: false)
        XCTAssertFalse(day.isBeyondLimit)
        XCTAssertFalse(day.grounds.contains { $0.id == anfield.id }, "It isn't near itself")
        XCTAssertEqual(day.grounds.first?.stadium.city, "Liverpool")
        XCTAssertEqual(day.grounds.map(\.distance), day.grounds.map(\.distance).sorted())
        XCTAssertTrue(day.grounds.allSatisfy { $0.distance <= AwayDay.limit })
        XCTAssertFalse(day.grounds.contains { $0.stadium.city == "London" })
        // About 29 miles, measured on a map.
        let oldTrafford = try XCTUnwrap(day.grounds.first { $0.stadium.name == "Old Trafford" })
        XCTAssertEqual(oldTrafford.distance.converted(to: .miles).value, 29, accuracy: 3)
    }

    func testVisitedGroundsAreLeftOutUnlessAskedFor() throws {
        let start = StartingPlace(try ground("Anfield"))
        let oldTrafford = try ground("Old Trafford")
        let without = AwayDay(from: start, stadiums: stadiums, visited: [oldTrafford.id], includesVisited: false)
        XCTAssertFalse(without.grounds.contains { $0.id == oldTrafford.id })
        let with = AwayDay(from: start, stadiums: stadiums, visited: [oldTrafford.id], includesVisited: true)
        XCTAssertEqual(with.grounds.count, without.grounds.count + 1)
    }

    func testFarFromEverywhereShowsTheNearestFew() {
        let lerwick = StartingPlace(name: "Lerwick", coordinates: Coordinates(latitude: 60.155, longitude: -1.145))
        let day = AwayDay(from: lerwick, stadiums: stadiums, visited: [], includesVisited: false)
        XCTAssertTrue(day.isBeyondLimit)
        XCTAssertEqual(day.grounds.count, AwayDay.fallback)
        let finished = AwayDay(from: lerwick, stadiums: stadiums, visited: Set(stadiums.map(\.id)), includesVisited: false)
        XCTAssertTrue(finished.grounds.isEmpty)
        XCTAssertFalse(finished.isBeyondLimit)
    }

    func testFindingAPlaceInTheApp() throws {
        let found = StartingPlace.matching("liverpool", in: stadiums)
        XCTAssertEqual(found.first?.name, "Liverpool", "The town comes before its grounds")
        XCTAssertNil(found.first?.stadiumID)
        XCTAssertTrue(found.contains { $0.name == "Anfield" })
        XCTAssertEqual(StartingPlace.matching("st andrews", in: stadiums).first?.stadiumID, stadiums.first { $0.matches("st andrews") }?.id)
        XCTAssertTrue(StartingPlace.matching("  ", in: stadiums).isEmpty)
        XCTAssertTrue(StartingPlace.matching("Lerwick", in: stadiums).isEmpty)
    }
}
