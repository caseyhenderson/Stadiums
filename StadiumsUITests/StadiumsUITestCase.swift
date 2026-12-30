import XCTest

/// Opens the app with made-up data, and finds things on its screens. The UI tests build on this.
@MainActor
class StadiumsUITestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    /// Scrolls to it first if it's off the screen.
    func tap(_ element: XCUIElement, within swipes: Int = 8) {
        reveal(element, within: swipes)
        element.tap()
    }

    /// Forms only create the rows near the screen, so this looks further down, then back up.
    /// `swipes` is how far down to look, as a long list needs more with the largest text.
    func reveal(_ element: XCUIElement, within swipes: Int = 8) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<swipes where !canTap(element) { scroll(from: 0.6, to: 0.3) }
        for _ in 0..<12 where !canTap(element) { scroll(from: 0.45, to: 0.75) }
        XCTAssertTrue(canTap(element), "Couldn't find \(element)")
    }

    /// The tab bar floats over the page. A row beneath it still counts as hittable, but the bar takes the tap.
    func canTap(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let bar = app.tabBars.firstMatch, frame = element.frame
        // Behind an open sheet the bar is still there, but can't be tapped.
        guard bar.exists, bar.frame.contains(CGPoint(x: frame.midX, y: frame.midY)), bar.buttons.firstMatch.isHittable else { return true }
        print("Under the tab bar, so not tapped yet: \(element) at \(frame)")
        return false
    }

    /// Starts near the middle, clear of the tab bar, the keyboard and a stadium's map, which all take swipes themselves.
    func scroll(from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)))
    }

    /// Typing in a test counts as a physical keyboard, so an iPad hides its own, then slides it back up to two seconds later.
    /// A tap during that slide is lost.
    func waitForKeyboardToSettle() {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else { return }
        var last = CGRect.zero
        for _ in 0..<20 where keyboard.exists && keyboard.frame != last {
            last = keyboard.frame
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// A closing keyboard moves the button at the bottom of the screen, and a tap would miss it.
    func tapOnceStill(_ element: XCUIElement) {
        var last = CGRect.zero
        for _ in 0..<20 where element.frame != last {
            last = element.frame
            Thread.sleep(forTimeInterval: 0.5)
        }
        element.tap()
    }

    func type(_ text: String, into field: String) {
        let field = app.textFields[field]
        reveal(field)
        // With the largest text the label sits above the field, and only the lower half takes a tap.
        // The new visit form fixes that. Then this can tap the middle again.
        let place = field.frame.height > 100 ? 0.8 : 0.5
        let target = field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: place))
        // Clear of the keyboard, and of the bottom of the form, which is a smaller window on an iPad. A field can count as
        // hittable while it's past that edge, and a tap there closes an empty form.
        let lowest = app.frame.height * (place > 0.5 ? 0.55 : 0.7)
        for _ in 0..<4 where target.screenPoint.y > lowest { scroll(from: 0.45, to: 0.25) }
        target.tap()
        // An iPad loses a tap while its keyboard slides back up.
        for _ in 0..<4 where !hasFocus(field) { target.tap() }
        field.typeText(text)
    }

    /// Waits a moment, as the form moves while the keyboard appears. A second tap then could land on something else.
    private func hasFocus(_ field: XCUIElement) -> Bool {
        for _ in 0..<10 {
            if field.exists, field.value(forKey: "hasKeyboardFocus") as? Bool == true { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    /// Launch arguments override `UserDefaults` for one run, so nothing saved on the device changes.
    /// `photos` chooses the made-up library. `reader` is "pretend", or "none" as on a device without Apple Intelligence.
    func launch(favourites: [Int], wantToVisit: [Int] = [], photos: String = "none", reader: String = "none",
                        asksAboutICloud: Bool = false, isOnMac: Bool = false, isNew: Bool = false, extraArguments: [String] = []) {
        func list(_ ids: [Int]) -> String {
            "<array>" + ids.map { "<integer>\($0)</integer>" }.joined() + "</array>"
        }
        app.launchArguments = ["-favouriteStadiumIDs", list(favourites), "-wantToVisitStadiumIDs", list(wantToVisit),
                               "-notificationsEnabled", "NO", "-usesTemporaryVisitLog", "YES", "-visitReader", reader, "-usesAppleIntelligence", "YES",
                               "-pretendPhotos", photos,
                               // An earlier test may have chosen kilometres.
                               "-awayDayMiles", "50", "-distanceUnit", "miles",
                               // Already checked today, so the tests never use the real database.
                               "-stadiumsLastChecked", "<date>\(Date.now.formatted(.iso8601))</date>"]
        // Not now, so the question only appears in its own test.
        if !asksAboutICloud { app.launchArguments += ["-syncsVisitsWithICloud", "NO"] }
        // The welcome appears only in its own tests. For those, any club chosen by an earlier test is forgotten.
        app.launchArguments += isNew ? ["-hasSeenWelcome", "NO", "-favouriteClubID", "", "-clubFav", ""] : ["-hasSeenWelcome", "YES"]
        if isOnMac { app.launchArguments += ["-pretendMac", "YES"] }
        app.launchArguments += extraArguments
        app.launch()
    }

    /// Adds a visit from the made-up photos, then opens its form.
    func openAPastVisitToDeanCourt(isLaunched: Bool = false) {
        if !isLaunched { launch(favourites: [], photos: "all") }
        app.buttons["Journal"].firstMatch.tap()
        tap(app.buttons["Find past visits"].firstMatch)
        let visit = app.buttons.matching(NSPredicate(format: "label CONTAINS '1 April 2023'")).firstMatch
        XCTAssertTrue(visit.waitForExistence(timeout: 10))
        tap(visit)
        app.buttons["Add visits"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Add visits"].waitForNonExistence(timeout: 5))
        tap(visit)
        tap(app.buttons["Edit"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
    }

    func openSettings() {
        app.buttons["Profile"].firstMatch.tap()
        let gear = app.buttons["Settings"].firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        // Just after the app is reopened the button exists but is still moving, and a tap would miss it.
        wait(for: [expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: gear)], timeout: 10)
        gear.tap()
        // With the largest text the name can take several lines, which makes it a different kind of field.
        XCTAssertTrue(app.descendants(matching: .any)["Your name"].firstMatch.waitForExistence(timeout: 5))
    }

    /// A ground in a list. Its row is read as "Anfield, Liverpool, visited".
    func ground(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    /// One part of the choice at the top of the full list, such as "Visited 2".
    func list(_ name: String) -> XCUIElement {
        app.segmentedControls.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// Opens a ground's menu and chooses from it.
    func chooseFromMenu(_ name: String) {
        let more = app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let choice = app.buttons[name].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
    }

    /// On an iPhone, Plymouth starts in a group with Exeter. Tapping the group splits it up.
    func tapPlymouthPin() {
        let pin = app.buttons.matching(NSPredicate(format: "label MATCHES 'Home Park, (not )?visited'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        let group = app.buttons.matching(NSPredicate(format: "label MATCHES '.*grounds around (Home Park|St. James Park),.*'")).firstMatch
        for _ in 0..<3 where group.exists && group.isHittable {
            group.tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
        pin.tap()
    }

    func openFullList() {
        tap(app.buttons["See all grounds"].firstMatch)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(list("All").waitForExistence(timeout: 5))
    }

    /// Finds a ground by searching, as the full list is long.
    func openGround(_ name: String) {
        openFullList()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText(name)
        waitForKeyboardToSettle()
        XCTAssertTrue(ground(name).waitForExistence(timeout: 5))
        ground(name).tap()
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Log a visit"].waitForExistence(timeout: 5))
    }
}
