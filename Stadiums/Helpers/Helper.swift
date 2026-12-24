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
