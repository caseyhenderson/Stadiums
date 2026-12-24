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
        launch(favourites: [("Anfield", "Premier League"), ("Villa Park", "Premier League"), ("Wembley", "International")])
        app.buttons["User Profile"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["2/20 Premier League stadiums"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1/1 International stadiums"].exists)
        XCTAssertTrue(app.staticTexts["0/24 EFL Championship stadiums"].exists)
        XCTAssertTrue(app.staticTexts["Badge for The Journey Begins (1+ Stadiums)."].exists)
        XCTAssertTrue(app.staticTexts["Badge for International Icon! (All International Venues) 🏆."].exists)
    }

    func testFavouritesListShowsOnlySavedFavourites() {
        launch(favourites: [("Anfield", "Premier League")])
        openFullList()
        XCTAssertTrue(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)

        app.buttons["Favourites"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Test F.C.)"].waitForExistence(timeout: 5))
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
    private func launch(favourites: [(name: String, league: String)]) {
        let records: [[String: Any]] = favourites.enumerated().map { index, favourite in
            ["id": index, "name": favourite.name, "imageName": "anfield", "county": "Test", "club": "Test F.C.",
             "coordinates": ["latitude": 53.4, "longitude": -2.9], "category": favourite.league,
             "isFavorite": false, "favourite": false, "isFeatured": false,
             "wikiLink": "https://en.wikipedia.org/wiki/Anfield", "credit": "Test"]
        }
        let data = try! JSONSerialization.data(withJSONObject: records)
        let hex = data.map { String(format: "%02x", $0) }.joined()
        app.launchArguments = ["-favourites", "<\(hex)>"]
        app.launch()
    }

    private func openFullList() {
        let link = app.staticTexts["See All"]
        for _ in 0..<12 where !(link.exists && link.isHittable) { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
    }
}
