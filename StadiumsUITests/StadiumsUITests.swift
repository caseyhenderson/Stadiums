//
//  StadiumsUITests.swift
//  StadiumsUITests
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// These tests record what the main screens show today.

import XCTest

class StadiumsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testProfileShowsLeagueProgressForSavedFavourites() {
        launch(favourites: [1083, 1076, 1002])
        app.buttons["User Profile"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["2/20 Premier League stadiums"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1/1 International stadiums"].exists)
        XCTAssertTrue(app.staticTexts["0/24 EFL Championship stadiums"].exists)
        XCTAssertTrue(app.staticTexts["Badge for The Journey Begins (1+ Stadiums)."].exists)
        XCTAssertTrue(app.staticTexts["Badge for International Icon! (All International Venues) 🏆."].exists)
    }

    func testFavouritesListShowsOnlySavedFavourites() {
        launch(favourites: [1083])
        openFullList()
        XCTAssertTrue(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)

        app.buttons["Favourites"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)
    }

    func testOpeningAStadiumAndGoingBackTakesOneStepEachWay() {
        launch(favourites: [])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
        XCTAssertTrue(app.buttons["View on Wikipedia"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Merseyside"].exists)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["View on Wikipedia"].exists)
    }

    // MARK: - Helpers

    /// Launch arguments override `UserDefaults` for one run, so nothing saved on the device changes.
    private func launch(favourites ids: [Int]) {
        let items = ids.map { "<integer>\($0)</integer>" }.joined()
        app.launchArguments = ["-favouriteStadiumIDs", "<array>\(items)</array>"]
        app.launch()
    }

    private func openFullList() {
        let link = app.staticTexts["See All"]
        for _ in 0..<12 where !(link.exists && link.isHittable) { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
    }
}
