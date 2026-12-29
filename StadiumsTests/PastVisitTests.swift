import SwiftData
import XCTest
@testable import Stadiums

/// Finding past visits from where and when photos were taken.
class PastVisitTests: XCTestCase {
    private let anfield = 1083
    /// 28 December 2026, midday.
    private let now = Date(timeIntervalSince1970: 1_798_459_200)
    private var count = 0

    private func ground(_ id: Int) throws -> Stadium { try XCTUnwrap(stadiumData.first { $0.id == id }) }

    private func date(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    /// A photo taken some metres north and east of a ground.
    private func photo(_ id: Int, _ time: String, north: Double = 0, east: Double = 0) throws -> PhotoPlace {
        let place = try ground(id).coordinates
        count += 1
        return PhotoPlace(id: "photo \(count)", date: try date(time), latitude: place.latitude + north / 111_195,
                          longitude: place.longitude + east / (111_195 * cos(place.latitude * .pi / 180)))
    }

    private func find(_ photos: [PhotoPlace], hiding hidden: Set<String> = []) -> [PastVisit] {
        var finder = PastVisitFinder(stadiums: stadiumData, now: now)
        photos.forEach { finder.add($0) }
        return finder.suggestions(hiding: hidden)
    }

    func testOneSuggestionForEachGroundAndDay() throws {
        let found = find([
            try photo(anfield, "2022-03-12T16:00:00Z"),
            try photo(anfield, "2022-03-12T14:00:00Z", north: 100),
            try photo(anfield, "2023-05-01T14:00:00Z"),
            try photo(1074, "2022-03-12T09:00:00Z"),
        ])
        XCTAssertEqual(found.map(\.id), ["\(anfield) 2023-05-01", "1074 2022-03-12", "\(anfield) 2022-03-12"], "Newest first")
        XCTAssertEqual(found[2].photoIDs, ["photo 2", "photo 1"], "Oldest photo first")
        XCTAssertEqual(found[2].date, try date("2022-03-12T12:00:00Z"))
    }

    func testOnlyPhotosWithin300Metres() throws {
        for (north, east, isNear) in [(295.0, 0.0, true), (305, 0, false), (0, 295, true), (0, -305, false), (200, 200, true), (220, 220, false)] {
            XCTAssertEqual(find([try photo(anfield, "2022-03-12T15:00:00Z", north: north, east: east)]).count, isNear ? 1 : 0, "\(north), \(east)")
        }
        let nowhere = PhotoPlace(id: "", date: try date("2022-03-12T15:00:00Z"), latitude: 0, longitude: 0)
        XCTAssertEqual(find([nowhere]), [])
    }

    func testTheNearestOfTwoGroundsWins() throws {
        let city = try XCTUnwrap(stadiumData.first { $0.name == "City Ground" }), lane = try XCTUnwrap(stadiumData.first { $0.name == "Meadow Lane" })
        for (share, expected) in [(0.45, city.id), (0.55, lane.id)] {
            func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
            let photo = PhotoPlace(id: "bridge", date: try date("2022-03-12T15:00:00Z"),
                                   latitude: between(city.coordinates.latitude, lane.coordinates.latitude),
                                   longitude: between(city.coordinates.longitude, lane.coordinates.longitude))
            XCTAssertEqual(find([photo]).map(\.stadiumID), [expected])
        }
    }

    func testDaysUseUKTime() throws {
        // 23:30 UTC is already the next day in British Summer Time, but not in winter.
        XCTAssertEqual(find([try photo(anfield, "2022-08-20T23:30:00Z")]).map(\.day), ["2022-08-21"])
        XCTAssertEqual(find([try photo(anfield, "2022-12-20T23:30:00Z")]).map(\.day), ["2022-12-20"])
        // The clocks went back on 30 October 2022, making a day of 25 hours.
        XCTAssertEqual(find([try photo(anfield, "2022-10-29T23:30:00Z"), try photo(anfield, "2022-10-30T23:30:00Z")]).map(\.day), ["2022-10-30"])
    }

    func testHiddenDaysAndWrongClocks() throws {
        let photos = [try photo(anfield, "2022-03-12T15:00:00Z"), try photo(anfield, "2022-03-19T15:00:00Z")]
        XCTAssertEqual(find(photos, hiding: [PastVisit.id(stadiumID: anfield, day: "2022-03-12")]).map(\.day), ["2022-03-19"])
        XCTAssertEqual(find([try photo(anfield, "2030-01-01T15:00:00Z")]), [])
    }

    func testPlacesTheyAreOftenNearComeLast() throws {
        func days(_ count: Int, _ year: Int) throws -> [PhotoPlace] {
            try (1...count).map { try photo(anfield, "\(year)-03-\(String(format: "%02d", $0))T15:00:00Z") }
        }
        XCTAssertFalse(find(try days(10, 2022) + days(10, 2023)).contains(where: \.isOftenNearby), "Ten days in each year")
        let found = find(try days(11, 2022) + [photo(1074, "2010-01-01T15:00:00Z")], hiding: ["\(anfield) 2022-03-01"])
        XCTAssertEqual(found.first?.stadiumID, 1074)
        XCTAssertEqual(found.filter(\.isOftenNearby).count, 10, "The hidden day still counts")
    }

    /// Mostly photos from elsewhere, as in a real library.
    func testALargeLibraryIsQuick() throws {
        let near = try photo(anfield, "2022-03-12T15:00:00Z")
        let photos = (0..<100_000).map { (index: Int) -> PhotoPlace in
            if index % 1000 == 0 { return near }
            let latitude: Double = 50 + Double(index % 8000) / 1000
            let longitude: Double = -5 + Double(index % 6100) / 1000
            return PhotoPlace(id: "\(index)", date: near.date, latitude: latitude, longitude: longitude)
        }
        let start = ContinuousClock.now
        let found = find(photos)
        let time = ContinuousClock.now - start
        print("PAST VISITS 100,000 photos: \(time)")
        let atAnfield = try XCTUnwrap(found.first { $0.stadiumID == anfield })
        XCTAssertGreaterThanOrEqual(atAnfield.photoIDs.count, 100)
        XCTAssertLessThan(time, .seconds(5))
    }
}

/// Asking for photos and searching them, with a made-up library.
@MainActor
class PastVisitSearchTests: XCTestCase {
    private struct FakePhotos: PhotoSource {
        var before = PhotoAccess.all
        var answer = PhotoAccess.all
        var photos: [PhotoPlace] = []
        /// Keeps reading until the task is cancelled.
        var isEndless = false

        func access() -> PhotoAccess { before }
        func requestAccess() async -> PhotoAccess { answer }
        func thumbnails(_ id: String, side: CGFloat) -> AsyncStream<UIImage> { AsyncStream { $0.finish() } }

        func read(_ receive: ([PhotoPlace], Double) -> Void) throws {
            for (index, photo) in photos.enumerated() {
                try Task.checkCancellation()
                receive([photo], Double(index + 1) / Double(photos.count))
            }
            while isEndless { try Task.checkCancellation() }
        }
    }

    private var defaults: UserDefaults!
    private let days = [1_647_097_200.0, 1_647_702_000] // 12 and 19 March 2022

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: "PastVisitSearchTests"))
        defaults.removePersistentDomain(forName: "PastVisitSearchTests")
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: "PastVisitSearchTests")
    }

    private var atAnfield: [PhotoPlace] {
        let place = stadiumData.first { $0.id == 1083 }!.coordinates
        return days.map { PhotoPlace(id: "\($0)", date: Date(timeIntervalSince1970: $0), latitude: place.latitude, longitude: place.longitude) }
    }

    private func search(_ source: FakePhotos, logged: Set<String> = []) async -> PastVisitSearch {
        let search = PastVisitSearch(source: source, defaults: defaults)
        await search.start(stadiums: stadiumData, logged: logged)
        return search
    }

    func testAccess() async {
        for (before, answer, state, isLimited) in [
            (PhotoAccess.all, PhotoAccess.refused, PastVisitSearch.State.finished, false), // Already allowed, so it isn't asked again.
            (.some, .refused, .finished, true),
            (.refused, .all, .refused, false),
            (.notAsked, .all, .finished, false),
            (.notAsked, .some, .finished, true),
            (.notAsked, .refused, .refused, false),
        ] {
            let search = await search(FakePhotos(before: before, answer: answer, photos: atAnfield))
            XCTAssertEqual(search.state, state, "\(before), \(answer)")
            XCTAssertEqual(search.isLimited, isLimited, "\(before), \(answer)")
            XCTAssertEqual(search.suggestions.count, state == .finished ? 2 : 0, "\(before), \(answer)")
        }
    }

    func testLoggedDaysAreLeftOut() async {
        let search = await search(FakePhotos(photos: atAnfield), logged: ["1083 2022-03-12"])
        XCTAssertEqual(search.suggestions.map(\.day), ["2022-03-19"])
        search.update(logged: ["1083 2022-03-12", "1083 2022-03-19"])
        XCTAssertEqual(search.suggestions, [])
    }

    func testNotAVisitIsRemembered() async throws {
        let first = await search(FakePhotos(photos: atAnfield))
        first.hide(try XCTUnwrap(first.suggestions.first))
        XCTAssertEqual(first.suggestions.map(\.day), ["2022-03-12"])
        let second = await search(FakePhotos(photos: atAnfield))
        XCTAssertEqual(second.suggestions.map(\.day), ["2022-03-12"])
    }

    func testAnEmptyLibrary() async {
        let search = await search(FakePhotos())
        XCTAssertEqual(search.state, .finished)
        XCTAssertEqual(search.suggestions, [])
    }

    func testCancelling() async throws {
        let search = PastVisitSearch(source: FakePhotos(photos: atAnfield, isEndless: true), defaults: defaults)
        let task = Task { await search.start(stadiums: stadiumData, logged: []) }
        while search.state != .searching(1) { try await Task.sleep(for: .milliseconds(5)) }
        task.cancel()
        await task.value
        XCTAssertEqual(search.state, .notStarted)
        XCTAssertEqual(search.suggestions, [])
    }
}

/// Adding chosen visits to the log.
@MainActor
class AddingPastVisitsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var userData: UserData!
    private var log: VisitLog!
    private let anfield = 1083, deanCourt = 1074

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: "AddingPastVisitsTests"))
        defaults.removePersistentDomain(forName: "AddingPastVisitsTests")
        userData = UserData(storage: FavouritesStorage(defaults: defaults))
        log = try VisitLog(userData: userData, configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: "AddingPastVisitsTests")
    }

    private func found(_ id: Int, _ day: String) -> PastVisit {
        PastVisit(stadiumID: id, day: day, photoIDs: ["photo"], isOftenNearby: false)
    }

    private func days(_ id: Int) -> [String] {
        log.visits(to: id).map { $0.date.map { PastVisitFinder.day(of: $0, in: .current) } ?? "none" }
    }

    private func want(_ id: Int) throws {
        userData.toggleWantToVisit(try XCTUnwrap(userData.stadiums.first { $0.id == id }))
    }

    func testAddingMarksTheGroundAndTakesItOffWantToVisit() throws {
        try want(anfield)
        try log.addPastVisits([found(anfield, "2022-03-12"), found(anfield, "2023-05-01"), found(deanCourt, "2021-01-02")])
        XCTAssertEqual(days(anfield), ["2023-05-01", "2022-03-12"])
        XCTAssertEqual(userData.favouriteIDs, [anfield, deanCourt])
        XCTAssertEqual(userData.wantToVisitIDs, [])
        XCTAssertTrue(log.visits.allSatisfy { $0.isQuick && $0.homeTeam.isEmpty && ($0.photos ?? []).isEmpty }, "A date and nothing else")
    }

    func testAnUndatedVisitGetsTheEarliestDate() throws {
        log.markVisited(stadiumID: anfield)
        let id = log.visits[0].id
        try log.addPastVisits([found(anfield, "2023-05-01"), found(anfield, "2022-03-12")])
        XCTAssertEqual(days(anfield), ["2023-05-01", "2022-03-12"])
        XCTAssertEqual(log.visits.last?.id, id)
    }

    func testAReturnTripStaysOnWantToVisit() throws {
        log.markVisited(stadiumID: anfield)
        try want(anfield)
        try log.addPastVisits([found(anfield, "2022-03-12")])
        XCTAssertEqual(userData.wantToVisitIDs, [anfield])
    }

    func testADayInTheLogIsNotAddedTwice() throws {
        try log.addPastVisits([found(anfield, "2022-03-12")])
        XCTAssertEqual(log.loggedDays, ["\(anfield) 2022-03-12"])
        try log.addPastVisits([found(anfield, "2022-03-12")])
        XCTAssertEqual(days(anfield), ["2022-03-12"])
    }

    func testAVisitWithDetailsButNoDateIsLeftAlone() throws {
        let stadium = try XCTUnwrap(userData.stadiums.first { $0.id == anfield })
        var details = VisitDetails(Visit(stadiumID: anfield), at: stadium)
        details.note = "With Dad"
        try log.add(details, to: stadium)
        try log.addPastVisits([found(anfield, "2022-03-12")])
        XCTAssertEqual(days(anfield), ["2022-03-12", "none"])
    }
}
