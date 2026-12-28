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

    private func waitForReloads(_ expected: Int, _ reloads: () -> Int) async throws {
        for _ in 0..<100 where reloads() < expected { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(reloads(), expected)
    }
}
