import XCTest

@MainActor
final class WatchStadiumsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        // Launch arguments override `UserDefaults` for one run. Stadiums were checked today, so the tests never use
        // the real database.
        app.launchArguments = ["-stadiumsLastChecked", "<date>\(Date.now.formatted(.iso8601))</date>"]
    }

    func testOpeningAStadiumMarkingItVisitedAndGoingBack() {
        // Always starts with nothing visited.
        app.launchArguments += ["-favouriteStadiumIDs", "<array></array>"]
        app.launch()
        let wembley = app.buttons["Wembley (England National Football Team)"].firstMatch
        XCTAssertTrue(wembley.waitForExistence(timeout: 10))
        wembley.tap()

        let markVisited = app.buttons["Mark as visited"]
        XCTAssertTrue(markVisited.waitForExistence(timeout: 5))
        markVisited.tap()
        let markNotVisited = app.buttons["Mark as not visited"]
        XCTAssertTrue(markNotVisited.waitForExistence(timeout: 5))
        // Leaves nothing visited on the simulator.
        markNotVisited.tap()
        XCTAssertTrue(markVisited.waitForExistence(timeout: 5))

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(wembley.waitForExistence(timeout: 5))
        XCTAssertTrue(markVisited.waitForNonExistence(timeout: 5))
    }

    func testTappingTheMapOpensMaps() {
        app.launch()
        let wembley = app.buttons["Wembley (England National Football Team)"]
        XCTAssertTrue(wembley.waitForExistence(timeout: 10))
        wembley.tap()

        let map = app.buttons["Open Wembley in Maps"]
        for _ in 0..<5 where !map.isHittable { app.swipeUp() }
        XCTAssertTrue(map.isHittable)
        map.tap()
        let mapsOpened = expectation(for: NSPredicate { app, _ in
            (app as? XCUIApplication)?.state != .runningForeground
        }, evaluatedWith: app)
        wait(for: [mapsOpened], timeout: 10)
    }
}
