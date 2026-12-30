//
//  StadiumsUITests.swift
//  StadiumsUITests
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// These tests record what the main screens show today.

import XCTest
import CoreLocation

@MainActor
class StadiumsUITests: StadiumsUITestCase {
    func testProfileShowsLeagueProgressForSavedFavourites() {
        launch(favourites: [1083, 1076, 1002])
        app.buttons["Profile"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Premier League, 2 of 20"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["International, 1 of 1"].exists)
        XCTAssertTrue(app.staticTexts["EFL Championship, 0 of 24"].exists)
        XCTAssertTrue(app.buttons["Badge for The Journey Begins, 1 ground"].exists)
        XCTAssertTrue(app.buttons["Badge for International Icon!, Every International ground"].exists)
    }

    func testVisitedListShowsOnlyVisitedStadiums() {
        launch(favourites: [1083])
        openFullList()
        XCTAssertTrue(ground("City Ground").exists)

        list("Visited 1").tap()
        XCTAssertTrue(ground("Anfield").waitForExistence(timeout: 5))
        XCTAssertEqual(ground("Anfield").label, "Anfield, Liverpool, visited")
        XCTAssertFalse(ground("City Ground").exists)
    }

    func testEmptyListsExplainHowToFillThem() {
        launch(favourites: [])
        openFullList()
        list("Visited 0").tap()
        XCTAssertTrue(app.staticTexts["No visits yet"].waitForExistence(timeout: 5))
        list("Want 0").tap()
        XCTAssertTrue(app.staticTexts["Nothing on your list yet"].waitForExistence(timeout: 5))
    }

    func testSortingByCountyShowsTheCounty() {
        launch(favourites: [])
        openFullList()
        XCTAssertTrue(ground("Anfield").exists)
        XCTAssertFalse(ground("Anfield").label.contains("Merseyside"))
        app.buttons["Sort"].firstMatch.tap()
        app.buttons["County"].firstMatch.tap()
        // Dorset comes near the top, so its ground is on the screen.
        let sorted = expectation(for: NSPredicate(format: "label CONTAINS 'Dorset'"), evaluatedWith: ground("Dean Court"))
        wait(for: [sorted], timeout: 5)
    }

    func testSearchNarrowsTheListAndOpensAStadium() {
        launch(favourites: [])
        app.buttons["Search grounds"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Ready to type, without another tap.
        wait(for: [expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)], timeout: 5)
        field.typeText("zzz")
        XCTAssertTrue(app.staticTexts["No Results for “zzz”"].waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "liverpool")
        XCTAssertTrue(ground("Anfield").waitForExistence(timeout: 5))
        XCTAssertFalse(ground("City Ground").exists)
        ground("Anfield").tap()
        XCTAssertTrue(app.images["Photo of Anfield"].waitForExistence(timeout: 5))
    }

    /// On its side, the keyboard leaves room only for the results.
    func testSearchingOnAPhoneOnItsSideShowsAResult() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad has room")
        launch(favourites: [])
        app.buttons["Search grounds"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        field.tap()
        field.typeText("liverpool")
        XCTAssertTrue(ground("Anfield").waitForExistence(timeout: 5))
        XCTAssertTrue(ground("Anfield").isHittable)
        XCTAssertFalse(list("All").exists)
    }

    func testHomeShowsTheStandAndOpensALeague() {
        launch(favourites: [1083, 1076], wantToVisit: [1002])
        XCTAssertTrue(app.images["Your stand: 2 of 93 seats filled, 1 on your list"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2, of 93 grounds"].exists)
        let league = app.buttons["Premier League, 2 of 20"]
        tap(league)
        XCTAssertTrue(ground("Anfield").waitForExistence(timeout: 5))
        XCTAssertTrue(list("All 20").exists, "Only this league")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(league.waitForExistence(timeout: 5))
    }

    /// Nobody's club comes first until they choose one.
    func testYourClubComesFirstInItsLeague() {
        launch(favourites: [], extraArguments: ["-favouriteClubID", "liverpool"])
        openFullList()
        XCTAssertTrue(app.buttons["Anfield, your club, Liverpool"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertLessThan(ground("Anfield").frame.minY, ground("City Ground").frame.minY)
    }

    /// Anything on the map whose spoken name starts with this.
    private func onMap(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    func testMapPinOpensItsCardAndItsStadium() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        XCTAssertTrue(onMap("Home Park, not visited").waitForExistence(timeout: 10))
        tapPlymouthPin()
        let card = app.buttons["Home Park, Plymouth Argyle, Not visited"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(app.maps.firstMatch.frame.maxY, card.frame.minY + 1, "The card would cover some grounds and Apple's Legal link")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))

        tapPlymouthPin()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        XCTAssertTrue(app.images["Photo of Home Park"].waitForExistence(timeout: 5))
        chooseFromMenu("Mark as visited")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(onMap("Home Park, visited").waitForExistence(timeout: 5), "Going back returns to the map")
    }

    func testLoggingAVisitFromTheMap() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        tapPlymouthPin()
        let log = app.buttons["Log a visit to Home Park"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Home Park, Plymouth Argyle, Visited"].firstMatch.waitForExistence(timeout: 5))
    }

    func testMapFilters() {
        launch(favourites: [], wantToVisit: [1083])
        app.buttons["Map"].firstMatch.tap()
        let all = app.buttons["All 93"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        XCTAssertTrue(all.isSelected)
        XCTAssertLessThanOrEqual(all.frame.maxY, app.maps.firstMatch.frame.minY + 1, "The filters would cover some grounds")
        app.buttons["Want to visit 1"].firstMatch.tap()
        XCTAssertTrue(onMap("Anfield, want to visit").waitForExistence(timeout: 5))
        XCTAssertFalse(onMap("Home Park").exists)
        app.buttons["Visited 0"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No grounds to show"].waitForExistence(timeout: 5))
        app.buttons["Show them all"].tap()
        XCTAssertTrue(app.staticTexts["No grounds to show"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(all.isSelected)
    }

    func testMapGroupsAndButtonsZoomIn() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        let groups = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ' grounds around '"))
        XCTAssertTrue(groups.firstMatch.waitForExistence(timeout: 10))
        let first = groups.firstMatch.label
        groups.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)[first].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Zoom out"].firstMatch.exists)
        app.buttons["Zoom out"].firstMatch.tap()
        app.buttons["Zoom in"].firstMatch.tap()
        XCTAssertTrue(app.maps.firstMatch.exists)
    }

    func testOpeningAStadiumAndGoingBackTakesOneStepEachWay() {
        launch(favourites: [])
        openGround("Anfield")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Liverpool, Merseyside'")).firstMatch.exists)
        XCTAssertTrue(app.images["Photo of Anfield"].exists)

        chooseFromMenu("Mark as visited")
        XCTAssertTrue(app.staticTexts["Visited"].waitForExistence(timeout: 5))
        chooseFromMenu("Mark as not visited")
        XCTAssertTrue(app.staticTexts["Visited"].waitForNonExistence(timeout: 5))
        app.buttons["More"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Read on Wikipedia"].firstMatch.waitForExistence(timeout: 5))
        // Tapping elsewhere closes the menu.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(app.buttons["Read on Wikipedia"].firstMatch.waitForNonExistence(timeout: 5))

        app.buttons["Share this ground"].firstMatch.tap()
        let shareSheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 10))
        // It opens at the top, near its button. Tapping below closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(ground("Anfield").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Log a visit"].exists)
    }

    func testStadiumMovesFromWantToVisitToVisited() {
        let anfield = ground("Anfield")
        launch(favourites: [])
        openFullList()
        tap(anfield)
        XCTAssertTrue(app.buttons["Add to Want to visit"].waitForExistence(timeout: 5))
        app.buttons["Add to Want to visit"].tap()
        XCTAssertTrue(app.buttons["Remove from Want to visit"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        list("Want 1").tap()
        XCTAssertTrue(ground("City Ground").waitForNonExistence(timeout: 5))
        XCTAssertEqual(anfield.label, "Anfield, Liverpool, want to visit")

        anfield.tap()
        chooseFromMenu("Mark as visited")
        XCTAssertTrue(app.staticTexts["Visited"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to Want to visit"].exists, "Visiting takes it off the list, but it can go back on")
        sleep(2)
        XCTAssertTrue(app.buttons["Log a visit"].exists, "Leaving the list must not close the stadium")
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(list("Want 0").waitForExistence(timeout: 5))
        XCTAssertTrue(anfield.waitForNonExistence(timeout: 5))
        list("Visited 1").tap()
        XCTAssertTrue(anfield.waitForExistence(timeout: 5))
    }

    func testLoggingEditingAndDeletingAVisit() {
        launch(favourites: [], wantToVisit: [1083])
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        // Filled in from the ground.
        XCTAssertTrue(app.textFields["Home team"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Home team"].value as? String, "Liverpool")
        type("York City", into: "Away team")
        type("2", into: "Home score")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "One score isn't enough")
        type("1", into: "Away score")
        app.buttons["Save"].tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Liverpool 2–1 York City'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Visited"].exists)
        XCTAssertTrue(app.buttons["Add to Want to visit"].exists, "Logging a visit takes it off the list")

        tap(row)
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        app.buttons["Edit"].tap()
        type("Great pie", into: "Note")
        app.buttons["Save"].tap()
        // Read together with its label: "Note, Great pie".
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Great pie'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        // Unmarking would lose the details, so it asks first.
        chooseFromMenu("Mark as not visited")
        XCTAssertTrue(app.buttons["Delete visits"].waitForExistence(timeout: 5))
        // Tapping elsewhere closes the question.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Delete visits"].waitForNonExistence(timeout: 5))

        tap(row)
        XCTAssertTrue(app.buttons["Delete visit"].waitForExistence(timeout: 5))
        app.buttons["Delete visit"].tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Visited"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(row.exists)
    }

    private func findPastVisits(photos: String, favourites: [Int] = [], isOnMac: Bool = false) {
        launch(favourites: favourites, photos: photos, isOnMac: isOnMac)
        app.buttons["Journal"].firstMatch.tap()
        tap(app.buttons["Find past visits"])
    }

    private func pastVisit(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testFindingAndAddingPastVisits() {
        findPastVisits(photos: "all")
        let anfield = pastVisit("12 March 2022"), deanCourt = pastVisit("1 April 2023")
        XCTAssertTrue(anfield.waitForExistence(timeout: 10))
        XCTAssertTrue(anfield.label.contains("Anfield") && anfield.label.contains("3 photos"), anfield.label)
        XCTAssertFalse(app.buttons["Add visits"].isEnabled, "Nothing is chosen for them")
        XCTAssertFalse(app.buttons["Choose more photos"].exists)

        deanCourt.swipeLeft()
        tap(app.buttons["Not a visit"])
        XCTAssertTrue(deanCourt.waitForNonExistence(timeout: 5))
        anfield.tap()
        XCTAssertTrue(anfield.isSelected)
        reveal(app.staticTexts["You've taken photos near these grounds on many days, so some may not be visits."])
        app.buttons["Add visits"].tap()

        XCTAssertTrue(pastVisit("12 March 2022").waitForExistence(timeout: 5), "It's in the journal")
        XCTAssertFalse(pastVisit("1 April 2023").exists)
        tap(app.buttons["Find past visits"])
        XCTAssertTrue(pastVisit("June 2021").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS '3 photos'")).firstMatch.exists, "Already logged")
        XCTAssertFalse(pastVisit("1 April 2023").exists, "Still hidden")
        app.buttons["Cancel"].tap()
    }

    /// The made-up photos include the day Bournemouth beat Fulham.
    func testFillingInTheMatchFromTheResults() {
        openAPastVisitToDeanCourt()
        reveal(app.buttons["Yes, fill it in"])
        XCTAssertTrue(app.descendants(matching: .any)["AFC Bournemouth 2–1 Fulham, 15:00, Premier League"].firstMatch.exists)
        tap(app.buttons["No, it was something else"])
        XCTAssertTrue(app.staticTexts["Was it this one?"].waitForNonExistence(timeout: 5))
        reveal(app.textFields["Away team"])
        XCTAssertEqual(app.textFields["Away team"].value as? String, "Any team", "Nothing is filled in")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForNonExistence(timeout: 5))

        tap(app.buttons["Edit"].firstMatch)
        reveal(app.buttons["Yes, fill it in"])
        app.buttons["Yes, fill it in"].tap()
        let filledIn = app.descendants(matching: .any)["Filled in from the results, 15:00, Premier League"].firstMatch
        XCTAssertTrue(filledIn.waitForExistence(timeout: 5))
        reveal(app.textFields["Away team"])
        XCTAssertEqual(app.textFields["Away team"].value as? String, "Fulham")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'AFC Bournemouth 2–1 Fulham'")).firstMatch
            .waitForExistence(timeout: 5))
    }

    /// A long press opens the same menu as a right-click.
    func testHidingAPastVisitWithoutSwiping() {
        findPastVisits(photos: "all", isOnMac: true)
        let deanCourt = pastVisit("1 April 2023")
        XCTAssertTrue(deanCourt.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Choose the days you visited. Right-click any that weren't visits to hide them."].exists)
        deanCourt.press(forDuration: 1.5)
        tap(app.buttons["Not a visit"])
        XCTAssertTrue(deanCourt.waitForNonExistence(timeout: 5))
        XCTAssertTrue(pastVisit("12 March 2022").exists)
    }

    func testFindingPastVisitsWithSomePhotos() {
        findPastVisits(photos: "some")
        XCTAssertTrue(app.buttons["Choose more photos"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Only the photos you've chosen to share were searched."].exists)
        XCTAssertTrue(pastVisit("12 March 2022").exists)
    }

    func testFindingPastVisitsWithoutPhotos() {
        findPastVisits(photos: "refused")
        XCTAssertTrue(app.staticTexts["Stadiums can't see your photos"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        app.terminate()
        findPastVisits(photos: "none", favourites: [1083])
        XCTAssertTrue(app.staticTexts["No past visits found"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add visits"].exists)
    }

    func testFillingInTheFormWithAppleIntelligence() {
        launch(favourites: [], reader: "pretend")
        checkFillingIn(expectedPerson: "Pretend")
    }

    func testFillingInTheFormWithoutAppleIntelligence() {
        launch(favourites: [])
        checkFillingIn(expectedPerson: "Dad")
        openSettings()
        XCTAssertTrue(arrivalAlerts.waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches.matching(appleIntelligence).count, 0, "There's nothing to choose without it")
    }

    func testTurningAppleIntelligenceOff() {
        launch(favourites: [], reader: "pretend")
        openSettings()
        let toggle = app.switches.matching(appleIntelligence).firstMatch
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "1", "On unless someone turns it off")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Stadiums"].firstMatch.tap()
        checkFillingIn(expectedPerson: "Dad")
    }

    /// The simulator's sample photos have no match on them.
    func testAPictureThatIsNotATicketChangesNothing() {
        launch(favourites: [])
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        tap(app.buttons["Read a photo of a ticket"])
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.tap()
        XCTAssertTrue(app.staticTexts["No match was found on that picture. You can use the fields below."].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Remove photo 1"].exists, "The picture isn't added to the visit")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Log a visit"].waitForExistence(timeout: 5), "Nothing changed, so there's nothing to discard")
    }

    private let appleIntelligence = NSPredicate(format: "label BEGINSWITH 'Use Apple Intelligence'")

    /// "Pretend" comes only from the pretend model, and "Dad" only from the app's own rules.
    private func checkFillingIn(expectedPerson: String) {
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        let description = app.descendants(matching: .any)["description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        XCTAssertEqual(description.label, "Describe your day")
        XCTAssertFalse(app.buttons["Fill in the form"].isEnabled)
        description.tap()
        description.typeText("Beat Everton 2-1 with Dad, no need to pretend")
        waitForKeyboardToSettle()
        app.buttons["Fill in the form"].tap()
        XCTAssertTrue(app.staticTexts["The marked fields are filled in. Check them before you save."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Away team"].value as? String, "Everton")
        reveal(app.textFields["Who you went with"])
        XCTAssertEqual((app.textFields["Who you went with"].value as? String)?.capitalized, expectedPerson)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Liverpool 2–1 Everton'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testJournalShowsSearchesFiltersAndOpensVisits() {
        launch(favourites: [])
        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No visits yet"].waitForExistence(timeout: 5))
        app.terminate()

        launch(favourites: [1002, 1083])
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        type("York City", into: "Away team")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))

        app.buttons["Journal"].firstMatch.tap()
        let logged = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Liverpool v York City'")).firstMatch
        let wembley = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wembley'")).firstMatch
        XCTAssertTrue(logged.waitForExistence(timeout: 5))
        XCTAssertTrue(wembley.exists)

        app.buttons["Filter by team"].firstMatch.tap()
        app.buttons["York City"].firstMatch.tap()
        XCTAssertTrue(wembley.waitForNonExistence(timeout: 5))
        XCTAssertTrue(logged.exists)
        app.buttons["Filter by team"].firstMatch.tap()
        app.buttons["All teams"].firstMatch.tap()
        XCTAssertTrue(wembley.waitForExistence(timeout: 5))

        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        field.tap()
        field.typeText("york")
        XCTAssertTrue(wembley.waitForNonExistence(timeout: 5))
        logged.tap()
        // The visit leads to its stadium.
        let stadium = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Anfield'")).firstMatch
        XCTAssertTrue(app.buttons["Delete visit"].waitForExistence(timeout: 5))
        stadium.tap()
        XCTAssertTrue(app.images["Photo of Anfield"].waitForExistence(timeout: 5))
    }

    /// Uses the sample photos that come with the simulator.
    func testAddingAPhotoToAVisit() {
        launch(favourites: [])
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        tap(app.buttons["Add photos"])
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.tap()
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove photo 1"].waitForExistence(timeout: 15))
        app.buttons["Save"].tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '202'")).firstMatch
        tap(row)
        let thumbnail = app.buttons["Photo 1 of 1"]
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 5))
        thumbnail.tap()
        XCTAssertTrue(app.images["Photo 1 of 1"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Delete visit"].waitForExistence(timeout: 5))
    }

    func testAddingDetailsToAOneTapVisitAndCancelling() {
        launch(favourites: [1083])
        openGround("Anfield")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Date unknown'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        tap(row)
        type("Dad", into: "Who you went with")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Add details"))
    }

    /// This never reaches a real iCloud account.
    func testTurningOnICloudFromTheJournalAndOffInSettings() {
        launch(favourites: [1083], asksAboutICloud: true)
        app.buttons["Journal"].firstMatch.tap()
        let question = app.staticTexts["Keep your visits on all your devices?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.buttons["Turn on"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "It's only asked once")

        openSettings()
        let toggle = app.switches["Sync visits with iCloud"].firstMatch
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "1")
        let signIn = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sign in to iCloud'")).firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Delete from iCloud"].exists, "There's nothing there to delete")
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your visits are only on this device."].waitForExistence(timeout: 5))
    }

    /// Two of these are always in view when searching, whatever the size of the device.
    private func tick(_ names: [String]) {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        for name in names {
            search.tap()
            search.typeText(name)
            waitForKeyboardToSettle()
            XCTAssertTrue(ground(name).waitForExistence(timeout: 5))
            ground(name).tap()
            XCTAssertTrue(ground(name).isSelected)
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count))
        }
    }

    func testTheWelcomeFillsTheStand() {
        launch(favourites: [], isNew: true)
        XCTAssertTrue(app.navigationBars["Welcome to Stadiums"].waitForExistence(timeout: 10))
        let next = app.buttons["I don't have a club"]
        XCTAssertTrue(next.exists)
        next.tap()
        XCTAssertTrue(app.buttons["None yet"].waitForExistence(timeout: 5))
        tick(["Anfield", "Old Trafford"])
        let add = app.buttons["Add 2 grounds"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        tapOnceStill(add)
        XCTAssertTrue(app.staticTexts["This is your stand"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["Your stand: 2 of 93 seats filled, 0 on your list"].waitForExistence(timeout: 5))
        app.buttons["Start exploring"].tap()
        XCTAssertTrue(app.staticTexts["2, of 93 grounds"].waitForExistence(timeout: 5))
    }

    func testTheWelcomeCanBeSkipped() {
        launch(favourites: [], isNew: true)
        XCTAssertTrue(app.navigationBars["Welcome to Stadiums"].waitForExistence(timeout: 10))
        app.buttons["Skip"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Welcome to Stadiums"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0, of 93 grounds"].exists)
    }

    func testAddingPastVisitsAllAtOnce() {
        launch(favourites: [1002])
        app.buttons["Journal"].firstMatch.tap()
        openSettings()
        tap(app.buttons["Add past visits"].firstMatch)
        XCTAssertTrue(app.buttons["Choose some grounds"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Choose some grounds"].isEnabled)
        XCTAssertFalse(ground("Wembley").isEnabled, "Already visited")
        tick(["Anfield"])
        tapOnceStill(app.buttons["Add 1 ground"])
        XCTAssertTrue(app.buttons["Add 1 ground"].waitForNonExistence(timeout: 5))
        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Anfield'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testSettingsAreSavedAsTheyChange() {
        launch(favourites: [1083])
        openSettings()
        let name = app.textFields["Your name"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        // Tap the end of the field, so deleting clears all of the old name.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Hopper\n")
        chooseClub("Everton")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Distances in'")).firstMatch)
        tap(app.buttons["Kilometres"].firstMatch)
        // Set in kilometres, but the app still works in miles.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label MATCHES 'Grounds nearby, 80 kilomet(re|er)s'")).firstMatch.waitForExistence(timeout: 5))
        let roomier = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Roomier text'")).firstMatch
        flip(roomier)
        XCTAssertEqual(roomier.value as? String, "1")

        launch(favourites: [1083], extraArguments: [])
        app.buttons["Profile"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Hopper"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Favourite club: Everton"].exists)
        openSettings()
        flip(roomier)
        XCTAssertEqual(roomier.value as? String, "0")
        // Changing only the club must still update the profile.
        chooseClub("Fulham")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Favourite club: Fulham"].waitForExistence(timeout: 5))
    }

    func testAboutPrivacyAndCredits() {
        launch(favourites: [])
        openSettings()
        tap(app.buttons["About Stadiums"].firstMatch)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES 'Version [0-9.]+ .[0-9]+.'")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons["Privacy"].firstMatch)
        XCTAssertTrue(app.staticTexts["There's no account, no adverts and no tracking."].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons["Photo and data credits"].firstMatch)
        reveal(app.links["Original photo of Anfield"].exists ? app.links["Original photo of Anfield"] : app.buttons["Original photo of Anfield"])
    }

    /// Turns notifications on, travels to Anfield with the app closed and logs the visit from the alert. Then opens
    /// Anfield from the reply, and turns notifications off again.
    func testArrivingAtAStadiumSendsAnAlertThatLogsTheVisit() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.resetAuthorizationStatus(for: .location)
        travel(to: CLLocationCoordinate2D(latitude: 53.36, longitude: -2.90)) // About 9 km from Anfield
        launch(favourites: [], wantToVisit: [1083])
        openSettings()
        XCTAssertTrue(app.staticTexts["Alerts are off."].waitForExistence(timeout: 5))

        flip(arrivalAlerts)
        // iOS asks about notifications only the first time.
        let allowNotifications = springboard.buttons["Allow"]
        if allowNotifications.waitForExistence(timeout: 5) { allowNotifications.tap() }
        let allowLocation = springboard.buttons["Allow While Using App"]
        XCTAssertTrue(allowLocation.waitForExistence(timeout: 10))
        XCTAssertTrue(springboard.staticTexts["Stadiums uses your location to alert you when you're near a football stadium you want to visit."].exists)
        allowLocation.tap()
        XCTAssertTrue(app.staticTexts["Alerts are on."].waitForExistence(timeout: 10))
        sleep(5) // Time to get the location and set up the alerts

        XCUIDevice.shared.press(.home)
        travel(to: CLLocationCoordinate2D(latitude: 53.4308, longitude: -2.9608))
        let alert = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "near Anfield")).firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 90))
        alert.press(forDuration: 1.5)
        let logVisit = springboard.buttons["Log Visit"]
        XCTAssertTrue(logVisit.waitForExistence(timeout: 5))
        logVisit.tap()
        let reply = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Visit to Anfield logged")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 10))
        reply.tap()
        XCTAssertTrue(app.staticTexts["Anfield"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Anfield'")).firstMatch.waitForExistence(timeout: 5))
        // The banner would cover the screen. Settings is still open in its tab.
        XCTAssertTrue(reply.waitForNonExistence(timeout: 20))
        app.buttons["Profile"].firstMatch.tap()
        flip(arrivalAlerts)
        XCTAssertTrue(app.staticTexts["Alerts are off."].waitForExistence(timeout: 5))
    }

    func testAMacDoesNotOfferArrivalAlerts() {
        launch(favourites: [], isOnMac: true)
        openSettings()
        XCTAssertTrue(app.textFields["Your name"].firstMatch.waitForExistence(timeout: 5))
        reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Grounds nearby'")).firstMatch)
        XCTAssertFalse(arrivalAlerts.exists)
    }

    /// The map must never take a swipe meant for the page.
    func testStadiumPageScrollsInLandscape() {
        launch(favourites: [1083])
        openGround("Anfield")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["Log a visit"].isHittable, "The main button shows without scrolling")
        tap(app.buttons["Grounds nearby"])
        XCTAssertTrue(app.staticTexts["Within 50 miles of Anfield"].waitForExistence(timeout: 5))
    }

    func testPlanningAnAwayDay() {
        launch(favourites: [])
        openGround("Anfield")
        tap(app.buttons["Grounds nearby"])
        XCTAssertTrue(app.staticTexts["Within 50 miles of Anfield"].waitForExistence(timeout: 5))
        let add = app.buttons["Add Old Trafford to Want to visit"]
        reveal(add)
        add.tap()
        XCTAssertTrue(app.buttons["Remove Old Trafford from Want to visit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Directions to Old Trafford"].exists)

        app.buttons["Map"].firstMatch.tap()
        tap(app.buttons["Plan a trip"])
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Plymouth")
        // The town, which comes before its ground.
        app.buttons.matching(NSPredicate(format: "label == 'Plymouth, 1 ground'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Within 50 miles of Plymouth"].waitForExistence(timeout: 5))

        openSettings()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Grounds nearby'")).firstMatch)
        tap(app.buttons["100 miles"].firstMatch)
        app.buttons["Map"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Within 100 miles of Plymouth"].waitForExistence(timeout: 5))
    }

    /// Marks a tenth ground, opens its badge from the message, then sets a home town to count miles.
    func testEarningABadgeAndSettingAHomeTown() {
        launch(favourites: [1002, 1076, 1003, 1060, 1005, 1006, 1008, 1009, 1010])
        openGround("Anfield")
        chooseFromMenu("Mark as visited")
        let message = app.buttons["New badge: Home and Away"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.tap()
        XCTAssertTrue(app.staticTexts["Home and Away"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Share badge"].waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
        app.navigationBars.buttons.firstMatch.tap()

        tap(app.buttons["Settings"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Home town'")).firstMatch)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Plymouth")
        waitForKeyboardToSettle()
        app.buttons.matching(NSPredicate(format: "label == 'Plymouth, 1 ground'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Use my club's ground instead"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All badges'")).firstMatch)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'straight line from Plymouth'")).firstMatch.waitForExistence(timeout: 5))
        tap(app.buttons["Follow You Anywhere, 1,000 miles"])
        XCTAssertTrue(app.staticTexts["Follow You Anywhere"].waitForExistence(timeout: 5))
    }

    func testSeasonRecap() {
        launch(favourites: [1002])
        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wembley'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Season recap"].exists, "Its only visit has no date")

        app.buttons["Stadiums"].firstMatch.tap()
        openGround("Anfield")
        tap(app.buttons["Log a visit"])
        type("York City", into: "Away team")
        type("4", into: "Home score")
        type("1", into: "Away score")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))

        app.buttons["Journal"].firstMatch.tap()
        tap(app.buttons["Season recap"])
        // Each number is read together with its label.
        let win = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Liverpool 4–1 York City'")).firstMatch
        XCTAssertTrue(win.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 visit has no date, so it isn't in any season."].exists)
        reveal(app.buttons["Share picture"])
    }

    // MARK: - Helpers

    private func travel(to place: CLLocationCoordinate2D) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: place.latitude, longitude: place.longitude))
    }

    private func chooseClub(_ name: String) {
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My club'")).firstMatch)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(name)
        waitForKeyboardToSettle()
        let club = app.buttons[name].firstMatch
        club.tap()
        XCTAssertTrue(club.isSelected)
        // While searching, the first button in the bar can close the search instead of going back.
        for _ in 0..<2 where !app.navigationBars["Settings"].exists {
            app.navigationBars.buttons.firstMatch.tap()
            _ = app.navigationBars["Settings"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(app.navigationBars["Settings"].exists)
    }

    /// The label is part of the switch, so this taps the control at its right-hand end.
    private func flip(_ toggle: XCUIElement) {
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private var arrivalAlerts: XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH 'When I arrive at a ground'")).firstMatch
    }
}
