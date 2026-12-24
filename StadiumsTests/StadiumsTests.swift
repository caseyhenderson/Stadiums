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
@testable import Stadiums

// MARK: - Stadium data

class StadiumDataTests: XCTestCase {

    func testAllStadiumsLoadWithUniqueIDs() {
        XCTAssertEqual(stadiumData.count, 93)
        XCTAssertEqual(Set(stadiumData.map(\.id)).count, 93)
        // Favourites are matched by name today, so names must be unique too.
        XCTAssertEqual(Set(stadiumData.map(\.name)).count, 93)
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
            .appendingPathComponent("Watch/WatchStadiums.app/PlugIns/WatchStadiums Extension.appex")
        XCTAssertEqual(try missingPhotos(in: watchApp), [])
    }

    func testMissingPhotoShowsAPlaceholderInsteadOfCrashing() {
        XCTAssertNil(ImageStore.loadImage(name: "no such photo"))
        _ = ImageStore.shared.image(name: "no such photo")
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

class FavouritesTests: XCTestCase {
    private let key = "favourites"
    private var original: Any?

    override func setUp() {
        super.setUp()
        // The tests run inside the app, so put any real favourites back afterwards.
        original = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
    }

    override func tearDown() {
        if let original = original {
            UserDefaults.standard.set(original, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
        super.tearDown()
    }

    func testStartsEmpty() {
        XCTAssertEqual(Helper.getFavourites(), [])
        XCTAssertEqual(Helper.getNumberFavs(), 0)
    }

    func testAddReadBackAndRemove() throws {
        let anfield = try stadium(1083)
        let wembley = try stadium(1002)

        Helper.addRemoveFavourite(stadium: anfield)
        Helper.addRemoveFavourite(stadium: wembley)
        XCTAssertEqual(Helper.getFavourites(), [anfield, wembley])
        XCTAssertEqual(Helper.getNumberFavs(), 2)
        XCTAssertTrue(Helper.isFavourite(name: "Anfield"))

        Helper.addRemoveFavourite(stadium: anfield)
        XCTAssertEqual(Helper.getFavourites(), [wembley])
        XCTAssertFalse(Helper.isFavourite(name: "Anfield"))
    }

    func testReadsFavouritesSavedByVersion2() {
        UserDefaults.standard.set(SavedFavourites.version2, forKey: key)
        XCTAssertEqual(Helper.getFavourites().map(\.id), [1083, 1082, 1081, 1002])
        XCTAssertEqual(Helper.getFavourites().map(\.category), [.premierleague, .premierleague, .premierleague, .international])
        XCTAssertEqual(Helper.getNumberFavs(), 4)
        XCTAssertTrue(Helper.isFavourite(name: "Goodison Park"))
    }

    /// Proves the fixture is what version 2.0 really saves.
    /// Delete this test when the saved format changes, but keep the fixture for the migration tests.
    func testFixtureMatchesWhatTheAppSavesToday() throws {
        for id in [1083, 1082, 1081, 1002] {
            Helper.addRemoveFavourite(stadium: try stadium(id))
        }
        let saved = try XCTUnwrap(UserDefaults.standard.data(forKey: key))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: saved) as? NSArray,
                       try JSONSerialization.jsonObject(with: SavedFavourites.version2) as? NSArray)
    }

    private func stadium(_ id: Int) throws -> Stadium {
        try XCTUnwrap(stadiumData.first { $0.id == id })
    }
}

// MARK: - Favourite club

class FavouriteClubTests: XCTestCase {
    private var original: Any?

    override func setUp() {
        super.setUp()
        original = UserDefaults.standard.object(forKey: "clubFav")
        UserDefaults.standard.removeObject(forKey: "clubFav")
    }

    override func tearDown() {
        if let original = original {
            UserDefaults.standard.set(original, forKey: "clubFav")
        } else {
            UserDefaults.standard.removeObject(forKey: "clubFav")
        }
        super.tearDown()
    }

    func testDefaultsToArsenalAndSavesTheShortName() {
        XCTAssertEqual(UserDefaults.clubFav, .arsenal)
        SettingsStore().clubFav = .everton
        XCTAssertEqual(UserDefaults.standard.string(forKey: "clubFav"), "Everton")
        XCTAssertEqual(SettingsStore().clubFav, .everton)
    }

    /// Any of these may be saved on someone's phone, so each must stay readable or be converted.
    func testEverySavedClubNameCanBeRead() {
        XCTAssertEqual(Club.allCases.map(\.rawValue), savedNames)
        for name in savedNames where Club(rawValue: name) != nil {
            UserDefaults.standard.set(name, forKey: "clubFav")
            XCTAssertEqual(UserDefaults.clubFav.rawValue, name)
        }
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
            (90...91, "Everywhere We Go! (90+ Stadiums!)"),
            (92...92, "Champion! All Stadiums complete!"),
            // KNOWN BUG (M7): 93 is every stadium, so it should be the champion badge.
            (93...93, "Achievement in progress."),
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

    /// KNOWN BUG (S14): a league with no stadiums should not count as complete.
    func testEmptyLeagueCountsAsComplete() {
        XCTAssertTrue(LeagueProgress(category: .leagueone, completed: 0, total: 0).isComplete)
    }

    func testLeagueProgressText() {
        XCTAssertEqual(LeagueProgress(category: .premierleague, completed: 3, total: 20).description,
                       "3/20 Premier League stadiums")
    }

    /// The badge comes back wrapped in `AnyView`, so look inside it for the `StadBadge`.
    private func badgeName(_ count: Int) -> String? {
        let summary = FanProfileSummary(numberOfFavs: count, profile: .default)
        return findBadge(in: summary.viewEvaluator(), depth: 0)?.name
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
