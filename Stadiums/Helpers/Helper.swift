//
//  Helper.swift
//  Stadiums
//
//  Created by Casey Henderson on 06/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import Foundation

/// Saves the stadiums the user wants to visit as a list of stadium IDs.
struct WantToVisitStorage {
    static let key = "wantToVisitStadiumIDs"

    var defaults: UserDefaults = .standard

    func load() -> Set<Int> {
        Set(defaults.array(forKey: Self.key) as? [Int] ?? [])
    }

    func save(_ ids: Set<Int>) {
        defaults.set(ids.sorted(), forKey: Self.key)
    }
}

/// Saves the favourite (visited) stadiums as a list of stadium IDs.
///
/// Version 2.0 and earlier saved a full copy of each stadium under "favourites". Those are converted once.
/// The old data is left in place until the conversion has proved itself.
struct FavouritesStorage {
    static let key = "favouriteStadiumIDs"
    static let oldKey = "favourites"

    var defaults: UserDefaults = .standard

    func load() -> Set<Int> {
        if let ids = defaults.array(forKey: Self.key) as? [Int] {
            return Set(ids)
        }
        // If the old data can't be read, save nothing, so a later version can try again.
        guard let oldData = defaults.data(forKey: Self.oldKey),
              let ids = Self.convert(oldData) else { return [] }
        save(ids)
        return ids
    }

    func save(_ ids: Set<Int>) {
        defaults.set(ids.sorted(), forKey: Self.key)
    }

    // MARK: - Converting old favourites

    /// Reads only the two fields the conversion needs, so changes to `Stadium` can't break it.
    private struct OldFavourite: Decodable {
        let id: Int
        let name: String
    }

    static func convert(_ oldData: Data) -> Set<Int>? {
        guard let records = try? JSONDecoder().decode([Skippable<OldFavourite>].self, from: oldData) else { return nil }
        return Set(records.compactMap(\.value).map(currentID))
    }

    /// Earlier versions gave some IDs to a different ground, or the same ground a new ID.
    /// This list is fixed, so later changes to stadium names or data can't affect it.
    private static func currentID(for old: OldFavourite) -> Int {
        switch (old.id, old.name) {
        // The same ground, now under another ID.
        case (1020, _): return 1099                 // Northampton: PTS Academy Stadium, now Sixfields
        case (1078, _): return 1096                 // Turf Moor
        case (1035, "St Andrew's"): return 1052     // Coventry shared Birmingham's ground
        // Grounds that left the app and whose ID was reused. These IDs are reserved for them.
        case (1025, "Glanford Park"): return 2001
        case (1030, "Kingsmeadow"): return 2002
        case (1016, "Moss Rose Ground"): return 2003
        default: return old.id
        }
    }
}

struct Club: Hashable, Identifiable {
    let id: String
    let name: String

    /// Shown until someone chooses. It isn't treated as their club: see `UserData.hasChosenClub`.
    static let `default` = Club(id: "doncaster-rovers", name: "Doncaster Rovers")

    /// The clubs in the stadium data, in alphabetical order.
    static func all(in stadiums: [Stadium]) -> [Club] {
        stadiums
            .filter { $0.category != .international }
            .map { Club(id: $0.clubID, name: shortName($0.club)) }
            .sorted { $0.name < $1.name }
    }

    /// "Everton F.C." becomes "Everton".
    static func shortName(_ name: String) -> String {
        for ending in [" A.F.C.", " F.C.", " F.C"] where name.hasSuffix(ending) {
            return String(name.dropLast(ending.count))
        }
        return name
    }
}

/// Saves the favourite club by its ID.
///
/// Version 2.0 and earlier saved a short name, such as "Wolves", under "clubFav". That is converted once.
struct FavouriteClubStorage {
    static let key = "favouriteClubID"
    static let oldKey = "clubFav"

    var defaults: UserDefaults = .standard

    func load(from stadiums: [Stadium]) -> Club {
        guard let id = savedID() else { return .default }
        if let club = Club.all(in: stadiums).first(where: { $0.id == id }) { return club }
        // Older versions offered some clubs that have since left the data. Fans of those keep their choice.
        if let name = Self.formerClubs[id] { return Club(id: id, name: name) }
        return .default
    }

    func save(_ club: Club) {
        defaults.set(club.id, forKey: Self.key)
    }

    /// Whether the person chose a club, instead of seeing the default.
    var hasChoice: Bool { savedID() != nil }

    private func savedID() -> String? {
        if let id = defaults.string(forKey: Self.key), !id.isEmpty { return id }
        guard let oldName = defaults.string(forKey: Self.oldKey), let id = Self.oldNames[oldName] else { return nil }
        defaults.set(id, forKey: Self.key)
        return id
    }

    private static let formerClubs = [
        "barrow": "Barrow",
        "carlisle-united": "Carlisle United",
        "forest-green-rovers": "Forest Green Rovers",
        "harrogate-town": "Harrogate Town",
        "morecambe": "Morecambe",
        "oldham-athletic": "Oldham Athletic",
        "rochdale": "Rochdale",
        "scunthorpe-united": "Scunthorpe United",
        "southend-united": "Southend United",
    ]

    /// Every short name earlier versions could save. This list is fixed.
    static let oldNames = [
        "Arsenal": "arsenal",
        "Aston Villa": "aston-villa",
        "Brighton": "brighton-and-hove-albion",
        "Burnley": "burnley",
        "Chelsea": "chelsea",
        "Crystal Palace": "crystal-palace",
        "Everton": "everton",
        "Fulham": "fulham",
        "Leeds United": "leeds-united",
        "Leicester City": "leicester-city",
        "Liverpool": "liverpool",
        "Manchester City": "manchester-city",
        "Manchester United": "manchester-united",
        "Newcastle United": "newcastle-united",
        "Sheffield United": "sheffield-united",
        "Southampton": "southampton",
        "Tottenham Hotspur": "tottenham-hotspur",
        "West Brom": "west-bromwich-albion",
        "West Ham": "west-ham-united",
        "Wolves": "wolverhampton-wanderers",
        "Barnsley": "barnsley",
        "Birmingham": "birmingham-city",
        "Blackburn Rovers": "blackburn-rovers",
        "Bournemouth": "afc-bournemouth",
        "Brentford": "brentford",
        "Bristol City": "bristol-city",
        "Cardiff": "cardiff-city",
        "Coventry": "coventry-city",
        "Derby County": "derby-county",
        "Huddersfield Town": "huddersfield-town",
        "Luton": "luton-town",
        "Middlesbrough": "middlesbrough",
        "Millwall": "millwall",
        "Norwich City": "norwich-city",
        "Nottingham Forest": "nottingham-forest",
        "Preston North End": "preston-north-end",
        "QPR": "queens-park-rangers",
        "Reading": "reading",
        "Rotherham": "rotherham-united",
        "Sheffield Wednesday": "sheffield-wednesday",
        "Stoke City": "stoke-city",
        "Swansea City": "swansea-city",
        "Watford": "watford",
        "Wycombe Wanderers": "wycombe-wanderers",
        "Accrington Stanley": "accrington-stanley",
        "AFC Wimbledon": "afc-wimbledon",
        "Blackpool": "blackpool",
        "Bristol Rovers": "bristol-rovers",
        "Burton Albion": "burton-albion",
        "Charlton Athletic": "charlton-athletic",
        "Crewe Alexandra": "crewe-alexandra",
        "Doncaster Rovers": "doncaster-rovers",
        "Fleetwood Town": "fleetwood-town",
        "Gillingham": "gillingham",
        "Hull City": "hull-city",
        "Ipswich Town": "ipswich-town",
        "Lincoln City": "lincoln-city",
        "MK Dons": "milton-keynes-dons",
        "Northampton Town": "northampton-town",
        "Oxford United": "oxford-united",
        "Peterborough": "peterborough-united",
        "Plymouth Argyle": "plymouth-argyle",
        "Portsmouth": "portsmouth",
        "Rochdale": "rochdale",
        "Shrewsbury": "shrewsbury-town",
        "Sunderland": "sunderland",
        "Swindon": "swindon-town",
        "Wigan": "wigan-athletic",
        "Barrow": "barrow",
        "Bolton": "bolton-wanderers",
        "Bradford City": "bradford-city",
        "Cambridge United": "cambridge-united",
        "Carlisle United": "carlisle-united",
        "Cheltenham Town": "cheltenham-town",
        "Colchester United": "colchester-united",
        "Crawley Town": "crawley-town",
        "Exeter City": "exeter-city",
        "Forest Green Rovers": "forest-green-rovers",
        "Grimsby": "grimsby-town",
        "Harrogate Town": "harrogate-town",
        "Leyton Orient": "leyton-orient",
        "Mansfield Town": "mansfield-town",
        "Morecambe": "morecambe",
        "Newport County": "newport-county",
        "Oldham": "oldham-athletic",
        "Port Vale": "port-vale",
        "Salford": "salford-city",
        "Scunthorpe": "scunthorpe-united",
        "Southend United": "southend-united",
        "Tranmere": "tranmere-rovers",
        "Walsall": "walsall",
    ]
}
