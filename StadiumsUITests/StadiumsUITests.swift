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
class StadiumsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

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
        XCTAssertTrue(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)

        app.buttons["Visited"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)
    }

    func testEmptyListsExplainHowToFillThem() {
        launch(favourites: [])
        openFullList()
        app.buttons["Visited"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No visits yet"].waitForExistence(timeout: 5))
        app.buttons["Want to visit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing on your list yet"].waitForExistence(timeout: 5))
    }

    func testSortingByCountyShowsTheCounty() {
        launch(favourites: [])
        openFullList()
        XCTAssertFalse(app.staticTexts["Dorset"].exists)
        app.buttons["County"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Dorset"].waitForExistence(timeout: 5))
    }

    func testSearchNarrowsTheListAndOpensAStadium() {
        launch(favourites: [])
        openFullList()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("zzz")
        XCTAssertTrue(app.staticTexts["No Results for “zzz”"].waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "liverpool")
        let anfield = app.staticTexts["Anfield (Liverpool F.C.)"]
        XCTAssertTrue(anfield.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["City Ground (Nottingham Forest F.C.)"].exists)
        anfield.tap()
        XCTAssertTrue(app.images["Photo of Anfield"].waitForExistence(timeout: 5))
    }

    func testFeaturedPhotoOpensItsStadium() {
        launch(favourites: [])
        app.buttons["Featured stadium: Racecourse Ground"].tap()
        XCTAssertTrue(app.images["Photo of Racecourse Ground"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Featured stadium: Racecourse Ground"].waitForExistence(timeout: 5))
    }

    func testMapPinOpensItsStadium() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        // Plymouth, as no other pin is close enough to hide it.
        let pin = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Home Park'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        pin.tap()
        let open = app.buttons["Open Home Park"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertTrue(app.images["Photo of Home Park"].waitForExistence(timeout: 5))
        app.buttons["Mark as visited"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "Going back returns to the map")
        XCTAssertEqual(pin.label, "Home Park, visited")
    }

    func testMapFilterAndKey() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Visited 0"].waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(app.maps.firstMatch.frame.maxY, app.staticTexts["Visited 0"].frame.minY,
                                 "The key would cover some grounds and Apple's Legal link")
        let filter = app.buttons["Filter the map"]
        filter.tap()
        app.buttons["EFL League Two"].tap()
        XCTAssertTrue(app.staticTexts["Not visited 24"].waitForExistence(timeout: 5), "The key follows the league")
        filter.tap()
        app.buttons["Visited"].tap()
        XCTAssertTrue(app.staticTexts["No stadiums to show"].waitForExistence(timeout: 5))
        XCTAssertEqual(filter.value as? String, "EFL League Two, visited")
        app.buttons["Clear filter"].tap()
        XCTAssertTrue(app.staticTexts["No stadiums to show"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(filter.value as? String, "All leagues")
    }

    func testMapGroupZoomsIn() {
        launch(favourites: [])
        app.buttons["Map"].firstMatch.tap()
        let groups = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'stadiums, 0 visited'"))
        XCTAssertTrue(groups.firstMatch.waitForExistence(timeout: 10))
        let label = groups.firstMatch.label
        groups.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)[label].waitForNonExistence(timeout: 5))
    }

    func testOpeningAStadiumAndGoingBackTakesOneStepEachWay() {
        launch(favourites: [])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
        XCTAssertTrue(app.links["View on Wikipedia"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Merseyside"].exists)
        XCTAssertTrue(app.images["Photo of Anfield"].exists)

        app.buttons["Mark as visited"].tap()
        XCTAssertTrue(app.buttons["Mark as not visited"].waitForExistence(timeout: 5))
        app.buttons["Mark as not visited"].tap()
        XCTAssertTrue(app.buttons["Mark as visited"].waitForExistence(timeout: 5))

        app.buttons["Share"].tap()
        let shareSheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 10))
        // Tapping above the sheet closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.links["View on Wikipedia"].exists)
    }

    func testStadiumMovesFromWantToVisitToVisited() {
        let anfield = app.staticTexts["Anfield (Liverpool F.C.)"]
        launch(favourites: [])
        openFullList()
        anfield.tap()
        XCTAssertTrue(app.buttons["Add to Want to visit"].waitForExistence(timeout: 5))
        app.buttons["Add to Want to visit"].tap()
        XCTAssertTrue(app.buttons["Remove from Want to visit"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Want to visit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["City Ground (Nottingham Forest F.C.)"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(anfield.exists)

        anfield.tap()
        XCTAssertTrue(app.buttons["Mark as visited"].waitForExistence(timeout: 5))
        app.buttons["Mark as visited"].tap()
        XCTAssertTrue(app.buttons["Mark as not visited"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to Want to visit"].exists, "Visiting takes it off the list, but it can go back on")
        sleep(2)
        XCTAssertTrue(app.links["View on Wikipedia"].exists, "Leaving the list must not close the stadium")
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["Want to visit"].waitForExistence(timeout: 5))
        XCTAssertTrue(anfield.waitForNonExistence(timeout: 5))
        app.buttons["Visited"].firstMatch.tap()
        XCTAssertTrue(anfield.waitForExistence(timeout: 5))
    }

    func testLoggingEditingAndDeletingAVisit() {
        launch(favourites: [], wantToVisit: [1083])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
        XCTAssertTrue(app.buttons["Mark as not visited"].exists)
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
        tap(app.buttons["Mark as not visited"])
        XCTAssertTrue(app.buttons["Delete visits"].waitForExistence(timeout: 5))
        // Tapping elsewhere closes the question.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Delete visits"].waitForNonExistence(timeout: 5))

        tap(row)
        XCTAssertTrue(app.buttons["Delete visit"].waitForExistence(timeout: 5))
        app.buttons["Delete visit"].tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Mark as visited"].waitForExistence(timeout: 5))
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
        app.buttons["Profile"].firstMatch.tap()
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.switches["Enable Notifications"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches.matching(appleIntelligence).count, 0, "There's nothing to choose without it")
    }

    func testTurningAppleIntelligenceOff() {
        launch(favourites: [], reader: "pretend")
        app.buttons["Profile"].firstMatch.tap()
        app.buttons["Edit"].firstMatch.tap()
        let toggle = app.switches.matching(appleIntelligence).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1", "On unless someone turns it off")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Stadiums"].firstMatch.tap()
        checkFillingIn(expectedPerson: "Dad")
    }

    /// The simulator's sample photos have no match on them.
    func testAPictureThatIsNotATicketChangesNothing() {
        launch(favourites: [])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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
    func testTurningOnICloudFromTheJournalAndOffInTheProfile() {
        launch(favourites: [1083], asksAboutICloud: true)
        app.buttons["Journal"].firstMatch.tap()
        let question = app.staticTexts["Keep your visits on all your devices?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.buttons["Turn on"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "It's only asked once")

        app.buttons["Profile"].firstMatch.tap()
        let toggle = app.switches["Sync visits with iCloud"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
        let signIn = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sign in to iCloud'")).firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Delete from iCloud"].exists, "There's nothing there to delete")
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your visits are only on this device."].waitForExistence(timeout: 5))
    }

    func testProfileEditsAreSavedByDoneAndDroppedByCancel() {
        launch(favourites: [])
        app.buttons["Profile"].firstMatch.tap()

        editProfile(name: "Hopper", club: "Everton", finishWith: "Done")
        XCTAssertTrue(app.staticTexts["Favourite club: Everton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Hopper"].exists)

        editProfile(name: "Someone", club: "Fulham", finishWith: "Cancel")
        XCTAssertTrue(app.staticTexts["Favourite club: Everton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Hopper"].exists)

        // There's no way back while editing except Cancel or Done.
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.buttons.count, 2)
        app.buttons["Cancel"].tap()

        launch(favourites: [])
        app.buttons["Profile"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Hopper"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Favourite club: Everton"].exists)

        // Changing only the club must still update the profile.
        editProfile(name: "Hopper", club: "Fulham", finishWith: "Done")
        XCTAssertTrue(app.staticTexts["Favourite club: Fulham"].waitForExistence(timeout: 5))
    }

    /// Turns notifications on, travels to Anfield with the app closed and logs the visit from the alert. Then opens
    /// Anfield from the reply, and turns notifications off again.
    func testArrivingAtAStadiumSendsAnAlertThatLogsTheVisit() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.resetAuthorizationStatus(for: .location)
        travel(to: CLLocationCoordinate2D(latitude: 53.36, longitude: -2.90)) // About 9 km from Anfield
        launch(favourites: [], wantToVisit: [1083])
        app.buttons["Profile"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Notifications: Off"].waitForExistence(timeout: 5))

        toggleNotifications()
        // iOS asks about notifications only the first time.
        let allowNotifications = springboard.buttons["Allow"]
        if allowNotifications.waitForExistence(timeout: 5) { allowNotifications.tap() }
        let allowLocation = springboard.buttons["Allow While Using App"]
        XCTAssertTrue(allowLocation.waitForExistence(timeout: 10))
        XCTAssertTrue(springboard.staticTexts["Stadiums uses your location to alert you when you're near a football stadium you want to visit."].exists)
        allowLocation.tap()
        XCTAssertTrue(app.staticTexts["Notifications: On"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Add stadiums you want to visit"].exists)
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
        // The banner would cover the Edit button.
        XCTAssertTrue(reply.waitForNonExistence(timeout: 20))
        app.buttons["Profile"].firstMatch.tap()
        toggleNotifications()
        XCTAssertTrue(app.staticTexts["Notifications: Off"].waitForExistence(timeout: 5))
    }

    func testAMacDoesNotOfferArrivalAlerts() {
        launch(favourites: [], isOnMac: true)
        app.buttons["Profile"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Favourite club'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Notifications: Off"].exists)
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["Enable Notifications"].exists)
        app.buttons["Cancel"].firstMatch.tap()
    }

    /// The map takes swipes itself, so it must leave room to scroll the page.
    func testStadiumPageScrollsInLandscape() {
        launch(favourites: [])
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let featured = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Featured stadium'")).firstMatch
        XCTAssertTrue(featured.waitForExistence(timeout: 5))
        featured.tap()
        tap(app.buttons["Log a visit"])
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
    }

    func testPlanningAnAwayDay() {
        launch(favourites: [])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
        tap(app.buttons["Grounds nearby"])
        XCTAssertTrue(app.staticTexts["Within 50 miles of Anfield"].waitForExistence(timeout: 5))
        let add = app.buttons["Add Old Trafford to Want to visit"]
        reveal(add)
        add.tap()
        XCTAssertTrue(app.buttons["Remove Old Trafford from Want to visit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Directions to Old Trafford"].exists)

        app.buttons["Map"].firstMatch.tap()
        tap(app.buttons["Plan an away day"])
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Plymouth")
        // The town, which comes before its ground.
        app.buttons.matching(NSPredicate(format: "label == 'Plymouth, 1 ground'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Within 50 miles of Plymouth"].waitForExistence(timeout: 5))

        app.buttons["Profile"].firstMatch.tap()
        app.buttons["Edit"].firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Grounds nearby'")).firstMatch)
        tap(app.buttons["100 miles"].firstMatch)
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Map"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Within 100 miles of Plymouth"].waitForExistence(timeout: 5))
    }

    /// Marks a tenth ground, opens its badge from the message, then sets a home town to count miles.
    func testEarningABadgeAndSettingAHomeTown() {
        launch(favourites: [1002, 1076, 1003, 1060, 1005, 1006, 1008, 1009, 1010])
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
        tap(app.buttons["Mark as visited"])
        let message = app.buttons["New badge: Home and Away"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.tap()
        XCTAssertTrue(app.staticTexts["Home and Away"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Share badge"].waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Edit"].firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Home town'")).firstMatch)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Plymouth")
        waitForKeyboardToSettle()
        app.buttons.matching(NSPredicate(format: "label == 'Plymouth, 1 ground'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Use my club's ground instead"].waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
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
        openFullList()
        app.staticTexts["Anfield (Liverpool F.C.)"].tap()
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

    /// Scrolls to it first if it's off the screen.
    private func tap(_ element: XCUIElement) {
        reveal(element)
        element.tap()
    }

    /// Forms only create the rows near the screen, so this looks further down, then back up.
    private func reveal(_ element: XCUIElement) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<8 where !(element.exists && element.isHittable) { scroll(from: 0.6, to: 0.3) }
        for _ in 0..<12 where !(element.exists && element.isHittable) { scroll(from: 0.45, to: 0.75) }
        XCTAssertTrue(element.exists && element.isHittable, "Couldn't find \(element)")
    }

    /// Starts near the middle, clear of the tab bar, the keyboard and a stadium's map, which all take swipes themselves.
    private func scroll(from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)))
    }

    /// Typing in a test counts as a physical keyboard, so an iPad hides its own, then slides it back up to two seconds later.
    /// A tap during that slide is lost.
    private func waitForKeyboardToSettle() {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else { return }
        var last = CGRect.zero
        for _ in 0..<20 where keyboard.exists && keyboard.frame != last {
            last = keyboard.frame
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    private func type(_ text: String, into field: String) {
        let field = app.textFields[field]
        reveal(field)
        field.tap()
        field.typeText(text)
    }

    private func travel(to place: CLLocationCoordinate2D) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: place.latitude, longitude: place.longitude))
    }

    private func editProfile(name: String, club: String, finishWith button: String) {
        app.buttons["Edit"].firstMatch.tap()
        let field = app.textFields["Username"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Tap the end of the field, so deleting clears all of the old name.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + name + "\n")
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: club)
        app.buttons[button].firstMatch.tap()
    }

    private func toggleNotifications() {
        let edit = app.buttons["Edit"].firstMatch
        // Just after the app is reopened the button exists but is still moving, and a tap would miss it.
        let ready = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: edit)
        wait(for: [ready], timeout: 10)
        edit.tap()
        let toggle = app.switches["Enable Notifications"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // The label is part of the switch, so tap the control at its right-hand end.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        app.buttons["Done"].firstMatch.tap()
    }

    /// Launch arguments override `UserDefaults` for one run, so nothing saved on the device changes.
    /// `photos` chooses the made-up library. `reader` is "pretend", or "none" as on a device without Apple Intelligence.
    private func launch(favourites: [Int], wantToVisit: [Int] = [], photos: String = "none", reader: String = "none",
                        asksAboutICloud: Bool = false, isOnMac: Bool = false) {
        func list(_ ids: [Int]) -> String {
            "<array>" + ids.map { "<integer>\($0)</integer>" }.joined() + "</array>"
        }
        app.launchArguments = ["-favouriteStadiumIDs", list(favourites), "-wantToVisitStadiumIDs", list(wantToVisit),
                               "-notificationsEnabled", "NO", "-usesTemporaryVisitLog", "YES", "-visitReader", reader, "-usesAppleIntelligence", "YES",
                               "-pretendPhotos", photos,
                               "-awayDayMiles", "50",
                               // Already checked today, so the tests never use the real database.
                               "-stadiumsLastChecked", "<date>\(Date.now.formatted(.iso8601))</date>"]
        // Not now, so the question only appears in its own test.
        if !asksAboutICloud { app.launchArguments += ["-syncsVisitsWithICloud", "NO"] }
        if isOnMac { app.launchArguments += ["-pretendMac", "YES"] }
        app.launch()
    }

    private func openFullList() {
        let link = app.staticTexts["See All"]
        for _ in 0..<12 where !(link.exists && link.isHittable) { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.staticTexts["Anfield (Liverpool F.C.)"].waitForExistence(timeout: 5))
    }
}
