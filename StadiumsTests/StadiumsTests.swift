//
//  StadiumsTests.swift
//  StadiumsTests
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// These tests record how the app behaves today, so later changes can't alter it by accident.
// Where today's behaviour is a known bug, the test says so. Update it when the bug is fixed.

import XCTest
import SwiftUI
import CoreLocation
import CloudKit
import SwiftData
import UserNotifications
@testable import Stadiums

// MARK: - Stadium data

@MainActor
class StadiumDataTests: XCTestCase {

    func testAllStadiumsLoadWithUniqueIDs() {
        XCTAssertEqual(stadiumData.count, 93)
        XCTAssertEqual(Set(stadiumData.map(\.id)).count, 93)
        // Favourites are matched by name today, so names must be unique too.
        XCTAssertEqual(Set(stadiumData.map(\.name)).count, 93)
    }

    func testUnreadableStadiumsAreSkippedAndTheRestAreKept() throws {
        let file = try XCTUnwrap(Bundle.main.url(forResource: "stadiumData", withExtension: "json"))
        var contents = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var records = try XCTUnwrap(contents["stadiums"] as? [[String: Any]])
        records[0]["category"] = "National League"
        records[1]["name"] = nil
        contents["stadiums"] = records
        let release = StadiumRelease(bundledData: try JSONSerialization.data(withJSONObject: contents))
        XCTAssertEqual(release.stadiums, Array(stadiumData.dropFirst(2)))
        XCTAssertEqual(release.version, StadiumRelease.bundled.version)
        XCTAssertEqual(StadiumRelease(bundledData: Data("not JSON".utf8)).stadiums, [])
    }

    func testStadiumsPerLeague() {
        let counts = Dictionary(grouping: stadiumData, by: \.category).mapValues(\.count)
        XCTAssertEqual(counts, [.international: 1, .premierleague: 20, .championship: 24, .leagueone: 24, .leaguetwo: 24])
    }

    func testEveryStadiumHasAPhotoInTheiPhoneApp() throws {
        XCTAssertEqual(try missingPhotos(in: Bundle.main.bundleURL), [])
    }

    func testEveryStadiumHasAPhotoInTheWatchApp() throws {
        let watchApp = Bundle.main.bundleURL
            .appendingPathComponent("Watch/WatchStadiums.app")
        XCTAssertEqual(try missingPhotos(in: watchApp), [])
    }

    func testLargerPhotosBelongToAStadiumAndAreLargerOnlyOnTheiPhone() throws {
        let folder = try XCTUnwrap(Bundle.main.url(forResource: "LargePhotos", withExtension: nil))
        let larger = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(larger.count, 71)
        let names = Set(stadiumData.map(\.imageName))
        for file in larger {
            let name = file.deletingPathExtension().lastPathComponent
            XCTAssertTrue(names.contains(name), "\(name) isn't a stadium's photo")
            let photo = try XCTUnwrap(ImageStore.loadImage(at: file, size: .large), name)
            XCTAssertGreaterThan(photo.width, 1000, name)
        }
        let watchApp = Bundle.main.bundleURL.appendingPathComponent("Watch/WatchStadiums.app/LargePhotos")
        XCTAssertFalse(FileManager.default.fileExists(atPath: watchApp.path))
    }

    func testMissingPhotoShowsAPlaceholderInsteadOfCrashing() {
        let missing = URL(filePath: "/no such photo.jpg")
        XCTAssertNil(ImageStore.loadImage(at: missing, size: .large))
        _ = ImageStore.shared.image(at: missing, size: .large, label: "No photo")
        _ = ImageStore.shared.image(at: nil, size: .large, label: "No photo")
    }

    func testPhotosAreLoadedNoBiggerThanNeeded() throws {
        let wembley = try XCTUnwrap(Bundle.main.url(forResource: "wembley", withExtension: "jpg"))
        for size in [PhotoSize.small, .medium] {
            let photo = try XCTUnwrap(ImageStore.loadImage(at: wembley, size: size))
            XCTAssertEqual(photo.width, size.rawValue)
            XCTAssertEqual(photo.height, size.rawValue)
        }
    }

    func testEveryStadiumIsInEnglandOrWales() {
        let outside = stadiumData.filter {
            let place = $0.locationCoordinate
            return !(49.8...55.9).contains(place.latitude) || !(-5.8...1.8).contains(place.longitude)
        }
        XCTAssertEqual(outside.map(\.name), [])
    }

    func testCorrectedLocations() throws {
        let expected = [1101: (51.39, 0.0211), 1024: (53.5136, -2.2767), 1035: (52.4481, -1.4956)]
        for (id, place) in expected {
            let found = try XCTUnwrap(stadiumData.first { $0.id == id }).locationCoordinate
            XCTAssertEqual(found.latitude, place.0, accuracy: 0.001, "\(id)")
            XCTAssertEqual(found.longitude, place.1, accuracy: 0.001, "\(id)")
        }
    }

    func testEveryStadiumHasAMapPin() {
        let grounds = stadiumData.map { MapGround(stadium: $0, status: .notVisited) }
        XCTAssertEqual(CountryMap.pins(for: grounds).map(\.title), stadiumData.map(\.name))
    }

    func testGroupsOfPinsCountVisitedStadiums() {
        let visited = MapGround(stadium: stadiumData[0], status: .visited)
        let wanted = MapGround(stadium: stadiumData[1], status: .wantToVisit)
        XCTAssertEqual(GroupSummary([visited, wanted]).text, "1/2")
        XCTAssertTrue(GroupSummary([visited, wanted]).isWanted, "It gets a blue dot")
        XCTAssertTrue(GroupSummary([visited, wanted]).spokenText.hasSuffix(", 1 visited, one or more on your list"))
        XCTAssertFalse(GroupSummary([visited, wanted]).isComplete)
        XCTAssertEqual(GroupSummary([visited, visited]).spokenText, "2 grounds around \(stadiumData[0].name), all visited")
        XCTAssertFalse(GroupSummary([visited, visited]).isWanted)
    }

    func testMapFilterChoosesByLeagueAndVisit() throws {
        let premier = try XCTUnwrap(stadiumData.first { $0.category == .premierleague })
        let visited = MapGround(stadium: premier, status: .visited, wantsToReturn: true)
        XCTAssertTrue(MapFilter().includes(visited))
        XCTAssertTrue(MapFilter(league: .premierleague, status: .visited).includes(visited))
        XCTAssertFalse(MapFilter(league: .leagueone).includes(visited))
        XCTAssertFalse(MapFilter(status: .notVisited).includes(visited))
        XCTAssertTrue(MapFilter(status: .wantToVisit).includes(visited), "They want to go back")
    }

    func testWhiteSymbolsStandOutOnEveryPin() {
        for status in VisitStatus.allCases {
            var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
            status.color.getRed(&red, green: &green, blue: &blue, alpha: nil)
            let light = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            let contrast = 1.05 / (0.2126 * light[0] + 0.7152 * light[1] + 0.0722 * light[2] + 0.05)
            XCTAssertGreaterThan(contrast, 4.5, status.name)
        }
    }

    func testSearchFindsStadiumsByNameClubOrPlace() {
        func names(_ search: String) -> [String] { stadiumData.filter { $0.matches(search) }.map(\.name) }
        XCTAssertEqual(names("").count, stadiumData.count)
        XCTAssertEqual(names("  ANFIELD "), ["Anfield"])
        XCTAssertEqual(names("st andrews"), ["St Andrew's"])
        XCTAssertEqual(names("everton fc"), ["Bramley-Moore Dock"])
        XCTAssertEqual(Set(names("merseyside")).isSuperset(of: ["Anfield", "Bramley-Moore Dock"]), true)
        XCTAssertEqual(names("anfield everton"), [], "Every word must match")
    }

    func testMapShowsEveryStadiumButNotTheRestOfEurope() throws {
        let region = try XCTUnwrap(CountryMap.region(for: stadiumData))
        func isShown(_ place: CLLocationCoordinate2D) -> Bool {
            abs(place.latitude - region.center.latitude) < region.span.latitudeDelta / 2
                && abs(place.longitude - region.center.longitude) < region.span.longitudeDelta / 2
        }
        for stadium in stadiumData { XCTAssertTrue(isShown(stadium.locationCoordinate), stadium.name) }
        XCTAssertFalse(isShown(CLLocationCoordinate2D(latitude: 48.86, longitude: 2.35)), "Paris")
        XCTAssertNil(CountryMap.region(for: []))
    }

    func testEveryWikipediaLinkIsAValidURL() {
        for stadium in stadiumData {
            XCTAssertEqual(URL(string: stadium.wikiLink)?.host, "en.wikipedia.org", stadium.name)
        }
    }

    /// Reads the data file inside a built app and returns the photos that app doesn't contain.
    private func missingPhotos(in app: URL) throws -> [String] {
        struct Contents: Decodable { let stadiums: [Record] }
        struct Record: Decodable { let imageName: String }
        let data = try Data(contentsOf: app.appendingPathComponent("stadiumData.json"))
        let records = try JSONDecoder().decode(Contents.self, from: data).stadiums
        XCTAssertEqual(records.count, 93)
        return records.map(\.imageName).filter {
            !FileManager.default.fileExists(atPath: app.appendingPathComponent("\($0).jpg").path)
        }.sorted()
    }
}

// MARK: - Favourites

@MainActor
class FavouritesTests: XCTestCase {
    private let suite = "FavouritesTests"
    private var defaults: UserDefaults!

    override func setUp() async throws {
        // A separate set of defaults, so the tests never touch real favourites.
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testStartsEmpty() {
        XCTAssertEqual(makeUserData().favourites, [])
    }

    func testAddReadBackAndRemove() throws {
        let userData = makeUserData()
        let anfield = try stadium(1083)
        let wembley = try stadium(1002)

        userData.toggleFavourite(anfield)
        userData.toggleFavourite(wembley)
        XCTAssertTrue(userData.isFavourite(anfield))
        XCTAssertEqual(Set(makeUserData().favourites), [anfield, wembley], "Should survive a relaunch")

        userData.toggleFavourite(anfield)
        XCTAssertFalse(userData.isFavourite(anfield))
        XCTAssertEqual(makeUserData().favourites, [wembley])
    }

    func testConvertsEveryFavouriteSavedByVersion2AndKeepsTheOldData() {
        defaults.set(SavedFavourites.version2, forKey: FavouritesStorage.oldKey)
        XCTAssertEqual(makeUserData().favouriteIDs, [1083, 1082, 1081, 1002])
        XCTAssertEqual(defaults.data(forKey: FavouritesStorage.oldKey), SavedFavourites.version2)
    }

    func testConvertsOnlyOnce() throws {
        defaults.set(SavedFavourites.version2, forKey: FavouritesStorage.oldKey)
        makeUserData().toggleFavourite(try stadium(1083))
        XCTAssertEqual(makeUserData().favouriteIDs, [1082, 1081, 1002], "A removed favourite must not come back")
    }

    /// Between 2020 and 2025 some IDs were given to a different ground.
    func testConvertsReusedIDsToTheGroundActuallyVisited() {
        let cases: [(Int, String, Int)] = [
            (1025, "Glanford Park", 2001), (1025, "Edgeley Park", 1025),
            (1030, "Kingsmeadow", 2002), (1030, "Plough Lane", 1030),
            (1016, "Moss Rose Ground", 2003), (1016, "Holker Street", 1016),
            (1035, "St Andrew's", 1052), (1035, "Coventry Building Society Arena", 1035),
            (1020, "PTS Academy Stadium", 1099), (1078, "Turf Moor", 1096),
            (1001, "Keepmoat Stadium", 1001), (1021, "Boundary Park", 1021),
        ]
        for (id, name, expected) in cases {
            let data = Data(#"[{"id": \#(id), "name": "\#(name)"}]"#.utf8)
            XCTAssertEqual(FavouritesStorage.convert(data), [expected], name)
        }
    }

    func testReservedIDsAreNeverUsedByAStadium() {
        XCTAssertTrue(Set(stadiumData.map(\.id)).isDisjoint(with: [
            2001, 2002, 2003, 1013, 1020, 1047, 1078, 1007, 1016, 1018, 1054, 1081, 1094,
        ]))
    }

    func testDamagedRecordIsSkippedAndTheRestAreKept() {
        let data = Data(#"[{"id": 1083, "name": "Anfield", "category": "National League"}, {"name": "No ID"}]"#.utf8)
        XCTAssertEqual(FavouritesStorage.convert(data), [1083])
    }

    func testUnreadableOldDataDoesNotCrashOrBlockALaterConversion() {
        defaults.set(Data("not JSON".utf8), forKey: FavouritesStorage.oldKey)
        XCTAssertEqual(makeUserData().favourites, [])
        XCTAssertNil(defaults.object(forKey: FavouritesStorage.key))
    }

    func testStadiumThatLeftTheDataIsKeptButNotCounted() throws {
        defaults.set([1013, 1083], forKey: FavouritesStorage.key)
        let userData = makeUserData()
        XCTAssertEqual(userData.favourites.map(\.id), [1083])
        userData.toggleFavourite(try stadium(1002))
        XCTAssertEqual(makeUserData().favouriteIDs, [1002, 1013, 1083])
    }

    func testVisitsToGroundsTheClubHasLeftAreSavedButNotCounted() throws {
        defaults.set([1054, 1081], forKey: FavouritesStorage.key) // Griffin Park and Goodison Park
        let userData = makeUserData()
        XCTAssertEqual(userData.favourites, [])
        let everton = try XCTUnwrap(stadiumData.first { $0.clubID == "everton" })
        let brentford = try XCTUnwrap(stadiumData.first { $0.clubID == "brentford" })
        XCTAssertFalse(userData.isFavourite(everton), "An old visit doesn't count for the new ground")
        XCTAssertFalse(userData.isFavourite(brentford))
        userData.toggleFavourite(everton)
        XCTAssertEqual(makeUserData().favouriteIDs, [1054, 1081, 1102])
    }

    func testOldVisitsToReturningGroundsCountAgain() {
        defaults.set([1021, 1044], forKey: FavouritesStorage.key)
        XCTAssertEqual(Set(makeUserData().favourites.map(\.name)), ["Boundary Park", "Spotland"])
    }

    func testMapPinsShowWhatHasBeenVisited() {
        let userData = UserData(storage: FavouritesStorage(defaults: defaults))
        let stadium = stadiumData[0]
        func ground() -> MapGround? { userData.mapGrounds.first { $0.stadium == stadium } }
        XCTAssertEqual(ground()?.statusText, "Not visited")
        userData.toggleWantToVisit(stadium)
        XCTAssertEqual(ground()?.status, .wantToVisit)
        userData.setVisited(true, stadiumID: stadium.id)
        XCTAssertEqual(ground()?.statusText, "Visited")
        userData.toggleWantToVisit(stadium)
        XCTAssertEqual(ground()?.status, .visited)
        XCTAssertEqual(ground()?.statusText, "Visited, want to return")
    }

    func testUsesTheStadiumsItIsGiven() throws {
        let wembley = try stadium(1002)
        let userData = UserData(stadiums: [wembley], storage: FavouritesStorage(defaults: defaults))
        userData.toggleFavourite(wembley)
        userData.toggleFavourite(try stadium(1083))
        XCTAssertEqual(userData.stadiums, [wembley])
        XCTAssertEqual(userData.favourites, [wembley])
    }

    private func makeUserData() -> UserData {
        UserData(storage: FavouritesStorage(defaults: defaults))
    }

    private func stadium(_ id: Int) throws -> Stadium {
        try XCTUnwrap(stadiumData.first { $0.id == id })
    }
}

// MARK: - Want to visit

@MainActor
class WantToVisitTests: XCTestCase {
    private let suite = "WantToVisitTests"
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testAddReadBackAndRemove() throws {
        let userData = relaunch()
        let anfield = try stadium(1083)
        XCTAssertEqual(userData.wantToVisit, [])

        userData.toggleWantToVisit(anfield)
        XCTAssertTrue(userData.wantsToVisit(anfield))
        XCTAssertEqual(relaunch().wantToVisit, [anfield], "Should survive a relaunch")

        userData.toggleWantToVisit(anfield)
        XCTAssertFalse(userData.wantsToVisit(anfield))
        XCTAssertEqual(relaunch().wantToVisit, [])
    }

    func testMarkingAsVisitedTakesAStadiumOffTheList() throws {
        let userData = relaunch()
        let anfield = try stadium(1083)
        let wembley = try stadium(1002)
        userData.toggleWantToVisit(anfield)
        userData.toggleWantToVisit(wembley)

        userData.toggleFavourite(anfield)
        XCTAssertEqual(userData.wantToVisit, [wembley])
        XCTAssertEqual(relaunch().wantToVisit, [wembley])
        XCTAssertEqual(relaunch().favourites, [anfield])

        userData.toggleFavourite(anfield)
        XCTAssertEqual(userData.wantToVisit, [wembley], "Undoing a visit doesn't put it back on the list")
    }

    func testAVisitedStadiumCanBeAddedForAReturnTripAndTheNextVisitTakesItOff() throws {
        let userData = relaunch()
        let anfield = try stadium(1083)
        userData.toggleFavourite(anfield)
        userData.toggleWantToVisit(anfield)
        XCTAssertEqual(relaunch().wantToVisit, [anfield])
        XCTAssertEqual(relaunch().favourites, [anfield])

        userData.setVisited(true, stadiumID: 1083)
        XCTAssertEqual(relaunch().wantToVisit, [])
        XCTAssertEqual(relaunch().favourites, [anfield])
    }

    func testExistingVisitsAreUntouchedByTheUpdate() throws {
        defaults.set([1013, 1083], forKey: "favouriteStadiumIDs")
        let userData = relaunch()
        XCTAssertEqual(userData.favouriteIDs, [1013, 1083])
        XCTAssertEqual(userData.wantToVisitIDs, [])
        userData.toggleWantToVisit(try stadium(1002))
        XCTAssertEqual(relaunch().favouriteIDs, [1013, 1083])
    }

    func testStadiumThatLeftTheDataIsKeptButNotShown() throws {
        defaults.set([1013, 1083], forKey: WantToVisitStorage.key)
        let userData = relaunch()
        XCTAssertEqual(userData.wantToVisit.map(\.id), [1083])
        userData.toggleWantToVisit(try stadium(1002))
        XCTAssertEqual(relaunch().wantToVisitIDs, [1002, 1013, 1083])
    }

    private func relaunch() -> UserData {
        UserData(storage: FavouritesStorage(defaults: defaults))
    }

    private func stadium(_ id: Int) throws -> Stadium {
        try XCTUnwrap(stadiumData.first { $0.id == id })
    }
}

// MARK: - Visit log

@MainActor
class VisitLogTests: XCTestCase {
    private let suite = "VisitLogTests"
    private var folder: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    func testExistingVisitsAreAddedOnceWithNoDate() throws {
        // 2001 is a ground that has left the data. That visit must survive too.
        defaults.set([1083, 1002, 2001], forKey: FavouritesStorage.key)
        _ = try launch()

        let log = try launch().log
        let visits = log.visits
        XCTAssertEqual(visits.map(\.stadiumID).sorted(), [1002, 1083, 2001])
        XCTAssertTrue(visits.allSatisfy { $0.date == nil && $0.isQuick })
        XCTAssertEqual(Set(visits.map(\.id)).count, 3)
    }

    func testLaunchingNeverLosesAVisitFromEitherPlace() throws {
        try launch().log.markVisited(stadiumID: 1083)
        defaults.set([1002], forKey: FavouritesStorage.key)
        let (userData, log) = try launch()
        XCTAssertEqual(userData.favouriteIDs, [1002, 1083])
        XCTAssertEqual(Set(log.visits.map(\.stadiumID)), [1002, 1083])
    }

    func testMarkingAndUnmarkingSurviveARelaunch() throws {
        let (userData, log) = try launch()
        userData.toggleWantToVisit(try XCTUnwrap(stadiumData.first { $0.id == 1083 }))
        log.markVisited(stadiumID: 1083)
        XCTAssertEqual(userData.favouriteIDs, [1083])
        XCTAssertEqual(userData.wantToVisitIDs, [])
        let relaunched = try launch().log
        XCTAssertEqual(relaunched.visits(to: 1083).count, 1)

        log.deleteAll(stadiumID: 1083)
        let again = try launch()
        XCTAssertEqual(again.log.visits.count, 0)
        XCTAssertEqual(again.userData.favouriteIDs, [])
    }

    func testMarkingOnTheWatchAddsAVisitWithThatDate() throws {
        let (userData, log) = try launch()
        let marked = Date(timeIntervalSince1970: 1_700_000_000)
        userData.merge(SavedVisits(visited: [1083, 1002], changed: [1083: marked]))
        XCTAssertEqual(log.visits.map(\.stadiumID), [1083, 1002])
        XCTAssertEqual(log.visits.map(\.date), [marked, nil])
        XCTAssertEqual(userData.detailedIDs, [])

        // Unmarked on the watch again.
        userData.merge(SavedVisits(visited: [1002], changed: [1083: marked + 1]))
        XCTAssertEqual(log.visits.map(\.stadiumID), [1002])
    }

    func testTheWatchCannotDeleteAVisitWithDetails() throws {
        let (userData, log) = try launch()
        log.markVisited(stadiumID: 1083)
        log.visits[0].note = "Great pie"
        log.visits[0].isQuick = false
        log.markVisited(stadiumID: 1083)
        XCTAssertEqual(userData.detailedIDs, [1083], "Tells the watch")

        var sent = 0
        userData.onVisitsChanged = { sent += 1 }
        userData.toggleWantToVisit(try XCTUnwrap(stadiumData.first { $0.id == 1083 }))
        // The watch's clock is a minute ahead.
        let watch = SavedVisits(wantToVisit: [1083], changed: [1083: .now + 60], wantToVisitChanged: [1083: .now + 60])
        userData.merge(watch)
        XCTAssertEqual(log.visits.map(\.note), ["Great pie"])
        let agreed = watch.merged(with: userData.savedVisits)
        XCTAssertEqual(agreed.visited, [1083], "The watch must accept it")
        XCTAssertEqual(agreed.wantToVisit, [1083], "A planned return trip is kept")
        XCTAssertGreaterThan(sent, 0, "The watch must be told to put it back")
    }

    func testLoggingAVisitSavesEverythingAndTakesItOffWantToVisit() throws {
        let (userData, log) = try launch()
        let anfield = try stadium(1083)
        userData.toggleWantToVisit(anfield)
        var details = VisitDetails(newVisitTo: anfield)
        details.awayTeam = " everton "
        details.homeScore = 2
        details.awayScore = 0
        details.companions = "Dad"
        details.note = "Freezing"
        try log.add(details, to: anfield)
        XCTAssertEqual(userData.wantToVisitIDs, [])

        let (relaunched, saved) = try launch()
        let visit = try XCTUnwrap(saved.visits.first)
        XCTAssertEqual(relaunched.favouriteIDs, [1083])
        XCTAssertEqual(visit.matchText, "Liverpool 2–0 everton")
        XCTAssertEqual(visit.homeClubID, "liverpool")
        XCTAssertEqual(visit.awayClubID, "everton", "Capitals and spaces don't matter")
        XCTAssertEqual([visit.companions, visit.note], ["Dad", "Freezing"])
        XCTAssertNotNil(visit.date)
        XCTAssertFalse(visit.isQuick)
    }

    func testTheFilledInHomeTeamAloneIsNotAMatch() throws {
        let log = try launch().log
        try log.add(VisitDetails(newVisitTo: stadium(1083)), to: stadium(1083))
        XCTAssertNil(log.visits[0].matchText)
        XCTAssertEqual(VisitDetails(log.visits[0], at: try stadium(1083)).homeTeam, "Liverpool", "Offered again when editing")
        XCTAssertEqual(try stadium(1002).homeTeam, "England")
    }

    func testNeutralGamesAndUnknownTeams() throws {
        let log = try launch().log
        var details = VisitDetails(newVisitTo: try stadium(1002))
        details.homeTeam = "Rovers"
        details.awayTeam = "Fulham"
        try log.add(details, to: stadium(1002))
        XCTAssertEqual(log.visits[0].matchText, "Rovers v Fulham")
        XCTAssertNil(log.visits[0].homeClubID)
        XCTAssertEqual(log.visits[0].awayClubID, "fulham")
    }

    func testSavingAnUntouchedFormLeavesAOneTapVisitAlone() throws {
        let (userData, log) = try launch()
        let anfield = try stadium(1083)
        log.markVisited(stadiumID: 1083)
        var details = VisitDetails(log.visits[0], at: anfield)
        try log.update(log.visits[0], with: details, at: anfield)
        XCTAssertFalse(log.hasDetails(stadiumID: 1083))

        details.note = "Great pie"
        try log.update(log.visits[0], with: details, at: anfield)
        XCTAssertTrue(log.hasDetails(stadiumID: 1083))
        XCTAssertEqual(userData.detailedIDs, [1083])
    }

    func testAStadiumStaysVisitedUntilItsLastVisitIsDeleted() throws {
        let (userData, log) = try launch()
        let anfield = try stadium(1083)
        log.markVisited(stadiumID: 1083)
        try log.add(VisitDetails(newVisitTo: anfield), to: anfield)
        XCTAssertNotNil(log.visits[0].date, "Those with a date come first")
        XCTAssertNil(log.visits[1].date)

        try log.delete(log.visits[0])
        XCTAssertEqual(userData.favouriteIDs, [1083])
        try log.delete(log.visits[0])
        XCTAssertEqual(userData.favouriteIDs, [])
    }

    func testPhotosAreSavedInOrderRemovedAndDeletedWithTheirVisit() throws {
        let anfield = try stadium(1083)
        let photos = (1...3).map { DraftPhoto(data: Data([UInt8($0)])) }
        var log = try launch().log
        var details = VisitDetails(newVisitTo: anfield)
        details.photos = photos
        try log.add(details, to: anfield)

        log = try launch().log
        XCTAssertEqual(log.visits[0].sortedPhotos.map(\.data), photos.map(\.data))

        details = VisitDetails(log.visits[0], at: anfield)
        XCTAssertEqual(details.photos, photos)
        details.photos.remove(at: 1)
        details.photos.append(DraftPhoto(data: Data([4])))
        try log.update(log.visits[0], with: details, at: anfield)
        log = try launch().log
        XCTAssertEqual(log.visits[0].sortedPhotos.map(\.data), [Data([1]), Data([3]), Data([4])])
        XCTAssertEqual(try photoCount(), 3)

        try log.delete(log.visits[0])
        XCTAssertEqual(try photoCount(), 0, "No photo is left behind")
    }

    func testPhotosAreShrunkTurnedUprightAndLoseTheirLocation() async throws {
        // A sideways photo with a location, as a phone takes them.
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 1000), format: {
            let format = UIGraphicsImageRendererFormat(); format.scale = 2; return format
        }()).image { $0.fill(CGRect(x: 0, y: 0, width: 1500, height: 1000)) }
        let original = NSMutableData()
        let file = try XCTUnwrap(CGImageDestinationCreateWithData(original, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(file, try XCTUnwrap(picture.cgImage), [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 53.43, kCGImagePropertyGPSLatitudeRef: "N"]
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(file))
        XCTAssertNotNil(try properties(of: original as Data)[kCGImagePropertyGPSDictionary], "The test photo needs a location")

        let result = await VisitPhotoStore.prepared(original as Data)
        let saved = try properties(of: XCTUnwrap(result))
        XCTAssertNil(saved[kCGImagePropertyGPSDictionary])
        XCTAssertEqual(saved[kCGImagePropertyPixelHeight] as? Int, 2048)
        XCTAssertLessThan(try XCTUnwrap(saved[kCGImagePropertyPixelWidth] as? Int), 2048)
        let unreadable = await VisitPhotoStore.prepared(Data("not a photo".utf8))
        XCTAssertNil(unreadable)
    }

    private func properties(of photo: Data) throws -> [CFString: Any] {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(photo as CFData, nil))
        return try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func photoCount() throws -> Int {
        let container = try ModelContainer(for: Visit.self, configurations: ModelConfiguration(url: file, cloudKitDatabase: .none))
        return try container.mainContext.fetchCount(FetchDescriptor<VisitPhoto>())
    }

    func testJournalGroupsBySeasonWithUnknownDatesLast() throws {
        let log = try launch().log
        func add(_ year: Int, _ month: Int, _ day: Int) throws {
            var details = VisitDetails(newVisitTo: try stadium(1083))
            details.date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 15))
            try log.add(details, to: stadium(1083))
        }
        log.markVisited(stadiumID: 1002)
        try add(1999, 12, 26)
        try add(2026, 6, 30)
        try add(2026, 7, 1)
        try add(2025, 8, 16)
        let seasons = Visit.seasons(in: log.visits)
        XCTAssertEqual(seasons.map(\.name), ["2026–27", "2025–26", "1999–00", "Date unknown"])
        XCTAssertEqual(seasons.map(\.visits.count), [1, 2, 1, 1])
    }

    func testJournalSearchAndTeams() throws {
        let log = try launch().log
        for away in ["York City", "york city", "Fulham"] {
            var details = VisitDetails(newVisitTo: try stadium(1083))
            details.awayTeam = away
            details.companions = "Zoë"
            try log.add(details, to: stadium(1083))
        }
        XCTAssertEqual(Visit.teams(in: log.visits).map(\.key), ["fulham", "liverpool", Club.all(in: stadiumData).first { $0.name == "York City" }?.id ?? "york city"],
                       "However it's typed, a team is listed once")
        let visit = try XCTUnwrap(log.visits.first { $0.awayTeam == "Fulham" })
        XCTAssertTrue(visit.matches("zoe fulham", stadiumName: "Anfield"))
        XCTAssertTrue(visit.matches("anfield", stadiumName: "Anfield"))
        XCTAssertTrue(visit.matches("", stadiumName: "Anfield"))
        XCTAssertFalse(visit.matches("york", stadiumName: "Anfield"))
    }

    private func stadium(_ id: Int) throws -> Stadium {
        try XCTUnwrap(stadiumData.first { $0.id == id })
    }

    func testVersion2FavouritesReachTheLogAndStaySaved() throws {
        defaults.set(Data(#"[{"id": 1020, "name": "PTS Academy Stadium"}, {"id": 1083, "name": "Anfield"}]"#.utf8),
                     forKey: FavouritesStorage.oldKey)
        let log = try launch().log
        XCTAssertEqual(log.visits.map(\.stadiumID).sorted(), [1083, 1099])
        XCTAssertEqual(defaults.array(forKey: FavouritesStorage.key) as? [Int], [1083, 1099])
        XCTAssertNotNil(defaults.data(forKey: FavouritesStorage.oldKey))
    }

    func testADamagedLogFailsWithoutTouchingTheSavedList() throws {
        defaults.set([1083], forKey: FavouritesStorage.key)
        try Data("not a database".utf8).write(to: file)
        XCTAssertThrowsError(try launch())
        XCTAssertEqual(defaults.array(forKey: FavouritesStorage.key) as? [Int], [1083])
    }

    /// Syncing visits through iCloud later needs every property to be optional or have a default, and none to be unique.
    func testRecordIsReadyForICloudButDoesNotUseItYet() throws {
        let entities = Schema([Visit.self]).entities
        let visit = try XCTUnwrap(entities.first { $0.name == "Visit" })
        let photo = try XCTUnwrap(entities.first { $0.name == "VisitPhoto" })
        for relationship in Array(visit.relationships) + Array(photo.relationships) { XCTAssertTrue(relationship.isOptional) }
        XCTAssertEqual(visit.attributes.count, 14)
        for attribute in Array(visit.attributes) + Array(photo.attributes) {
            XCTAssertTrue(attribute.isOptional || attribute.defaultValue != nil, "\(attribute.name) needs a default")
            XCTAssertFalse(attribute.isUnique, "\(attribute.name) can't be unique")
        }
        XCTAssertNil(VisitLog.standard.cloudKitContainerIdentifier)
    }

    private var file: URL { folder.appending(path: "Visits.store") }

    /// Opens everything again from what's saved, as at the next launch.
    /// Keep the log in a variable: using a visit after its log has gone crashes.
    private func launch() throws -> (userData: UserData, log: VisitLog) {
        let userData = UserData(storage: FavouritesStorage(defaults: defaults))
        let log = try VisitLog(userData: userData, configuration: ModelConfiguration(url: file, cloudKitDatabase: .none))
        return (userData, log)
    }
}

// MARK: - Syncing visits between iPhone and Apple Watch

@MainActor
class SavedVisitsTests: XCTestCase {
    private let early = Date(timeIntervalSince1970: 1000), late = Date(timeIntervalSince1970: 2000)

    func testFirstSyncKeepsEverythingFromBothDevices() {
        let phone = SavedVisits(visited: [1, 2], wantToVisit: [3, 4])
        let watch = SavedVisits(visited: [3, 5], wantToVisit: [6])
        check(phone, watch, SavedVisits(visited: [1, 2, 3, 5], wantToVisit: [4, 6]))
    }

    func testLatestChangeWins() {
        let visited = SavedVisits(visited: [1], changed: [1: early])
        let removed = SavedVisits(changed: [1: late])
        check(visited, removed, removed)
        // A visit saved before syncing existed doesn't come back once it's been removed.
        check(SavedVisits(visited: [1]), removed, removed)
        let wanted = SavedVisits(wantToVisit: [1], wantToVisitChanged: [1: early])
        let unwanted = SavedVisits(wantToVisitChanged: [1: late])
        check(wanted, unwanted, unwanted)
    }

    func testAVisitTakesAStadiumOffTheListUnlessItWasAddedLater() {
        check(SavedVisits(visited: [1], changed: [1: late]), SavedVisits(wantToVisit: [1], wantToVisitChanged: [1: early]),
              SavedVisits(visited: [1], changed: [1: late], wantToVisitChanged: [1: early]))
        check(SavedVisits(visited: [1], changed: [1: early]), SavedVisits(wantToVisit: [1], wantToVisitChanged: [1: late]),
              SavedVisits(visited: [1], wantToVisit: [1], changed: [1: early], wantToVisitChanged: [1: late]))
    }

    func testChangesToDifferentStadiumsAreBothKept() {
        check(SavedVisits(visited: [1], changed: [1: early]), SavedVisits(wantToVisit: [2], wantToVisitChanged: [2: late]),
              SavedVisits(visited: [1], wantToVisit: [2], changed: [1: early], wantToVisitChanged: [2: late]))
    }

    func testSurvivesBeingSent() throws {
        let visits = SavedVisits(visited: [1], wantToVisit: [2], changed: [1: .now, 3: early], wantToVisitChanged: [2: .now])
        XCTAssertEqual(try JSONDecoder().decode(SavedVisits.self, from: JSONEncoder().encode(visits)), visits)
    }

    func testMergingIsSavedAndOnlyTheUsersOwnChangesAreSent() throws {
        let suite = "SavedVisitsTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }
        let anfield = try XCTUnwrap(stadiumData.first { $0.id == 1083 })

        let userData = relaunch()
        var sent = 0
        userData.onVisitsChanged = { sent += 1 }
        userData.toggleWantToVisit(anfield)
        userData.toggleFavourite(anfield)
        XCTAssertEqual(sent, 2)

        userData.merge(SavedVisits(visited: [1002, 1013], wantToVisit: [1083, 1084]))
        XCTAssertEqual(sent, 2)
        XCTAssertEqual(userData.favouriteIDs, [1002, 1013, 1083], "The dated visit beats the undated Want to visit")
        XCTAssertEqual(userData.wantToVisitIDs, [1084])
        XCTAssertEqual(relaunch().savedVisits, userData.savedVisits)

        userData.toggleFavourite(anfield)
        userData.merge(SavedVisits(visited: [1083], changed: [1083: early]))
        XCTAssertFalse(relaunch().isFavourite(anfield), "An older visit doesn't undo a removal")
    }

    /// Both devices must reach the same answer, whichever one works it out, and then stop.
    private func check(_ a: SavedVisits, _ b: SavedVisits, _ expected: SavedVisits, line: UInt = #line) {
        XCTAssertEqual(a.merged(with: b), expected, line: line)
        XCTAssertEqual(b.merged(with: a), expected, line: line)
        XCTAssertEqual(expected.merged(with: a), expected, line: line)
        XCTAssertEqual(expected.merged(with: b), expected, line: line)
    }
}

// MARK: - Profile

@MainActor
class ProfileTests: XCTestCase {
    func testNameIsSaved() throws {
        let suite = "ProfileTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }

        XCTAssertEqual(relaunch().profile.fanname, "Football fan")
        relaunch().profile.fanname = "Groundhopper"
        XCTAssertEqual(relaunch().profile.fanname, "Groundhopper")
    }
}

// MARK: - Stadium alerts

@MainActor
class RefresherTests: XCTestCase {
    /// Counts how often a screen refreshes in a short time, without the app being reopened.
    private func refreshes(staysOpen: Bool, when action: () -> Void = {}, interval: Duration = .milliseconds(20)) async throws -> Int {
        var count = 0
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Text("Test").modifier(Refresher(staysOpen: staysOpen, interval: interval) { count += 1 }))
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))
        action()
        return count
    }

    func testAWindowLeftOpenKeepsRefreshing() async throws {
        let onMac = try await refreshes(staysOpen: true)
        XCTAssertGreaterThan(onMac, 1)
        let elsewhere = try await refreshes(staysOpen: false)
        XCTAssertEqual(elsewhere, 0)
    }

    func testComingBackToAnOpenWindowRefreshes() async throws {
        let comeBack = { NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil) }
        let onMac = try await refreshes(staysOpen: true, when: comeBack, interval: .seconds(60))
        XCTAssertEqual(onMac, 1)
        let elsewhere = try await refreshes(staysOpen: false, when: comeBack, interval: .seconds(60))
        XCTAssertEqual(elsewhere, 0)
    }
}

@MainActor
class StadiumAlertsTests: XCTestCase {
    func testAppHasLocationPermissionText() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") as? String,
                       "Stadiums uses your location to alert you when you're near a football stadium you want to visit.")
    }

    func testNotificationsAreOffUntilChosenAndTheChoiceIsSaved() throws {
        let suite = "StadiumAlertsTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }

        XCTAssertFalse(relaunch().profile.notificationPreference)
        relaunch().profile.notificationPreference = true
        XCTAssertTrue(relaunch().profile.notificationPreference)
        relaunch().profile.notificationPreference = false
        XCTAssertFalse(relaunch().profile.notificationPreference)
    }

    func testWatchesTheTwentyNearestStadiumsClosestFirst() {
        let liverpool = CLLocation(latitude: 53.4308, longitude: -2.9608)
        let nearest = StadiumAlerts.nearestStadiums(to: liverpool, in: stadiumData)
        XCTAssertEqual(nearest.count, 20)
        XCTAssertEqual(nearest.prefix(2).map(\.id), [1083, 1102], "Anfield, then Bramley-Moore Dock")
        XCTAssertFalse(nearest.contains { $0.id == 1002 }, "Wembley is too far away")
    }

    func testDoesNothingUntilTurnedOn() {
        let (alerts, scheduler, location) = makeAlerts()
        alerts.refresh()
        XCTAssertFalse(scheduler.askedPermission)
        XCTAssertFalse(location.askedAccess)
        XCTAssertEqual(alerts.status, .off)
    }

    func testTurningOnAsksThenWatchesNearestAndTurningOffCancelsAll() {
        let (alerts, scheduler, location) = makeAlerts()
        alerts.setEnabled(true)
        XCTAssertTrue(location.askedAccess)
        XCTAssertEqual(alerts.status, .off, "Not on until location is allowed")

        location.answer(.allowed)
        XCTAssertEqual(alerts.status, .on)
        location.onLocation(CLLocation(latitude: 53.4308, longitude: -2.9608))
        XCTAssertEqual(scheduler.pending.count, 20)
        XCTAssertTrue(scheduler.pending.contains("stadium-1083"))

        // Travelling to London and reopening the app swaps the stadiums.
        alerts.refresh()
        location.onLocation(CLLocation(latitude: 51.5563, longitude: -0.2794))
        XCTAssertEqual(scheduler.pending.count, 20)
        XCTAssertTrue(scheduler.pending.contains("stadium-1002"))
        XCTAssertFalse(scheduler.pending.contains("stadium-1083"))

        alerts.setEnabled(false)
        XCTAssertEqual(scheduler.pending, [])
        XCTAssertEqual(alerts.status, .off)
        location.onLocation(CLLocation(latitude: 51.5563, longitude: -0.2794))
        XCTAssertEqual(scheduler.pending, [], "A late location must not turn alerts back on")
    }

    func testWatchesOnlyStadiumsOnTheListAndCancelsRemovedOnesAtOnce() {
        let (alerts, scheduler, location) = makeAlerts(wantToVisit: [1083, 1002])
        alerts.setEnabled(true)
        location.answer(.allowed)
        location.onLocation(CLLocation(latitude: 53.4308, longitude: -2.9608))
        XCTAssertEqual(scheduler.pending, ["stadium-1083", "stadium-1002"])

        // Visited or removed. No new location has arrived yet.
        alerts.setWantToVisit(stadiumData.filter { $0.id == 1002 })
        XCTAssertEqual(scheduler.pending, ["stadium-1002"])

        alerts.setWantToVisit(stadiumData.filter { [1002, 1102].contains($0.id) })
        location.onLocation(CLLocation(latitude: 53.4308, longitude: -2.9608))
        XCTAssertEqual(scheduler.pending, ["stadium-1002", "stadium-1102"])
    }

    func testAlertsForGroundsThatLeftTheDataAreCancelled() {
        let (alerts, scheduler, _) = makeAlerts()
        XCTAssertTrue(Set(StadiumAlerts.departedIDs).isDisjoint(with: stadiumData.map(\.id)))
        scheduler.pending = ["stadium-1081", "stadium-1054", "stadium-1083"]
        alerts.setEnabled(false)
        XCTAssertEqual(scheduler.pending, [])
    }

    func testDownloadedStadiumsCancelAlertsThatLeftOrChangedAndSetThemUpAgain() throws {
        let (alerts, scheduler, location) = makeAlerts(wantToVisit: [1083, 1002, 1102])
        let anfieldPlace = CLLocation(latitude: 53.4308, longitude: -2.9608)
        alerts.setEnabled(true)
        location.answer(.allowed)
        location.onLocation(anfieldPlace)
        XCTAssertEqual(scheduler.pending, ["stadium-1083", "stadium-1002", "stadium-1102"])

        // Everton's ground leaves, Wembley's name changes and Anfield stays the same.
        var new = stadiumData.filter { $0.id != 1102 }
        let wembley = try XCTUnwrap(new.firstIndex { $0.id == 1002 })
        new[wembley].name = "New Wembley"
        alerts.setStadiums(new, wantToVisit: new.filter { [1083, 1002].contains($0.id) })
        XCTAssertEqual(scheduler.pending, ["stadium-1083"], "Cancelled at once, before a new location arrives")

        location.onLocation(anfieldPlace)
        XCTAssertEqual(scheduler.pending, ["stadium-1083", "stadium-1002"])
    }

    func testAlertForAGroundOnlyInADownloadIsCancelledWhenItLeaves() throws {
        let (alerts, scheduler, location) = makeAlerts(wantToVisit: [])
        location.access = .allowed
        alerts.setEnabled(true)
        var ground = try XCTUnwrap(stadiumData.first)
        ground.id = 1999
        alerts.setStadiums(stadiumData + [ground], wantToVisit: [ground])
        location.onLocation(CLLocation(latitude: 51.5, longitude: -0.1))
        XCTAssertEqual(scheduler.pending, ["stadium-1999"])
        alerts.setStadiums(stadiumData, wantToVisit: [])
        XCTAssertEqual(scheduler.pending, [])
    }

    func testDownloadedStadiumsDoNothingWhileAlertsAreOff() {
        let (alerts, scheduler, location) = makeAlerts()
        alerts.setStadiums(stadiumData, wantToVisit: stadiumData)
        XCTAssertFalse(scheduler.askedPermission)
        XCTAssertFalse(location.askedAccess)
        XCTAssertEqual(scheduler.pending, [])
    }

    func testEmptyListWatchesNothingAndClearsAlertsFromEarlierVersions() {
        let (alerts, scheduler, location) = makeAlerts(wantToVisit: [])
        scheduler.pending = ["stadium-1083", "stadium-1002"]
        location.access = .allowed
        alerts.setEnabled(true)
        XCTAssertEqual(alerts.status, .on)
        XCTAssertEqual(scheduler.pending, [])
        XCTAssertFalse(location.askedLocation)
    }

    func testChangingTheListWhileOffDoesNothing() {
        let (alerts, scheduler, location) = makeAlerts(wantToVisit: [])
        alerts.setWantToVisit(stadiumData)
        XCTAssertFalse(scheduler.askedPermission)
        XCTAssertFalse(location.askedAccess)
        XCTAssertEqual(scheduler.pending, [])
    }

    func testAMacNeverAsksForPermissionAndClearsAnyAlerts() {
        let (alerts, scheduler, location) = makeAlerts(isAvailable: false)
        scheduler.pending = ["stadium-1083"]
        location.access = .allowed
        // The choice could have been saved before the setting was hidden.
        alerts.setEnabled(true)
        alerts.refresh()
        XCTAssertEqual(alerts.status, .off)
        XCTAssertFalse(scheduler.askedPermission)
        XCTAssertFalse(location.askedLocation)
        XCTAssertEqual(scheduler.pending, [])
    }

    func testRefusedNotificationsTurnTheSwitchOff() {
        let (alerts, scheduler, location) = makeAlerts()
        scheduler.granted = false
        checkRefusal(alerts) { alerts.setEnabled(true) }
        XCTAssertFalse(location.askedAccess)
    }

    func testRefusedLocationTurnsTheSwitchOff() {
        let (alerts, _, location) = makeAlerts()
        alerts.setEnabled(true)
        checkRefusal(alerts) { location.answer(.refused) }
    }

    func testPermissionRemovedLaterCancelsAlerts() {
        let (alerts, scheduler, location) = makeAlerts()
        alerts.setEnabled(true)
        location.answer(.allowed)
        location.onLocation(CLLocation(latitude: 53.4308, longitude: -2.9608))
        location.access = .refused
        checkRefusal(alerts) { alerts.refresh() }
        XCTAssertEqual(scheduler.pending, [])
    }

    private func checkRefusal(_ alerts: StadiumAlerts, line: UInt = #line, when action: () -> Void) {
        var switchedOff = 0
        alerts.onRefused = { [weak alerts] in
            switchedOff += 1
            alerts?.setEnabled(false) // What the app does when the switch goes off
        }
        action()
        XCTAssertEqual(switchedOff, 1, line: line)
        XCTAssertEqual(alerts.status, .refused, "Should still explain why", line: line)
    }

    /// Every stadium is on the list unless a test says otherwise.
    private func makeAlerts(wantToVisit ids: [Int]? = nil, isAvailable: Bool = true) -> (StadiumAlerts, FakeScheduler, FakeLocation) {
        let scheduler = FakeScheduler()
        let location = FakeLocation()
        let alerts = StadiumAlerts(stadiums: stadiumData, scheduler: scheduler, location: location, isAvailable: isAvailable)
        alerts.setWantToVisit(stadiumData.filter { ids?.contains($0.id) ?? true })
        return (alerts, scheduler, location)
    }

    private class FakeScheduler: AlertScheduler {
        var granted = true
        var askedPermission = false
        var pending: Set<String> = []
        func requestPermission(_ completion: @escaping @MainActor (Bool) -> Void) { askedPermission = true; completion(granted) }
        func add(_ request: UNNotificationRequest) { pending.insert(request.identifier) }
        func remove(identifiers: [String]) { pending.subtract(identifiers) }
    }

    private class FakeLocation: LocationSource {
        var access = LocationAccess.notAsked
        var askedAccess = false
        var askedLocation = false
        var onAccessChange: () -> Void = {}
        var onLocation: (CLLocation) -> Void = { _ in }
        func requestAccess() { askedAccess = true }
        func requestLocation() { askedLocation = true }
        func answer(_ answer: LocationAccess) { access = answer; onAccessChange() }
    }

    func testAlertFiresOnceOnArrivingWithin500Metres() throws {
        let anfield = try XCTUnwrap(stadiumData.first { $0.id == 1083 })
        let request = StadiumAlerts.request(for: anfield)
        XCTAssertEqual(request.content.body, "You're near Anfield, home of Liverpool F.C.")

        let trigger = try XCTUnwrap(request.trigger as? UNLocationNotificationTrigger)
        let region = try XCTUnwrap(trigger.region as? CLCircularRegion)
        XCTAssertFalse(trigger.repeats)
        XCTAssertTrue(region.notifyOnEntry)
        XCTAssertFalse(region.notifyOnExit)
        XCTAssertEqual(region.radius, 500)
        XCTAssertEqual(region.center.latitude, anfield.locationCoordinate.latitude)
        XCTAssertEqual(region.center.longitude, anfield.locationCoordinate.longitude)
    }
}

// MARK: - Favourite club

@MainActor
class FavouriteClubTests: XCTestCase {
    private let suite = "FavouriteClubTests"
    private var defaults: UserDefaults!
    private var storage: FavouriteClubStorage { FavouriteClubStorage(defaults: defaults) }

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testPickerOffersEveryClubInTheData() {
        let clubs = Club.all(in: stadiumData)
        XCTAssertEqual(clubs.count, 92)
        XCTAssertEqual(Set(clubs.map(\.id)).count, 92)
        XCTAssertEqual(clubs.map(\.name), clubs.map(\.name).sorted())
        for name in ["Stevenage", "Stockport County", "Wrexham", "Bromley", "Chesterfield", "Notts County", "Bradford City"] {
            XCTAssertTrue(clubs.contains { $0.name == name }, name)
        }
    }

    func testDefaultsToDoncasterRoversAndSavesTheID() throws {
        XCTAssertEqual(storage.load(from: stadiumData).name, "Doncaster Rovers")
        XCTAssertTrue(Club.all(in: stadiumData).contains(.default), "The name and ID match the data")
        storage.save(try XCTUnwrap(Club.all(in: stadiumData).first { $0.name == "Everton" }))
        XCTAssertEqual(defaults.string(forKey: "favouriteClubID"), "everton")
        XCTAssertEqual(storage.load(from: stadiumData).name, "Everton")
    }

    /// Any of these may be saved on someone's phone.
    func testEveryClubSavedByVersion2IsConverted() {
        XCTAssertEqual(savedNames.count, 91)
        var converted: Set<String> = []
        for name in savedNames {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(name, forKey: "clubFav")
            let club = storage.load(from: stadiumData)
            if name != "Doncaster Rovers" { XCTAssertNotEqual(club, .default, name) }
            converted.insert(club.id)
        }
        XCTAssertEqual(converted.count, 91, "No two clubs should become the same one")
    }

    func testConvertsOldNamesToTheRightClub() {
        let cases = ["Wolves": "Wolverhampton Wanderers", "QPR": "Queens Park Rangers", "MK Dons": "Milton Keynes Dons",
                     "West Brom": "West Bromwich Albion", "Bristol City": "Bristol City", "Bristol Rovers": "Bristol Rovers",
                     "Oldham": "Oldham Athletic"]
        for (old, new) in cases {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(old, forKey: "clubFav")
            XCTAssertEqual(storage.load(from: stadiumData).name, new)
        }
    }

    func testFansOfClubsThatLeftTheDataKeepTheirClub() {
        let cases = ["barrow": "Barrow", "carlisle-united": "Carlisle United",
                     "harrogate-town": "Harrogate Town", "morecambe": "Morecambe"]
        for (id, name) in cases {
            XCTAssertFalse(stadiumData.contains { $0.clubID == id }, id)
            defaults.set(id, forKey: "favouriteClubID")
            XCTAssertEqual(storage.load(from: stadiumData).name, name)
        }
    }

    func testUnknownClubFallsBackWithoutLosingTheSavedValue() {
        defaults.set("Macclesfield Town", forKey: "clubFav")
        XCTAssertEqual(storage.load(from: stadiumData), .default)
        XCTAssertEqual(defaults.string(forKey: "clubFav"), "Macclesfield Town")
        XCTAssertNil(defaults.object(forKey: "favouriteClubID"))
    }

    func testSharedDataSavesOnlyAChangedClub() throws {
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }
        defaults.set("a-club-from-a-later-version", forKey: "favouriteClubID")
        relaunch().setFavouriteClub(.default)
        XCTAssertEqual(defaults.string(forKey: "favouriteClubID"), "a-club-from-a-later-version")

        let everton = try XCTUnwrap(Club.all(in: stadiumData).first { $0.id == "everton" })
        relaunch().setFavouriteClub(everton)
        XCTAssertEqual(relaunch().favouriteClub, everton)
    }

    func testSettingsAreSavedAndStartAsBefore() {
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }
        XCTAssertEqual(relaunch().profile.touch, .standard)
        XCTAssertEqual(relaunch().profile.transport, .train)
        XCTAssertTrue(relaunch().profile.celebrates)
        XCTAssertFalse(relaunch().profile.hasRoomierText, "Off until someone chooses it")
        let userData = relaunch()
        userData.profile.touch = .off
        userData.profile.transport = .car
        userData.profile.celebrates = false
        userData.profile.hasRoomierText = true
        userData.profile.distanceUnit = .kilometres
        let saved = relaunch().profile
        XCTAssertEqual(saved.touch, .off)
        XCTAssertEqual(saved.transport, .car)
        XCTAssertFalse(saved.celebrates)
        XCTAssertTrue(saved.hasRoomierText)
        XCTAssertEqual(saved.distanceUnit, .kilometres)
    }

    func testEveryGroundHasOneSeatThatNeverMoves() {
        let rows = Stand.rows(of: stadiumData)
        XCTAssertEqual(rows.map(\.count), [1, 20, 24, 24, 24])
        XCTAssertEqual(rows, Stand.rows(of: stadiumData.shuffled()), "The order of the data doesn't matter")
        let seats = Stand.seats(in: rows, size: CGSize(width: 320, height: 90))
        XCTAssertEqual(Set(seats.map(\.id)), Set(stadiumData.map(\.id)))
        XCTAssertEqual(seats.count, stadiumData.count)
        for (place, seat) in seats.enumerated() {
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 320, height: 90).contains(seat.frame))
            XCTAssertFalse(seats[(place + 1)...].contains { $0.frame.intersects(seat.frame) }, "Two seats overlap")
        }
    }

    func testSharingAGroundSendsItsPlaceOnTheMap() throws {
        let ground = try XCTUnwrap(stadiumData.first { $0.name == "St Andrew's" })
        let link = ground.mapLink.absoluteString
        XCTAssertTrue(link.hasPrefix("https://maps.apple.com/?ll=\(ground.coordinates.latitude),\(ground.coordinates.longitude)&q=St%20Andrew"), link)
    }

    func testTheWelcomeIsOnlyForSomeoneNew() throws {
        let data = UserData(storage: FavouritesStorage(defaults: defaults))
        XCTAssertTrue(WelcomeView.isNeeded(for: data, visits: 0, defaults: defaults))
        XCTAssertFalse(WelcomeView.isNeeded(for: data, visits: 1, defaults: defaults))
        data.setFavouriteClub(.default)
        XCTAssertFalse(WelcomeView.isNeeded(for: data, visits: 0, defaults: defaults), "They've used it before")
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: WelcomeView.seenKey)
        XCTAssertFalse(WelcomeView.isNeeded(for: UserData(storage: FavouritesStorage(defaults: defaults)), visits: 0, defaults: defaults), "It never comes back")
    }

    func testDistancesInEitherUnit() {
        XCTAssertEqual(DistanceUnit.miles.text(miles: 50), "50 miles")
        XCTAssertTrue(DistanceUnit.kilometres.text(miles: 50).hasPrefix("80 kilomet"))
        XCTAssertTrue(DistanceUnit.kilometres.text(Measurement(value: 1.5, unit: .kilometers), decimals: 1).hasPrefix("1.5 "))
    }

    /// Its fans must be able to choose the club that everyone sees at first.
    func testTheClubShownAtFirstCanBeChosen() throws {
        func relaunch() -> UserData { UserData(storage: FavouritesStorage(defaults: defaults)) }
        XCTAssertFalse(relaunch().hasChosenClub)
        XCTAssertNil(relaunch().home)
        let userData = relaunch()
        userData.setFavouriteClub(.default)
        XCTAssertTrue(userData.hasChosenClub)
        XCTAssertEqual(userData.home?.name, "Keepmoat Stadium")
        XCTAssertTrue(relaunch().hasChosenClub, "It's saved")
        XCTAssertEqual(relaunch().favouriteClub, .default)
    }

    private let savedNames = [
        "Arsenal", "Aston Villa", "Brighton", "Burnley", "Chelsea", "Crystal Palace", "Everton", "Fulham",
        "Leeds United", "Leicester City", "Liverpool", "Manchester City", "Manchester United",
        "Newcastle United", "Sheffield United", "Southampton", "Tottenham Hotspur", "West Brom", "West Ham",
        "Wolves", "Barnsley", "Birmingham", "Blackburn Rovers", "Bournemouth", "Brentford", "Bristol City",
        "Cardiff", "Coventry", "Derby County", "Huddersfield Town", "Luton", "Middlesbrough", "Millwall",
        "Norwich City", "Nottingham Forest", "Preston North End", "QPR", "Reading", "Rotherham",
        "Sheffield Wednesday", "Stoke City", "Swansea City", "Watford", "Wycombe Wanderers",
        "Accrington Stanley", "AFC Wimbledon", "Blackpool", "Bristol Rovers", "Burton Albion",
        "Charlton Athletic", "Crewe Alexandra", "Doncaster Rovers", "Fleetwood Town", "Gillingham",
        "Hull City", "Ipswich Town", "Lincoln City", "MK Dons", "Northampton Town", "Oxford United",
        "Peterborough", "Plymouth Argyle", "Portsmouth", "Rochdale", "Shrewsbury", "Sunderland", "Swindon",
        "Wigan", "Barrow", "Bolton", "Bradford City", "Cambridge United", "Carlisle United", "Cheltenham Town",
        "Colchester United", "Crawley Town", "Exeter City", "Forest Green Rovers", "Grimsby", "Harrogate Town",
        "Leyton Orient", "Mansfield Town", "Morecambe", "Newport County", "Oldham", "Port Vale", "Salford",
        "Scunthorpe", "Southend United", "Tranmere", "Walsall",
    ]
}

// MARK: - League progress

@MainActor
class ProgressTests: XCTestCase {
    func testLeagueIsCompleteOnlyWhenEveryStadiumIsVisited() {
        XCTAssertFalse(LeagueProgress(category: .leagueone, completed: 23, total: 24).isComplete)
        XCTAssertTrue(LeagueProgress(category: .leagueone, completed: 24, total: 24).isComplete)
    }

    func testEmptyLeagueIsNotComplete() {
        XCTAssertFalse(LeagueProgress(category: .leagueone, completed: 0, total: 0).isComplete)
    }

    func testLeagueProgressText() {
        XCTAssertEqual(LeagueProgress(category: .premierleague, completed: 3, total: 20).description,
                       "3 of 20")
    }
}

// MARK: - Fixture

/// Favourites exactly as version 2.0 saves them. Don't edit: real users have data in this format.
/// Goodison Park and King Power Stadium are included because their ground or league is out of date.
enum SavedFavourites {
    static let version2 = Data(#"""
[
  {
    "id": 1083,
    "name": "Anfield",
    "imageName": "anfield",
    "coordinates": {
      "longitude": -2.960833,
      "latitude": 53.430833
    },
    "county": "Merseyside",
    "club": "Liverpool F.C.",
    "category": "Premier League",
    "isFavorite": false,
    "favourite": false,
    "isFeatured": false,
    "wikiLink": "https://en.wikipedia.org/wiki/Anfield",
    "credit": "Anfield by Ruaraidh Gillies - The revamped Main Stand Anfield, CC BY-SA 2.0, https://commons.wikimedia.org/w/index.php?curid=56997857"
  },
  {
    "id": 1082,
    "name": "King Power Stadium",
    "imageName": "kp",
    "coordinates": {
      "longitude": -1.142222,
      "latitude": 52.620278
    },
    "county": "East Midlands",
    "club": "Leicester City F.C.",
    "category": "Premier League",
    "isFavorite": false,
    "favourite": false,
    "isFeatured": false,
    "wikiLink": "https://en.wikipedia.org/wiki/King_Power_Stadium",
    "credit": "DougPR, Wikimedia Commons Public Domain https://commons.wikimedia.org/wiki/File:King-Power-Stadium-Leicr.jpg"
  },
  {
    "id": 1081,
    "name": "Goodison Park",
    "imageName": "goodison",
    "coordinates": {
      "longitude": -2.966389,
      "latitude": 53.438889
    },
    "county": "Merseyside",
    "club": "Everton F.C.",
    "category": "Premier League",
    "isFavorite": false,
    "favourite": false,
    "isFeatured": false,
    "wikiLink": "https://en.wikipedia.org/wiki/Goodison_Park",
    "credit": "Goodison Park by Biloblue - Own work, CC BY-SA 4.0, https://commons.wikimedia.org/w/index.php?curid=61785891"
  },
  {
    "id": 1002,
    "name": "Wembley",
    "imageName": "wembley",
    "coordinates": {
      "longitude": -0.279432,
      "latitude": 51.5563
    },
    "county": "London",
    "club": "England National Football Team",
    "category": "International",
    "isFavorite": false,
    "favourite": false,
    "isFeatured": false,
    "wikiLink": "https://en.wikipedia.org/wiki/Wembley_Stadium",
    "credit": "Wembley by Jbmg40 - Own work, CC BY-SA 3.0, https://commons.wikimedia.org/w/index.php?curid=4268970"
  }
]
"""#.utf8)
}

// MARK: - Downloading stadiums

@MainActor
class StadiumRepositoryTests: XCTestCase {
    private let suite = "StadiumRepositoryTests"
    private var defaults: UserDefaults!
    private var folder: URL!
    private var savedFile: URL { folder.appending(path: "stadiums.json") }
    private var today = Date(timeIntervalSince1970: 1_800_000_000)
    private let supplied = StadiumRelease(version: 5, stadiums: Array(stadiumData.prefix(3)))

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    func testSuppliedDataHasAVersionAndPassesTheDownloadChecks() {
        let bundled = StadiumRelease.bundled
        XCTAssertGreaterThan(bundled.version, 0)
        XCTAssertTrue(StadiumRepository.isComplete(bundled.stadiums, for: summary(1, count: 93)))
    }

    func testWithNoSourceTheSuppliedStadiumsAreUsed() async {
        let repository = makeRepository(nil)
        let updated = await repository.update()
        XCTAssertFalse(updated)
        XCTAssertEqual(repository.stadiums, supplied.stadiums)
    }

    func testNewerStadiumsAreUsedAndSurviveARelaunch() async {
        let source = FakeSource(summary(6, count: 4), Array(stadiumData.prefix(4)))
        let repository = makeRepository(source)
        let updated = await repository.update()
        XCTAssertTrue(updated)
        XCTAssertEqual(repository.stadiums, Array(stadiumData.prefix(4)))
        XCTAssertEqual(makeRepository(nil).stadiums, Array(stadiumData.prefix(4)), "Should work offline after a download")
    }

    func testSameOrOlderVersionIsNotDownloaded() async {
        for version in [4, 5] {
            defaults.removeObject(forKey: StadiumRepository.lastCheckedKey)
            let source = FakeSource(summary(version, count: 4), Array(stadiumData.prefix(4)))
            await checkRefused(source, downloads: 0)
        }
    }

    func testNewerFormatIsNotDownloaded() async {
        let format = StadiumReleaseSummary.supportedFormat + 1
        let source = FakeSource(StadiumReleaseSummary(version: 6, stadiumCount: 4, formatVersion: format), Array(stadiumData.prefix(4)))
        await checkRefused(source, downloads: 0)
    }

    func testIncompleteOrRepeatedStadiumsAreRefused() async throws {
        let four = Array(stadiumData.prefix(4))
        var sameClub = four
        sameClub[3].clubID = four[0].clubID
        var sameID = four
        sameID[3].id = four[0].id
        for (name, count, stadiums) in [("too few", 5, four), ("too many", 3, four), ("empty", 0, []),
                                        ("same club", 4, sameClub), ("same ID", 4, sameID)] {
            defaults.removeObject(forKey: StadiumRepository.lastCheckedKey)
            await checkRefused(FakeSource(summary(6, count: count), stadiums), downloads: 1, name)
        }
    }

    func testABadReleaseWaitsADayButALostConnectionIsTriedAgain() async {
        let source = FakeSource(summary(6, count: 4), Array(stadiumData.prefix(4)))
        let repository = makeRepository(source)

        source.error = URLError(.notConnectedToInternet)
        _ = await repository.update()
        _ = await repository.update()
        XCTAssertEqual(source.downloads, 2, "Tried again after a lost connection")
        XCTAssertEqual(repository.stadiums, supplied.stadiums)

        source.error = UnreadableStadium()
        _ = await repository.update()
        _ = await repository.update()
        XCTAssertEqual(source.downloads, 3, "Waits after a bad release")

        source.error = nil
        today += StadiumRepository.timeBetweenChecks
        let updated = await repository.update()
        XCTAssertTrue(updated)
    }

    func testChecksAtMostOnceADay() async {
        let source = FakeSource(summary(5, count: 3), supplied.stadiums)
        let repository = makeRepository(source)
        for _ in 1...3 { _ = await repository.update() }
        XCTAssertEqual(source.checks, 1)
        today += StadiumRepository.timeBetweenChecks
        _ = await repository.update()
        XCTAssertEqual(source.checks, 2)
        today -= 10 * StadiumRepository.timeBetweenChecks
        _ = await repository.update()
        XCTAssertEqual(source.checks, 3, "A clock that was wrong mustn't stop updates")
    }

    func testAnAppUpdateWithNewerStadiumsReplacesTheDownload() async {
        _ = await makeRepository(FakeSource(summary(6, count: 4), Array(stadiumData.prefix(4)))).update()
        let newer = StadiumRelease(version: 7, stadiums: Array(stadiumData.prefix(2)))
        XCTAssertEqual(makeRepository(nil, supplied: newer).stadiums, newer.stadiums)
    }

    func testDamagedSavedCopyIsIgnored() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{\"version\": 9".utf8).write(to: savedFile)
        XCTAssertEqual(makeRepository(nil).stadiums, supplied.stadiums)
    }

    func testDownloadIsNotUsedIfItCannotBeSaved() async throws {
        // A file where the folder should be, so saving fails.
        try Data().write(to: folder)
        let source = FakeSource(summary(6, count: 4), Array(stadiumData.prefix(4)))
        let repository = makeRepository(source)
        let updated = await repository.update()
        XCTAssertFalse(updated)
        XCTAssertEqual(repository.stadiums, supplied.stadiums)
    }

    func testWhatTheUserSavedSurvivesANewSet() throws {
        let userData = UserData(storage: FavouritesStorage(defaults: defaults))
        let anfield = try XCTUnwrap(stadiumData.first { $0.id == 1083 })
        let everton = try XCTUnwrap(stadiumData.first { $0.clubID == "everton" })
        userData.toggleFavourite(anfield)
        userData.toggleWantToVisit(everton)
        userData.setFavouriteClub(try XCTUnwrap(Club.all(in: stadiumData).first { $0.id == "everton" }))

        // Liverpool are relegated and Everton move to a new ground.
        var new = stadiumData
        new[try XCTUnwrap(new.firstIndex(of: anfield))].category = .championship
        new[try XCTUnwrap(new.firstIndex(of: everton))].id = 1999
        userData.setStadiums(new)

        XCTAssertEqual(userData.favourites.map(\.id), [1083])
        XCTAssertEqual(userData.favourites.first?.category, .championship)
        XCTAssertEqual(userData.wantToVisit, [], "The new ground isn't on the list")
        XCTAssertEqual(userData.wantToVisitIDs, [everton.id], "But the old one is still saved")
        XCTAssertEqual(userData.favouriteClub.id, "everton")

        userData.setStadiums(stadiumData)
        XCTAssertEqual(userData.wantToVisit, [everton], "A returning ground comes back")
    }

    func testDownloadsAreKeptInTheSameOrderAsTheSuppliedFile() async {
        XCTAssertEqual(StadiumRepository.inOrder(stadiumData).map(\.id), stadiumData.map(\.id), "The supplied file is out of order")
        let repository = makeRepository(FakeSource(summary(6, count: 93), stadiumData.reversed()))
        let updated = await repository.update()
        XCTAssertTrue(updated)
        XCTAssertEqual(repository.stadiums.map(\.id), stadiumData.map(\.id))
    }

    // MARK: - Photos

    func testPhotosAlreadyInTheAppAreNotDownloaded() async throws {
        let source = FakeSource(summary(6, count: 93), stadiumData)
        let photos = StadiumPhotos(folder: folder)
        await photos.download(for: stadiumData, from: source)
        XCTAssertEqual(source.photosAskedFor, [])
        XCTAssertEqual(photos.file(for: try anfield())?.lastPathComponent, "anfield.jpg")
    }

    func testTheLargerPhotoIsUsedUntilANewerOneIsDownloaded() async throws {
        let source = FakeSource(summary(6, count: 1), [])
        source.photo = try realPhoto()
        var changed = try anfield()
        let photos = StadiumPhotos(folder: folder)
        XCTAssertEqual(photos.file(for: changed, size: .large)?.pathComponents.suffix(2), ["LargePhotos", "anfield.jpg"])
        let valePark = try XCTUnwrap(stadiumData.first { $0.imageName == "vale" })
        XCTAssertEqual(photos.file(for: valePark, size: .large)?.lastPathComponent, "vale.jpg", "It has no larger photo")

        changed.photoVersion = 2
        await photos.download(for: [changed], from: source)
        XCTAssertEqual(photos.file(for: changed, size: .large)?.lastPathComponent, "1083-2.jpg")
    }

    func testChangedAndNewPhotosAreDownloadedOnceAndSurviveARelaunch() async throws {
        let source = FakeSource(summary(6, count: 2), [])
        source.photo = try realPhoto()
        var changed = try anfield()
        changed.photoVersion = 2
        var new = changed
        new.id = 1999
        new.photoVersion = 1
        let photos = StadiumPhotos(folder: folder)
        XCTAssertEqual(photos.file(for: changed)?.lastPathComponent, "anfield.jpg", "The old photo until the new one arrives")
        XCTAssertNil(photos.file(for: new))

        await photos.download(for: [changed, new], from: source)
        for photos in [photos, StadiumPhotos(folder: folder)] {
            await photos.download(for: [changed, new], from: source)
            XCTAssertEqual(source.photosAskedFor, [1083, 1999])
            let file = try XCTUnwrap(photos.file(for: changed))
            XCTAssertEqual(file.lastPathComponent, "1083-2.jpg")
            XCTAssertNotNil(ImageStore.loadImage(at: file, size: .small))
            XCTAssertEqual(photos.file(for: new)?.lastPathComponent, "1999-1.jpg")
        }

        changed.photoVersion = 3
        await photos.download(for: [changed], from: source)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["1083-3.jpg", "1999-1.jpg"],
                       "The photo it replaces is deleted")
    }

    func testAnAppUpdateWithTheSamePhotoReplacesTheDownload() async throws {
        let source = FakeSource(summary(6, count: 1), [])
        source.photo = try realPhoto()
        var changed = try anfield()
        changed.photoVersion = 2
        await StadiumPhotos(folder: folder).download(for: [changed], from: source)

        let photos = StadiumPhotos(folder: folder, supplied: [changed])
        XCTAssertEqual(photos.file(for: changed)?.lastPathComponent, "anfield.jpg")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    func testDamagedPhotoIsRefusedAndTheRestAreTriedLater() async throws {
        let source = FakeSource(summary(6, count: 93), [])
        source.photo = Data("not a photo".utf8)
        let changed = stadiumData.map { stadium in
            var stadium = stadium
            stadium.photoVersion = 2
            return stadium
        }
        let photos = StadiumPhotos(folder: folder)
        await photos.download(for: changed, from: source)
        XCTAssertEqual(source.photosAskedFor.count, 3, "Gives up rather than failing 93 times")
        XCTAssertEqual(photos.file(for: try anfield())?.lastPathComponent, "anfield.jpg")

        source.photo = try realPhoto()
        await photos.download(for: changed, from: source)
        XCTAssertEqual(source.photosAskedFor.count, 3 + 93)
        XCTAssertEqual(photos.file(for: try anfield())?.lastPathComponent, "1083-2.jpg")
    }

    private func anfield() throws -> Stadium {
        try XCTUnwrap(stadiumData.first { $0.id == 1083 })
    }

    private func realPhoto() throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.main.url(forResource: "wembley", withExtension: "jpg")))
    }

    // MARK: - Helpers

    private func checkRefused(_ source: FakeSource, downloads: Int, _ message: String = "", line: UInt = #line) async {
        let repository = makeRepository(source)
        let updated = await repository.update()
        XCTAssertFalse(updated, message, line: line)
        XCTAssertEqual(repository.stadiums, supplied.stadiums, message, line: line)
        XCTAssertEqual(source.downloads, downloads, message, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: savedFile.path), message, line: line)
    }

    private func makeRepository(_ source: StadiumSource?, supplied: StadiumRelease? = nil) -> StadiumRepository {
        StadiumRepository(bundled: supplied ?? self.supplied, source: source,
                          photos: StadiumPhotos(folder: folder), savedFile: savedFile,
                          defaults: defaults, now: { [unowned self] in today })
    }

    private func summary(_ version: Int, count: Int) -> StadiumReleaseSummary {
        StadiumReleaseSummary(version: version, stadiumCount: count, formatVersion: StadiumReleaseSummary.supportedFormat)
    }

    /// Stands in for CloudKit. `error` is thrown when the stadiums are downloaded.
    @MainActor
    private final class FakeSource: StadiumSource {
        var error: Error?
        private(set) var checks = 0
        private(set) var downloads = 0
        var photo = Data()
        private(set) var photosAskedFor: [Int] = []
        private let summary: StadiumReleaseSummary
        private let stadiums: [Stadium]

        init(_ summary: StadiumReleaseSummary, _ stadiums: [Stadium]) {
            self.summary = summary
            self.stadiums = stadiums
        }

        func latestRelease() async throws -> StadiumReleaseSummary {
            checks += 1
            return summary
        }

        func currentStadiums() async throws -> [Stadium] {
            downloads += 1
            if let error { throw error }
            return stadiums
        }

        func photo(forStadium id: Int) async throws -> Data {
            photosAskedFor.append(id)
            return photo
        }
    }
}

/// Checks how CloudKit records are read. Nothing here connects to CloudKit.
@MainActor
class CloudKitStadiumsTests: XCTestCase {
    func testEverySuppliedStadiumSurvivesARoundTrip() throws {
        for stadium in stadiumData {
            var expected = stadium
            expected.imageName = ""
            XCTAssertEqual(try Stadium(record: record(for: stadium)), expected, stadium.name)
        }
    }

    func testMissingFieldsAreRefusedExceptTheLicence() throws {
        let stadium = try XCTUnwrap(stadiumData.first { $0.licenceURL != nil })
        for field in Stadium.recordFields {
            let record = record(for: stadium)
            record[field] = nil
            if field == "licenceURL" {
                XCTAssertNil(try Stadium(record: record).licenceURL)
            } else {
                XCTAssertThrowsError(try Stadium(record: record), field) { XCTAssertTrue($0 is UnreadableStadium) }
            }
        }
    }

    func testUnknownLeagueAndMismatchedIDAreRefused() throws {
        let stadium = try XCTUnwrap(stadiumData.first)
        let league = record(for: stadium)
        league["category"] = "National League"
        XCTAssertThrowsError(try Stadium(record: league))
        let id = record(for: stadium)
        id["stadiumID"] = stadium.id + 1
        XCTAssertThrowsError(try Stadium(record: id))
    }

    func testReleaseIsReadAndAnIncompleteOneIsRefused() throws {
        let record = CKRecord(recordType: "DataRelease", recordID: CKRecord.ID(recordName: "current"))
        record["version"] = 4
        record["stadiumCount"] = 93
        XCTAssertThrowsError(try StadiumReleaseSummary(record: record))
        record["formatVersion"] = 1
        let summary = try StadiumReleaseSummary(record: record)
        XCTAssertEqual([summary.version, summary.stadiumCount, summary.formatVersion], [4, 93, 1])
    }

    private func record(for stadium: Stadium) -> CKRecord {
        let id = CKRecord.ID(recordName: "stadium-\(stadium.id)")
        let record = CKRecord(recordType: "Stadium", recordID: id)
        record["stadiumID"] = stadium.id
        record["name"] = stadium.name
        record["club"] = stadium.club
        record["clubID"] = stadium.clubID
        record["category"] = stadium.category.rawValue
        record["city"] = stadium.city
        record["county"] = stadium.county
        record["location"] = CLLocation(latitude: stadium.locationCoordinate.latitude,
                                        longitude: stadium.locationCoordinate.longitude)
        record["isFeatured"] = stadium.isFeatured ? 1 : 0
        record["wikiLink"] = stadium.wikiLink
        record["credit"] = stadium.credit
        record["sourceURL"] = stadium.sourceURL
        record["licenceURL"] = stadium.licenceURL
        record["photoVersion"] = stadium.photoVersion
        return record
    }
}
