//
//  UserData.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
import Combine
/// The app's shared data. This is the only place that knows which stadiums are favourites (visited)
/// and which the user wants to visit. A stadium is never both.
final class UserData: ObservableObject {
    @Published var stadiums = stadiumData
    @Published var profile = Profile.default {
        didSet {
            storage.defaults.set(profile.fanname, forKey: Self.nameKey)
            storage.defaults.set(profile.notificationPreference, forKey: Self.notificationsKey)
        }
    }
    @Published private(set) var favouriteIDs: Set<Int>
    @Published private(set) var wantToVisitIDs: Set<Int>

    static let nameKey = "profileName"
    static let notificationsKey = "notificationsEnabled"

    private let storage: FavouritesStorage
    private let wantToVisitStorage: WantToVisitStorage

    init(storage: FavouritesStorage = FavouritesStorage()) {
        self.storage = storage
        wantToVisitStorage = WantToVisitStorage(defaults: storage.defaults)
        favouriteIDs = storage.load()
        wantToVisitIDs = wantToVisitStorage.load()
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
            // Visiting a stadium takes it off the list.
            if wantToVisitIDs.contains(stadium.id) { toggleWantToVisit(stadium) }
        }
        storage.save(favouriteIDs)
    }

    /// Like `favourites`, this leaves out saved IDs whose stadium has left the data.
    var wantToVisit: [Stadium] {
        stadiums.filter { wantToVisitIDs.contains($0.id) }
    }

    func wantsToVisit(_ stadium: Stadium) -> Bool {
        wantToVisitIDs.contains(stadium.id)
    }

    /// A visited stadium can't be added.
    func toggleWantToVisit(_ stadium: Stadium) {
        if wantToVisitIDs.remove(stadium.id) == nil {
            guard !isFavourite(stadium) else { return }
            wantToVisitIDs.insert(stadium.id)
        }
        wantToVisitStorage.save(wantToVisitIDs)
    }
}
