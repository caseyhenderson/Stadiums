import SwiftData
import UserNotifications
import XCTest
@testable import Stadiums

/// Logging a visit without opening the app.
@MainActor
class CheckInTests: XCTestCase {
    private var defaults: UserDefaults!
    private var userData: UserData!
    private var log: VisitLog!
    private var checkIn: CheckIn!
    private let anfield = 1083
    private let saturday = Date(timeIntervalSince1970: 1_790_000_000)

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: "CheckInTests"))
        defaults.removePersistentDomain(forName: "CheckInTests")
        userData = UserData(storage: FavouritesStorage(defaults: defaults))
        log = try VisitLog(userData: userData, configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        checkIn = CheckIn(userData: userData, log: log)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: "CheckInTests")
    }

    private func want(_ id: Int) throws {
        userData.toggleWantToVisit(try XCTUnwrap(checkIn.stadium(id)))
    }

    /// What pressing a button on an alert passes back to the app.
    private func press(_ button: String, on alert: UNNotificationRequest?, date: Date? = nil) throws -> AlertAction {
        let info = try XCTUnwrap(alert).content.userInfo
        return try XCTUnwrap(AlertAction(button: button, info: info, date: date ?? saturday))
    }

    private func arrival() throws -> UNNotificationRequest {
        StadiumAlerts.request(for: try XCTUnwrap(checkIn.stadium(anfield)))
    }

    func testLoggingUsesTheDayOfTheAlertAndTakesItOffWantToVisit() throws {
        try want(anfield)
        let reply = checkIn.answer(try press(AlertAction.logVisitButton, on: arrival()))
        XCTAssertEqual(log.visits.map(\.stadiumID), [anfield])
        XCTAssertEqual(log.visits[0].date, saturday)
        XCTAssertTrue(log.visits[0].isQuick, "It can still be unmarked with one tap")
        XCTAssertEqual(userData.favouriteIDs, [anfield])
        XCTAssertEqual(userData.wantToVisitIDs, [])
        XCTAssertEqual(reply?.content.title, "Visit to Anfield logged")
        XCTAssertEqual(reply?.content.categoryIdentifier, AlertKind.visitLogged.rawValue)
        XCTAssertNil(reply?.content.sound)
        XCTAssertNil(reply?.trigger, "It appears straight away")
    }

    func testOnlyOneVisitADay() throws {
        let start = Calendar.current.startOfDay(for: saturday)
        XCTAssertNotEqual(checkIn.logVisit(stadiumID: anfield, on: start), .alreadyLogged)
        XCTAssertEqual(checkIn.logVisit(stadiumID: anfield, on: start + 23 * 3600), .alreadyLogged)
        XCTAssertNotEqual(checkIn.logVisit(stadiumID: anfield, on: start - 60), .alreadyLogged, "Just before midnight is another day")
        XCTAssertEqual(log.visits.count, 2)

        let reply = checkIn.answer(.logVisit(stadiumID: anfield, date: start))
        XCTAssertEqual(reply?.content.title, "Already in your journal")
        XCTAssertEqual(reply?.content.categoryIdentifier, "", "There's nothing to undo")
    }

    func testAnOlderVisitWithNoDateDoesNotCount() {
        log.markVisited(stadiumID: anfield)
        XCTAssertNotEqual(checkIn.logVisit(stadiumID: anfield, on: saturday), .alreadyLogged)
        XCTAssertEqual(log.visits.count, 2)
    }

    func testUndoPutsEverythingBack() throws {
        try want(anfield)
        let reply = checkIn.answer(try press(AlertAction.logVisitButton, on: arrival()))
        let undo = try press(AlertAction.undoButton, on: reply)
        XCTAssertNil(checkIn.answer(undo))
        XCTAssertEqual(log.visits.count, 0)
        XCTAssertEqual(userData.favouriteIDs, [])
        XCTAssertEqual(userData.wantToVisitIDs, [anfield])
        XCTAssertNil(checkIn.answer(undo), "A second press changes nothing")
        XCTAssertEqual(userData.wantToVisitIDs, [anfield])
    }

    func testUndoKeepsEarlierVisits() throws {
        log.markVisited(stadiumID: anfield)
        let reply = checkIn.answer(try press(AlertAction.logVisitButton, on: arrival()))
        XCTAssertNil(checkIn.answer(try press(AlertAction.undoButton, on: reply)))
        XCTAssertEqual(log.visits.count, 1)
        XCTAssertNil(log.visits[0].date)
        XCTAssertEqual(userData.favouriteIDs, [anfield])
        XCTAssertEqual(userData.wantToVisitIDs, [], "It wasn't on the list before")
    }

    func testUndoNeverLosesDetails() throws {
        let reply = checkIn.answer(try press(AlertAction.logVisitButton, on: arrival()))
        let stadium = checkIn.stadium(anfield)
        var details = VisitDetails(log.visits[0], at: stadium)
        details.note = "Great pie"
        try log.update(log.visits[0], with: details, at: stadium)
        let answer = checkIn.answer(try press(AlertAction.undoButton, on: reply))
        XCTAssertEqual(answer?.content.title, "Visit to Anfield kept")
        XCTAssertEqual(log.visits.map(\.note), ["Great pie"])
    }

    func testAFailureIsNeverSilent() throws {
        checkIn = CheckIn(userData: userData, log: nil)
        let reply = checkIn.answer(try press(AlertAction.logVisitButton, on: arrival()))
        XCTAssertEqual(reply?.content.title, "Visit to Anfield not logged")
        XCTAssertEqual(userData.favouriteIDs, [], "It mustn't look logged")
        XCTAssertNotNil(checkIn.answer(.undo(visitID: UUID(), stadiumID: anfield, wasWanted: false)))
    }

    func testTappingAnAlertOpensItsStadiumAndLogsNothing() throws {
        let tap = try press(UNNotificationDefaultActionIdentifier, on: arrival())
        XCTAssertEqual(tap, .open(stadiumID: anfield))
        XCTAssertNil(checkIn.answer(tap))
        let reply = checkIn.answer(.logVisit(stadiumID: anfield, date: saturday))
        XCTAssertEqual(try press(UNNotificationDefaultActionIdentifier, on: reply), .open(stadiumID: anfield))
        XCTAssertEqual(log.visits.count, 1)
    }

    func testAlertsFromEarlierVersionsAreIgnored() {
        XCTAssertNil(AlertAction(button: UNNotificationDefaultActionIdentifier, info: [:], date: saturday))
        XCTAssertNil(AlertAction(button: UNNotificationDismissActionIdentifier, info: [AlertAction.stadiumIDKey: anfield], date: saturday))
    }

    func testButtonsNeverOpenTheAppOrNeedUnlocking() {
        for kind in AlertKind.allCases {
            XCTAssertEqual(kind.category.actions.count, 1)
            XCTAssertFalse(kind.category.actions[0].options.contains(.foreground), "On a watch it would open the watch app")
            XCTAssertFalse(kind.category.actions[0].options.contains(.authenticationRequired))
        }
    }

    // MARK: - Siri and Shortcuts

    func testStadiumsAreFoundByNameClubOrPlace() async throws {
        let query = StadiumQuery(stadiums: userData.stadiums, wantToVisit: [anfield])
        XCTAssertEqual(query.matching("anfield").map(\.name), ["Anfield"])
        XCTAssertEqual(query.matching("Liverpool F.C.").map(\.name), ["Anfield"])
        XCTAssertEqual(query.matching(" ANFIELD ").map(\.id), [anfield])
        XCTAssertEqual(query.matching("Nowhere"), [])
        XCTAssertEqual(query.matching(""), [])
        XCTAssertEqual(query.all.count, 93)
        XCTAssertEqual(query.all.first?.id, anfield, "The ones they want to visit come first")
        XCTAssertEqual(query.with(ids: [anfield, 1007]).map(\.id), [anfield], "Grounds that have left the data are skipped")
    }

    func testWhatSiriSays() {
        XCTAssertEqual(LogVisitIntent.answer(.logged(visitID: UUID(), wasWanted: false), name: "Anfield"), "Logged your visit to Anfield.")
        XCTAssertEqual(LogVisitIntent.answer(.alreadyLogged, name: "Anfield"), "You've already logged a visit to Anfield today.")
    }
}
