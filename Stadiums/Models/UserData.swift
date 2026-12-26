//
//  UserData.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
/// The app's shared data. This is the only place that knows which stadiums are favourites (visited)
/// and which the user wants to visit. A stadium is never both.
@MainActor @Observable
final class UserData {
    private(set) var stadiums: [Stadium]
    var profile: Profile {
        didSet {
            storage.defaults.set(profile.fanname, forKey: Self.nameKey)
            storage.defaults.set(profile.notificationPreference, forKey: Self.notificationsKey)
        }
    }
    private(set) var favouriteIDs: Set<Int>
    private(set) var wantToVisitIDs: Set<Int>
    private(set) var favouriteClub: Club

    static let nameKey = "profileName"
    static let notificationsKey = "notificationsEnabled"

    private let storage: FavouritesStorage
    private let wantToVisitStorage: WantToVisitStorage
    private let clubStorage: FavouriteClubStorage

    init(stadiums: [Stadium] = stadiumData, storage: FavouritesStorage = FavouritesStorage()) {
        self.stadiums = stadiums
        self.storage = storage
        wantToVisitStorage = WantToVisitStorage(defaults: storage.defaults)
        clubStorage = FavouriteClubStorage(defaults: storage.defaults)
        favouriteIDs = storage.load()
        wantToVisitIDs = wantToVisitStorage.load()
        favouriteClub = clubStorage.load(from: stadiums)
        profile = Profile(
            fanname: storage.defaults.string(forKey: Self.nameKey) ?? Profile.default.fanname,
            // Off until the user turns it on.
            notificationPreference: storage.defaults.bool(forKey: Self.notificationsKey))
    }

    /// Uses a newly downloaded set. What the user has saved doesn't change, but the club's name might.
    func setStadiums(_ new: [Stadium]) {
        stadiums = new
        favouriteClub = clubStorage.load(from: new)
    }

    /// Only saves a change, so a club this version doesn't know isn't replaced by the default.
    func setFavouriteClub(_ club: Club) {
        guard club != favouriteClub else { return }
        clubStorage.save(club)
        favouriteClub = club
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
