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

    /// Its row also says whether it's visited or on Want to visit.
    private var wembley: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wembley, England National Football Team'")).firstMatch
    }

    func testOpeningAStadiumMarkingItVisitedAndGoingBack() {
        // Always starts with nothing visited.
        app.launchArguments += ["-favouriteStadiumIDs", "<array></array>"]
        app.launch()
        XCTAssertTrue(wembley.waitForExistence(timeout: 10))
        wembley.tap()

        let markVisited = app.buttons["Mark as visited"]
        XCTAssertTrue(markVisited.waitForExistence(timeout: 5))
        XCTAssertTrue(markVisited.isHittable, "It's on the screen without scrolling")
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

    func testAddingToWantToVisitShowsOnThatList() {
        app.launchArguments += ["-favouriteStadiumIDs", "<array></array>", "-wantToVisitStadiumIDs", "<array></array>"]
        app.launch()
        choose("Want to visit")
        XCTAssertTrue(app.staticTexts["Nothing on your list yet"].waitForExistence(timeout: 5))
        choose("Stadiums")

        XCTAssertTrue(wembley.waitForExistence(timeout: 10))
        wembley.tap()
        let add = app.buttons["Add to Want to visit"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        for _ in 0..<5 where !add.isHittable { app.swipeUp() }
        add.tap()
        let remove = app.buttons["Remove from Want to visit"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        choose("Want to visit")
        XCTAssertTrue(wembley.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Anfield, Liverpool"].exists)
        // Leaves nothing on the list on the simulator.
        wembley.tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        for _ in 0..<5 where !remove.isHittable { app.swipeUp() }
        remove.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
    }

    private func choose(_ list: String) {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show'")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        for _ in 0..<5 where !picker.isHittable { app.swipeDown() }
        picker.tap()
        let option = app.buttons[list].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
    }

    func testTappingTheMapOpensMaps() {
        app.launch()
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
