import SwiftData
import XCTest
@testable import Stadiums

@MainActor
final class WidgetTests: XCTestCase {
    private var file: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        file = .temporaryDirectory.appending(path: "\(UUID()).json")
        defaults = UserDefaults(suiteName: "WidgetTests")
        defaults.removePersistentDomain(forName: "WidgetTests")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: file)
        defaults.removePersistentDomain(forName: "WidgetTests")
    }

    private func makeUserData() -> UserData {
        UserData(storage: FavouritesStorage(defaults: defaults))
    }

    func testCountsMatchTheApp() throws {
        let userData = makeUserData()
        let ground = try XCTUnwrap(userData.stadiums.first { $0.category == .leagueone })
        userData.setVisited(true, stadiumID: ground.id)
        // This ground has left the data.
        userData.setVisited(true, stadiumID: 1007)

        let snapshot = WidgetSnapshot(userData)
        XCTAssertEqual(snapshot.all, .init(visited: 1, total: userData.stadiums.count))
        XCTAssertEqual(snapshot.leagues.map(\.league), Stadium.Category.allCases.map(\.rawValue))
        XCTAssertEqual(snapshot.leagues.map(\.total).reduce(0, +), userData.stadiums.count)
        XCTAssertEqual(snapshot.count(for: "EFL League One")?.visited, 1)
        XCTAssertEqual(snapshot.count(for: "EFL League Two")?.visited, 0)
        XCTAssertEqual(snapshot.count(for: nil), snapshot.all)
        XCTAssertNil(snapshot.count(for: "Old league"))
    }

    func testSavesEveryChangeAndReloadsOnlyWhenTheCountsChange() async throws {
        let userData = makeUserData()
        var reloads = 0
        let updater = WidgetUpdater(userData: userData, file: file) { reloads += 1 }
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.all.visited, 0, "Saved at launch")
        XCTAssertEqual(reloads, 1)

        let ids = userData.stadiums.prefix(2).map(\.id)
        for (index, id) in ids.enumerated() {
            userData.setVisited(true, stadiumID: id)
            try await waitForReloads(index + 2) { reloads }
            XCTAssertEqual(WidgetSnapshot.load(from: file)?.all.visited, index + 1)
        }
        // Marking it again changes nothing that a widget shows.
        userData.setVisited(true, stadiumID: ids[0])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(reloads, 3)

        _ = WidgetUpdater(userData: userData, file: file) { reloads += 1 }
        XCTAssertEqual(reloads, 3, "Nothing has changed since the last launch")
        withExtendedLifetime(updater) {}
    }

    func testSavingNowDoesntWaitOrReloadTwice() async throws {
        let userData = makeUserData()
        var reloads = 0
        let updater = WidgetUpdater(userData: userData, file: file) { reloads += 1 }
        userData.setVisited(true, stadiumID: userData.stadiums[0].id)
        updater.saveNow()
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.all.visited, 1)
        XCTAssertEqual(reloads, 2)
        // The change is then noticed in the usual way, with nothing new to save.
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(reloads, 2)
    }

    /// Widgets don't include `Stadium`, so they name the leagues themselves.
    func testWidgetsOfferEveryLeague() {
        XCTAssertEqual(WidgetLeague.allCases.compactMap(\.league), Stadium.Category.allCases.map(\.rawValue))
        XCTAssertEqual(WidgetLeague.shortName("EFL League One"), "League One")
    }

    func testAMissingOrDamagedFileIsReplaced() throws {
        XCTAssertNil(WidgetSnapshot.load(from: nil))
        XCTAssertNil(WidgetSnapshot.load(from: file))
        try Data("{\"all\":".utf8).write(to: file)
        XCTAssertNil(WidgetSnapshot.load(from: file))
        _ = WidgetUpdater(userData: makeUserData(), file: file) {}
        XCTAssertNotNil(WidgetSnapshot.load(from: file))
    }

    // MARK: - On this day

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 15))!
    }

    private func check(_ dates: [Date], on today: Date, shows expected: Date?, years: Int?, line: UInt = #line) {
        let snapshot = WidgetSnapshot(all: .init(visited: 0, total: 0), leagues: [], memories: dates.map { .init(date: $0, ground: "Anfield") })
        let found = snapshot.memory(on: today, calendar: calendar)
        XCTAssertEqual(found?.memory.date, expected, line: line)
        XCTAssertEqual(found?.years, years, line: line)
    }

    func testOnThisDayPicksTheLatestAnniversary() {
        let today = day(2026, 12, 28)
        check([day(2026, 12, 28), day(2026, 5, 1), day(2023, 12, 28), day(2019, 12, 28)], on: today, shows: day(2023, 12, 28), years: 3)
        check([day(2026, 5, 1), day(2023, 12, 27)], on: today, shows: day(2026, 5, 1), years: nil)
        check([day(2027, 1, 2), day(2026, 5, 1)], on: today, shows: day(2026, 5, 1), years: nil)
        check([], on: today, shows: nil, years: nil)
    }

    func testOnThisDayInLeapYears() {
        let visit = day(2024, 2, 29)
        check([visit], on: day(2026, 2, 28), shows: visit, years: 2)
        check([visit], on: day(2026, 3, 1), shows: visit, years: nil)
        check([visit], on: day(2028, 2, 28), shows: visit, years: nil)
        check([visit], on: day(2028, 2, 29), shows: visit, years: 4)
    }

    func testEditingAVisitUpdatesWhatIsShownAndNeverSharesPrivateDetails() async throws {
        let userData = makeUserData()
        let log = try VisitLog(userData: userData, configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let anfield = try XCTUnwrap(userData.stadiums.first { $0.name == "Anfield" })
        var details = VisitDetails(newVisitTo: anfield, on: day(2023, 12, 28))
        details.awayTeam = "Everton"
        details.companions = "Secret friend"
        details.note = "Secret note"
        try log.add(details, to: anfield)
        try log.add(VisitDetails(newVisitTo: anfield, on: nil), to: anfield)

        var reloads = 0
        let updater = WidgetUpdater(userData: userData, memories: { log.memories(in: userData.stadiums) }, file: file) { reloads += 1 }
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.memories, [.init(date: day(2023, 12, 28), ground: "Anfield", match: "Liverpool v Everton")])
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("Secret"))

        (details.homeScore, details.awayScore) = (2, 1)
        try log.update(try XCTUnwrap(log.visits.first { $0.date != nil }), with: details, at: anfield)
        try await waitForReloads(2) { reloads }
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.memories.first?.match, "Liverpool 2–1 Everton")
        withExtendedLifetime(updater) {}
    }

    private func waitForReloads(_ expected: Int, _ reloads: () -> Int) async throws {
        for _ in 0..<100 where reloads() < expected { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(reloads(), expected)
    }
}
