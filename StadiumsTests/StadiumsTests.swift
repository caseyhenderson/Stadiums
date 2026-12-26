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
        var records = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        records[0]["category"] = "National League"
        records[1]["name"] = nil
        let stadiums = decodeStadiums(from: try JSONSerialization.data(withJSONObject: records))
        XCTAssertEqual(stadiums, Array(stadiumData.dropFirst(2)))
        XCTAssertEqual(decodeStadiums(from: Data("not JSON".utf8)), [])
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

    func testMissingPhotoShowsAPlaceholderInsteadOfCrashing() {
        XCTAssertNil(ImageStore.loadImage(name: "no such photo", size: .large))
        _ = ImageStore.shared.image(name: "no such photo", size: .large, label: "No photo")
    }

    func testPhotosAreLoadedNoBiggerThanNeeded() throws {
        for size in [PhotoSize.small, .medium] {
            let photo = try XCTUnwrap(ImageStore.loadImage(name: "wembley", size: size))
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
        XCTAssertEqual(CountryMap.pins(for: stadiumData).map(\.title), stadiumData.map(\.name))
    }

    func testEveryWikipediaLinkIsAValidURL() {
        for stadium in stadiumData {
            XCTAssertEqual(URL(string: stadium.wikiLink)?.host, "en.wikipedia.org", stadium.name)
        }
    }

    /// Reads the data file inside a built app and returns the photos that app doesn't contain.
    private func missingPhotos(in app: URL) throws -> [String] {
        struct Record: Decodable { let imageName: String }
        let data = try Data(contentsOf: app.appendingPathComponent("stadiumData.json"))
        let records = try JSONDecoder().decode([Record].self, from: data)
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

    func testAVisitedStadiumCannotBeAdded() throws {
        let userData = relaunch()
        let anfield = try stadium(1083)
        userData.toggleFavourite(anfield)
        userData.toggleWantToVisit(anfield)
        XCTAssertEqual(userData.wantToVisit, [])
        XCTAssertEqual(relaunch().wantToVisitIDs, [])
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
    private func makeAlerts(wantToVisit ids: [Int]? = nil) -> (StadiumAlerts, FakeScheduler, FakeLocation) {
        let scheduler = FakeScheduler()
        let location = FakeLocation()
        let alerts = StadiumAlerts(stadiums: stadiumData, scheduler: scheduler, location: location)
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

    func testDefaultsToArsenalAndSavesTheID() throws {
        XCTAssertEqual(storage.load(from: stadiumData).name, "Arsenal")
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
            if name != "Arsenal" { XCTAssertNotEqual(club, .default, name) }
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

// MARK: - Badges and league progress

@MainActor
class ProgressTests: XCTestCase {

    func testBadgeThresholds() {
        let expected: [(ClosedRange<Int>, String)] = [
            (0...0, "Getting started!"),
            (1...9, "The Journey Begins (1+ Stadiums)"),
            (10...19, "Home and Away (10+ Stadiums)"),
            (20...29, "Twenty's Plenty! (20+ Stadiums)"),
            (30...39, "Groundhopper (30+ Stadiums)!"),
            (40...49, "Seasoned Away Fan (40+ Stadiums)"),
            (50...59, "This is Why We Follow (50+ Stadiums)"),
            (60...69, "Up and Down the Land (60+ Stadiums)"),
            (70...79, "Let's All Have a Disco (70+ Stadiums)"),
            (80...89, "By Far The Greatest Team (The Stadiums App has Ever Seen?) (80+ Stadiums!)"),
            (90...92, "Everywhere We Go! (90+ Stadiums!)"),
            (93...93, "Champion! All Stadiums complete!"),
        ]
        for (range, name) in expected {
            for count in range {
                XCTAssertEqual(badgeName(count), name, "\(count) favourites")
            }
        }
    }

    func testLeagueIsCompleteOnlyWhenEveryStadiumIsVisited() {
        XCTAssertFalse(LeagueProgress(category: .leagueone, completed: 23, total: 24).isComplete)
        XCTAssertTrue(LeagueProgress(category: .leagueone, completed: 24, total: 24).isComplete)
    }

    func testEmptyLeagueIsNotComplete() {
        XCTAssertFalse(LeagueProgress(category: .leagueone, completed: 0, total: 0).isComplete)
    }

    func testLeagueProgressText() {
        XCTAssertEqual(LeagueProgress(category: .premierleague, completed: 3, total: 20).description,
                       "3/20 Premier League stadiums")
    }

    /// The badge comes back wrapped in `AnyView`, so look inside it for the `StadBadge`.
    private func badgeName(_ count: Int) -> String? {
        let summary = FanProfileSummary(profile: .default)
        return findBadge(in: summary.viewEvaluator(numberOfFavs: count, total: stadiumData.count), depth: 0)?.name
    }

    private func findBadge(in value: Any, depth: Int) -> StadBadge? {
        if let badge = value as? StadBadge { return badge }
        guard depth < 5 else { return nil }
        for child in Mirror(reflecting: value).children {
            if let badge = findBadge(in: child.value, depth: depth + 1) { return badge }
        }
        return nil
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
