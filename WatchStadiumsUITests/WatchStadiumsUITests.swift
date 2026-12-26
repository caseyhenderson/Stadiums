import XCTest

final class WatchStadiumsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOpeningAStadiumMarkingItVisitedAndGoingBack() {
        // Launch arguments override `UserDefaults` for one run, so the test always starts with nothing visited.
        app.launchArguments = ["-favouriteStadiumIDs", "<array></array>"]
        app.launch()
        let wembley = app.buttons["Wembley (England National Football Team)"].firstMatch
        XCTAssertTrue(wembley.waitForExistence(timeout: 10))
        wembley.tap()

        let markVisited = app.buttons["Mark as visited"]
        XCTAssertTrue(markVisited.waitForExistence(timeout: 5))
        scroll(to: markVisited)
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

    private func scroll(to element: XCUIElement) {
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
    }
}
