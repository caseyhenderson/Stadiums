//
//  UserData.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
import Combine
/// The app's shared data. This is the only place that knows which stadiums are favourites.
final class UserData: ObservableObject {
    @Published var showFavoritesOnly = false
    @Published var stadiums = stadiumData
    @Published var profile = Profile.default {
        didSet {
            storage.defaults.set(profile.fanname, forKey: Self.nameKey)
            storage.defaults.set(profile.notificationPreference, forKey: Self.notificationsKey)
        }
    }
    @Published private(set) var favouriteIDs: Set<Int>

    static let nameKey = "profileName"
    static let notificationsKey = "notificationsEnabled"

    private let storage: FavouritesStorage

    init(storage: FavouritesStorage = FavouritesStorage()) {
        self.storage = storage
        favouriteIDs = storage.load()
        profile = Profile(
            fanname: storage.defaults.string(forKey: Self.nameKey) ?? Profile.default.fanname,
            // Off until the user turns it on.
            notificationPreference: storage.defaults.bool(forKey: Self.notificationsKey))
    }

    /// Saved IDs whose stadium has left the data are kept, but not listed or counted.
    var favourites: [Stadium] {
        stadiums.filter { favouriteIDs.contains($0.id) }
    }

    func isFavourite(_ stadium: Stadium) -> Bool {
        favouriteIDs.contains(stadium.id)
    }

    func toggleFavourite(_ stadium: Stadium) {
        if favouriteIDs.remove(stadium.id) == nil {
            favouriteIDs.insert(stadium.id)
        }
        storage.save(favouriteIDs)
    }
}
