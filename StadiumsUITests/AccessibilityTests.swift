import XCTest

/// Runs Apple's own accessibility check on every main screen, then looks for two buttons that share a spoken name.
///
/// This class checks everything in light mode. The two below it repeat the screens in dark mode and with the largest text.
/// Add each new screen here. It can't replace trying VoiceOver and Voice Control by hand.
@MainActor
class AccessibilityTests: StadiumsUITestCase {
    var checks: XCUIAccessibilityAuditType { .all }
    var appearance: XCUIDevice.Appearance { .light }
    var extraArguments: [String] { [] }

    override func setUp() async throws {
        try await super.setUp()
        // One run lists every problem, instead of stopping at the first.
        continueAfterFailure = true
        XCUIDevice.shared.appearance = appearance
    }

    override func tearDown() async throws {
        XCUIDevice.shared.appearance = .light
        try await super.tearDown()
    }

    func testHomeAndLists() throws {
        open(favourites: [1002, 1076], wantToVisit: [1003])
        try check("Home")
        reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EFL League Two'")).firstMatch, within: 20)
        try check("Home, further down")
        openFullList()
        try check("All stadiums")
        list("Visited").tap()
        try check("Visited")
        list("Want").tap()
        try check("Want to visit")
        list("All").tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("united")
        waitForKeyboardToSettle()
        try check("Search")
    }

    func testStadiumAndVisit() throws {
        open(favourites: [])
        openGround("Anfield")
        XCTAssertTrue(app.images["Photo of Anfield"].waitForExistence(timeout: 5))
        try check("Stadium")
        tap(app.buttons["Log a visit"])
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        try check("Log a visit")
        type("York City", into: "Away team")
        type("4", into: "Home score")
        type("1", into: "Away score")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        // The first visit earns badges. Their message goes by itself, so it can't be measured here.
        if app.staticTexts["Well done"].waitForExistence(timeout: 5) {
            XCTAssertTrue(app.staticTexts["Well done"].waitForNonExistence(timeout: 15))
        }
        try check("Visited stadium")
        // An iPad stops at the search and at the list on the way.
        for _ in 0..<4 where !app.buttons["See all grounds"].firstMatch.waitForExistence(timeout: 2) {
            app.navigationBars.buttons.firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["See all grounds"].firstMatch.exists)
        try check("Home with a visit")

        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Season recap"].waitForExistence(timeout: 5))
        try check("Journal")
        tap(app.buttons["Season recap"])
        try check("Season recap")
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Liverpool 4–1 York City'")).firstMatch)
        XCTAssertTrue(app.buttons["Delete visit"].waitForExistence(timeout: 5))
        try check("Visit")
    }

    func testEmptyJournalAndPastVisits() throws {
        open(favourites: [], photos: "all")
        app.buttons["Journal"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Find past visits"].firstMatch.waitForExistence(timeout: 5))
        try check("Empty journal")
        tap(app.buttons["Add past visits"].firstMatch)
        XCTAssertTrue(app.buttons["Choose some grounds"].waitForExistence(timeout: 5))
        try check("Where have you been?", above: app.buttons["Choose some grounds"])
        reveal(app.buttons["Look through my photos"].firstMatch)
        try check("Where have you been?, further down", above: app.buttons["Choose some grounds"])
        app.buttons["Cancel"].firstMatch.tap()
        tap(app.buttons["Find past visits"].firstMatch)
        try check("Past visits")
    }

    func testMatchSuggestion() throws {
        launch(favourites: [], photos: "all", extraArguments: extraArguments)
        openAPastVisitToDeanCourt(isLaunched: true)
        reveal(app.buttons["Yes, fill it in"])
        // The same form as in `testStadiumAndVisit`, so it has the same name here.
        try check("Log a visit")
        tap(app.buttons["Yes, fill it in"])
        XCTAssertTrue(app.staticTexts["Was it this one?"].waitForNonExistence(timeout: 5))
        try check("Log a visit")
    }

    func testWelcome() throws {
        launch(favourites: [], isNew: true, extraArguments: extraArguments)
        let next = app.buttons["I don't have a club"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        try check("Welcome, club", above: next)
        next.tap()
        let none = app.buttons["None yet"]
        XCTAssertTrue(none.waitForExistence(timeout: 5))
        // With the largest text it starts behind the bar at the bottom, which would take the tap.
        for _ in 0..<8 where !ground("Wembley").exists || ground("Wembley").frame.midY > none.frame.minY - 16 { scroll(from: 0.6, to: 0.3) }
        ground("Wembley").tap()
        try check("Welcome, grounds", above: app.buttons["Add 1 ground"])
        app.buttons["Add 1 ground"].tap()
        XCTAssertTrue(app.buttons["Start exploring"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1, of 93 grounds"].exists)
        try check("Welcome, stand", above: app.buttons["Start exploring"])
        app.buttons["Start exploring"].tap()
    }

    func testMapAndPlanner() throws {
        open(favourites: [1002, 1076], wantToVisit: [1003])
        app.buttons["Map"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plan a trip"].waitForExistence(timeout: 10))
        try check("Map")
        tapPlymouthPin()
        XCTAssertTrue(app.buttons["Log a visit to Home Park"].firstMatch.waitForExistence(timeout: 5))
        try check("Map with a card")
        tap(app.buttons["Plan a trip"])
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        try check("Away-day planner")
    }

    func testProfileAndBadges() throws {
        open(favourites: [1001, 1002, 1076, 1003])
        app.buttons["Profile"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 5))
        try check("Profile")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All badges'")).firstMatch)
        try check("All badges")
        tap(app.buttons["The Journey Begins, 1 ground"].firstMatch)
        try check("Badge")
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons["The Mighty Rovers, A visit to Doncaster Rovers"].firstMatch, within: 40)
        try check("The Mighty Rovers")
    }

    func testSettings() throws {
        open(favourites: [1002])
        openSettings()
        try check("Settings")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My club'")).firstMatch)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        try check("My club")
        app.navigationBars.buttons.firstMatch.tap()
        let more = [("About Stadiums", "About"), ("Privacy", "Privacy"), ("Photo and data credits", "Credits")]
        reveal(app.buttons[more[2].0].firstMatch, within: 40)
        try check("Settings, further down")
        for (button, screen) in more {
            tap(app.buttons[button].firstMatch, within: 40)
            XCTAssertTrue(app.navigationBars[screen].waitForExistence(timeout: 5))
            try check(screen)
            app.navigationBars.buttons.firstMatch.tap()
        }
        // Apple's check can't tell that the last line grows, so this does. Its one line is about 16 points high at the usual size.
        if !extraArguments.isEmpty {
            let lastLine = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Text size, dark mode'")).firstMatch
            reveal(lastLine, within: 40)
            XCTAssertGreaterThan(lastLine.frame.height, 80)
        }
    }

    // MARK: - Helpers

    private func open(favourites: [Int], wantToVisit: [Int] = [], photos: String = "none") {
        launch(favourites: favourites, wantToVisit: wantToVisit, photos: photos, extraArguments: extraArguments)
    }

    /// - Parameter button: The main button at the bottom, if the screen has one. Words sliding under its bar are meant to fade.
    private func check(_ screen: String, above button: XCUIElement? = nil) throws {
        // Lets the screen finish sliding in, or its words are measured while they're still faint.
        Thread.sleep(forTimeInterval: 1)
        let tabBar = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame : .null
        // What each top bar covers, up to the top of the screen, and the bar's own words and buttons.
        let topBars = checks.contains(.contrast) ? app.navigationBars.allElementsBoundByIndex.map { bar in
            (frame: CGRect(x: bar.frame.minX, y: 0, width: bar.frame.width, height: bar.frame.maxY), contents: bar.descendants(matching: .any).allElementsBoundByIndex.map(\.frame))
        } : []
        let keyboard = keyboardArea
        var problems: [Problem] = [], faint: [(Problem, XCUIElement)] = []
        // Looking at an element takes time, and the check has a time limit. So this only notes them, and looks afterwards.
        var issues: [XCUIAccessibilityAuditIssue] = []
        try app.performAccessibilityAudit(for: checks) { issue in
            issues.append(issue)
            return true
        }
        // The bar has 16 points of space above its button.
        let bottomBar = button.map { $0.frame.minY - 16 } ?? .infinity
        for issue in issues {
            // Without an element there's nothing to look at. These are mostly words in photos and on the map, which Apple's
            // check reads from the picture. `ContrastTests` checks the app's own colours exactly.
            guard let element = issue.element else { continue }
            // A list can replace a row while the check changes the text size.
            guard element.exists else {
                print("Gone before it could be looked at: \(screen), \(issue.compactDescription)")
                continue
            }
            // The empty slots for suggestions above an iPad's keyboard.
            if element.label.isEmpty && keyboard.contains(element.frame) { continue }
            // Words sliding under a bar are meant to fade.
            if issue.auditType == .contrast {
                let place = element.frame
                if place.maxY > bottomBar && element.label != button?.label { continue }
                if place.intersects(tabBar) || topBars.contains(where: { $0.frame.intersects(place) && !$0.contents.contains(place) }) { continue }
            }
            let problem = Problem(screen: screen, kind: issue.compactDescription, name: element.label, element: element.elementType)
            if issue.auditType == .contrast { faint.append((problem, element)) } else { problems.append(problem) }
        }
        // Apple's check often misjudges words on glass, such as "Save" in a bar, so this measures each one it reports.
        for (problem, element) in faint {
            // Disabled buttons are meant to look faint, and WCAG leaves them out.
            guard element.exists, element.isEnabled else { continue }
            // Words that run off the bottom of the screen, or of a form, can't be measured. The same row is checked where it shows in full.
            let list = app.collectionViews.containing(NSPredicate(format: "label == %@", element.label)).firstMatch
            // So can the map's filters, which run off the side.
            if element.frame.maxX > app.frame.maxX || element.frame.maxY > (list.exists ? min(list.frame.maxY, app.frame.maxY) : app.frame.maxY) {
                print("Not measured, as it runs off the edge: \(problem)")
                continue
            }
            let contrast = contrast(of: element)
            if contrast >= 4.5 {
                print("Clear enough at \(contrast.formatted(.number.precision(.fractionLength(1)))):1: \(problem)")
            } else {
                problems.append(problem)
            }
        }
        problems += try sharedNames().map { Problem(screen: screen, kind: "Two buttons share a name", name: $0, element: .button) }
        let allowed = Self.notOurs + (checks.contains(.dynamicType) ? Self.swapped : [])
        for problem in problems where !allowed.contains(where: { $0.covers(problem) }) {
            if let known = Self.known.first(where: { $0.covers(problem) }) {
                print("Known problem: \(problem). \(known.reason)")
            } else {
                XCTFail("\(problem)")
            }
        }
    }

    /// The keyboard and the bar above it, or `.null`. The app can't draw there.
    private var keyboardArea: CGRect {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return .null }
        let top = keyboard.frame.minY - 64
        return CGRect(x: 0, y: top, width: app.frame.width, height: app.frame.maxY - top)
    }

    /// The contrast between an element's words and what's behind them, measured from the screen. 0 if it can't be measured.
    ///
    /// It takes the most common colour as the background, and the colour that differs most from it as the words. Thin letters
    /// have soft edges, so the true contrast is usually a little higher.
    private func contrast(of element: XCUIElement) -> Double {
        // A button's words, without its symbol.
        let words = element.staticTexts.allElementsBoundByIndex
        return (words.isEmpty ? [element] : words).map { word in
            guard word.exists, app.frame.contains(word.frame), let picture = word.screenshot().image.cgImage else { return 0 }
            var pixels = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let context = CGContext(data: &pixels, width: picture.width, height: picture.height, bitsPerComponent: 8,
                                          bytesPerRow: picture.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            // Groups nearly equal colours, and ignores any that only a few pixels have.
            var counts: [[UInt8]: Int] = [:]
            for start in stride(from: 0, to: pixels.count, by: 4) { counts[pixels[start..<start + 3].map { $0 & 0xF8 }, default: 0] += 1 }
            guard let background = counts.max(by: { $0.value < $1.value })?.key else { return 0 }
            let back = brightness(background)
            return counts.filter { $0.value > 3 }.keys.map(brightness).map { (max($0, back) + 0.05) / (min($0, back) + 0.05) }.max() ?? 0
        }.min() ?? 0
    }

    /// WCAG's relative luminance.
    private func brightness(_ colour: [UInt8]) -> Double {
        let parts = colour.map { Double($0) / 255 }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }

    /// Someone using Voice Control says a button's name to tap it, so two with the same name leave them guessing.
    private func sharedNames() throws -> [String] {
        // Where each name is. A map lists every pin twice in the same place, which is still one button.
        var names: [String: Set<[Int]>] = [:]
        let keyboard = keyboardArea
        func visit(_ element: any XCUIElementSnapshot) {
            if element.elementType == .keyboard || (element.elementType == .button && keyboard.contains(CGPoint(x: element.frame.midX, y: element.frame.midY))) { return }
            // A row can hold another button that does the same thing, so this looks no further.
            if element.elementType == .button {
                // A map also lists groups it has just replaced. Two on screen can't share a name, as each is named after one of its own grounds.
                if element.label.contains(" grounds around ") { return }
                names[element.label, default: []].insert([element.frame.midX, element.frame.midY].map { Int($0.rounded()) })
                return
            }
            element.children.forEach(visit)
        }
        visit(try app.snapshot())
        // A tab and the back button can share a name, as both lead to the same place.
        let tabs = ["Stadiums", "Map", "Journal", "Profile"]
        return names.filter { $0.value.count > 1 && !tabs.contains($0.key) }.keys.sorted()
    }
}

private struct Problem: CustomStringConvertible {
    let screen, kind, name: String
    let element: XCUIElement.ElementType
    var description: String { "\(screen): \(kind), \"\(name)\"" }
}

/// Problems that don't fail the tests, and why. Anything left out covers everything.
private struct Exception {
    var screen: String?
    let kind: String
    /// How the names start or end.
    var names: [String]?
    var element: XCUIElement.ElementType?
    let reason: String

    func covers(_ problem: Problem) -> Bool {
        (screen == nil || screen == problem.screen)
            && problem.kind.hasPrefix(kind)
            && (names?.contains { problem.name.hasPrefix($0) || problem.name.hasSuffix($0) } ?? true)
            && (element == nil || element == problem.element)
    }
}

private extension AccessibilityTests {
    /// Home's headings and leagues, which change from a row to a column when the text needs it. Apple's check calls them cut off
    /// while it makes the text larger. This never applies in `LargestTextAccessibilityTests`, which checks them for real.
    /// The button for photos moves off the screen instead.
    static let swapped = ["Where have you been?", "Where have you been?, further down"].map { screen in
        Exception(screen: screen, kind: "Text clipped", names: ["Look through my photos"], reason: "It fits at every size.")
    } + ["Home", "Home, further down", "Home with a visit"].map { screen in
        Exception(screen: screen, kind: "Text clipped",
                  names: ["Want to visit", "By league", "International", "Premier League", "EFL Championship", "EFL League One", "EFL League Two"],
                  reason: "They fit at every size.")
    }

    /// Things the app can't change.
    static let notOurs = [
        Exception(kind: "Hit area is too small", names: ["Legal"], reason: "Apple's link on every map."),
        Exception(kind: "Text clipped", element: .searchField, reason: "Apple's search field."),
        // The last line in Settings. The check makes the text larger, which pushes the line off an iPad's screen.
        Exception(screen: "Settings, further down", kind: "Dynamic Type font sizes are unsupported", names: ["Text size, dark mode"], reason: "It does grow: `testSettings` measures it."),
        Exception(screen: "Settings, further down", kind: "Text clipped", names: ["Text size, dark mode"], reason: "It wraps: `testSettings` measures it."),
        // Reported for ordinary text that does grow. `LargestTextAccessibilityTests` looks for text that doesn't fit.
        Exception(kind: "Dynamic Type font sizes are partially unsupported", reason: "Apple's text styles.")
    ]

    /// The app's own problems from before these checks existed. Delete each one when it's fixed, and never add to them.
    static let known = [
        Exception(screen: "Journal", kind: "Text clipped", names: ["Season recap"], reason: "It fits, but Apple's check says not. Ticket stubs replace it."),
        Exception(screen: "Log a visit", kind: "Text clipped", names: ["Read a photo of a ticket"], reason: "The new form replaces it.")
    ]
}

final class DarkModeAccessibilityTests: AccessibilityTests {
    override var checks: XCUIAccessibilityAuditType { .contrast }
    override var appearance: XCUIDevice.Appearance { .dark }
}

final class LargestTextAccessibilityTests: AccessibilityTests {
    override var checks: XCUIAccessibilityAuditType { [.contrast, .hitRegion, .textClipped] }
    override var extraArguments: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
}
