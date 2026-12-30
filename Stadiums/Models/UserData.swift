//
//  UserData.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
/// The app's shared data. This is the only place that knows which stadiums are favourites (visited)
/// and which the user wants to visit. A stadium can be both, for a return trip.
@MainActor @Observable
final class UserData {
    private(set) var stadiums: [Stadium]
    var profile: Profile {
        didSet {
            storage.defaults.set(profile.fanname, forKey: Self.nameKey)
            storage.defaults.set(profile.notificationPreference, forKey: Self.notificationsKey)
            storage.defaults.set(profile.usesAppleIntelligence, forKey: Self.appleIntelligenceKey)
            storage.defaults.set(profile.awayDayMiles, forKey: Self.awayDayMilesKey)
            storage.defaults.set(profile.distanceUnit.rawValue, forKey: Self.distanceUnitKey)
            storage.defaults.set(profile.transport.rawValue, forKey: Self.transportKey)
            storage.defaults.set(profile.hasRoomierText, forKey: Self.roomierTextKey)
            storage.defaults.set(profile.touch.rawValue, forKey: Self.touchKey)
            storage.defaults.set(profile.celebrates, forKey: Self.celebratesKey)
            storage.defaults.set(profile.homeTown.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.homeTownKey)
        }
    }
    private(set) var favouriteIDs: Set<Int>
    private(set) var wantToVisitIDs: Set<Int>
    private(set) var favouriteClub: Club
    /// Whether the club was chosen, instead of being the one shown to everyone at first.
    private(set) var hasChosenClub: Bool
    /// When each stadium was last marked or unmarked, so the iPhone and watch can agree on the latest choice.
    @ObservationIgnored private(set) var changed: [Int: Date]
    @ObservationIgnored private(set) var wantToVisitChanged: [Int: Date]
    /// Stadiums whose visits have details on the iPhone, so the watch doesn't offer to remove them.
    private(set) var detailedIDs: Set<Int>
    /// Called when the user changes something here, but not when a change arrives from their other device.
    @ObservationIgnored var onVisitsChanged: () -> Void = {}
    /// Called when a change arrives from the user's other device.
    @ObservationIgnored var onVisitsReceived: () -> Void = {}
    /// Called when either list changes for any reason except iCloud, so the change can be sent there.
    @ObservationIgnored var onListsChanged: () -> Void = {}

    static let nameKey = "profileName"
    static let notificationsKey = "notificationsEnabled"
    static let appleIntelligenceKey = "usesAppleIntelligence"
    static let awayDayMilesKey = "awayDayMiles"
    static let homeTownKey = "homeTown"
    static let distanceUnitKey = "distanceUnit"
    static let transportKey = "usualTransport"
    static let roomierTextKey = "hasRoomierText"
    static let touchKey = "touch"
    static let celebratesKey = "celebratesBadges"
    static let changedKey = "visitChangeDates"
    static let wantToVisitChangedKey = "wantToVisitChangeDates"
    static let detailedKey = "detailedStadiumIDs"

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
        changed = Self.loadDates(forKey: Self.changedKey, from: storage.defaults)
        wantToVisitChanged = Self.loadDates(forKey: Self.wantToVisitChangedKey, from: storage.defaults)
        detailedIDs = Set(storage.defaults.array(forKey: Self.detailedKey) as? [Int] ?? [])
        favouriteClub = clubStorage.load(from: stadiums)
        hasChosenClub = clubStorage.hasChoice
        // Filled in here first: changing `self.profile` saves every setting, over the ones not read yet.
        var profile = Profile(
            fanname: storage.defaults.string(forKey: Self.nameKey) ?? Profile.default.fanname,
            // Off until the user turns it on.
            notificationPreference: storage.defaults.bool(forKey: Self.notificationsKey),
            // On until the user turns it off.
            usesAppleIntelligence: storage.defaults.object(forKey: Self.appleIntelligenceKey) == nil || storage.defaults.bool(forKey: Self.appleIntelligenceKey),
            awayDayMiles: Self.savedAwayDayMiles(in: storage.defaults),
            homeTown: storage.defaults.data(forKey: Self.homeTownKey).flatMap { try? JSONDecoder().decode(HomeTown.self, from: $0) })
        let defaults = storage.defaults
        profile.distanceUnit = defaults.string(forKey: Self.distanceUnitKey).flatMap(DistanceUnit.init) ?? .usual
        profile.transport = defaults.string(forKey: Self.transportKey).flatMap(Transport.init) ?? .train
        profile.hasRoomierText = defaults.bool(forKey: Self.roomierTextKey)
        profile.touch = (defaults.object(forKey: Self.touchKey) as? Int).flatMap(Touch.init) ?? .standard
        profile.celebrates = defaults.object(forKey: Self.celebratesKey) as? Bool ?? true
        self.profile = profile
    }

    /// Uses a newly downloaded set. What the user has saved doesn't change, but the club's name might.
    func setStadiums(_ new: [Stadium]) {
        stadiums = new
        favouriteClub = clubStorage.load(from: new)
    }

    /// Choosing the club that's shown at first counts too. Otherwise it only saves a change, so a club this version doesn't
    /// know isn't replaced by the default.
    func setFavouriteClub(_ club: Club) {
        guard club != favouriteClub || !hasChosenClub else { return }
        clubStorage.save(club)
        favouriteClub = club
        hasChosenClub = true
    }

    /// The home town, or the favourite club's ground. Nil if neither has been chosen, as the club shown then is only a default.
    var home: HomeTown? {
        profile.homeTown ?? (hasChosenClub ? clubHome(favouriteClub) : nil)
    }

    /// Nil if the club has left the data.
    func clubHome(_ club: Club) -> HomeTown? {
        stadiums.first { $0.clubID == club.id }.map { HomeTown(name: $0.name, coordinates: $0.coordinates) }
    }

    /// Saved IDs whose stadium has left the data are kept, but not listed or counted.
    var favourites: [Stadium] {
        stadiums.filter { favouriteIDs.contains($0.id) }
    }

    func isFavourite(_ stadium: Stadium) -> Bool {
        favouriteIDs.contains(stadium.id)
    }

    func toggleFavourite(_ stadium: Stadium) {
        setVisited(!isFavourite(stadium), stadiumID: stadium.id)
    }

    /// Marking a visit takes the stadium off Want to visit, even if it had been visited before.
    func setVisited(_ isVisited: Bool, stadiumID id: Int) {
        let now = Self.nextDate(after: changed[id], wantToVisitChanged[id])
        if isVisited {
            favouriteIDs.insert(id)
            wantToVisitIDs.remove(id)
            wantToVisitChanged[id] = now
        } else {
            favouriteIDs.remove(id)
        }
        changed[id] = now
        saveVisits()
        onVisitsChanged()
        onListsChanged()
    }

    /// Puts back a mark that the watch removed. Unlike a new visit, this leaves Want to visit alone.
    func restoreVisited(stadiumID id: Int) {
        let isWanted = wantToVisitIDs.contains(id)
        favouriteIDs.insert(id)
        changed[id] = Self.nextDate(after: changed[id], wantToVisitChanged[id])
        if isWanted { wantToVisitChanged[id] = Self.nextDate(after: changed[id]) }
        saveVisits()
        onVisitsChanged()
        onListsChanged()
    }

    /// Now, or just after the earlier changes if the other device's clock is ahead. Otherwise this change would lose to them.
    private static func nextDate(after earlier: Date?...) -> Date {
        max(.now, (earlier.compactMap { $0 }.max() ?? .distantPast) + 0.001)
    }

    /// Like `favourites`, this leaves out saved IDs whose stadium has left the data.
    var wantToVisit: [Stadium] {
        stadiums.filter { wantToVisitIDs.contains($0.id) }
    }

    func wantsToVisit(_ stadium: Stadium) -> Bool {
        wantToVisitIDs.contains(stadium.id)
    }

    /// A visited stadium can be added too, for a return trip.
    func toggleWantToVisit(_ stadium: Stadium) {
        if wantToVisitIDs.remove(stadium.id) == nil { wantToVisitIDs.insert(stadium.id) }
        wantToVisitChanged[stadium.id] = Self.nextDate(after: changed[stadium.id], wantToVisitChanged[stadium.id])
        saveVisits()
        onVisitsChanged()
        onListsChanged()
    }

    // MARK: - Syncing with the user's other device

    var savedVisits: SavedVisits {
        SavedVisits(visited: favouriteIDs, wantToVisit: wantToVisitIDs, changed: changed, wantToVisitChanged: wantToVisitChanged)
    }

    func merge(_ other: SavedVisits) {
        let merged = savedVisits.merged(with: other)
        guard merged != savedVisits else { return }
        favouriteIDs = merged.visited
        wantToVisitIDs = merged.wantToVisit
        changed = merged.changed
        wantToVisitChanged = merged.wantToVisitChanged
        saveVisits()
        onVisitsReceived()
        onListsChanged()
    }

    // MARK: - Syncing through iCloud, on the iPhone and iPad

    #if os(iOS)
    var wantToVisitList: WantToVisitList {
        WantToVisitList(stadiumIDs: wantToVisitIDs, changed: wantToVisitChanged)
    }

    /// Takes on what the visit log and iCloud agreed. `added` is when the newest visit to each stadium was added.
    func setFromCloud(visited: Set<Int>, added: [Int: Date], wantToVisit list: WantToVisitList) {
        guard visited != favouriteIDs || list != wantToVisitList else { return }
        for id in visited.subtracting(favouriteIDs) {
            // Later than any change the watch knows about, or it would undo this.
            changed[id] = max(added[id] ?? .now, (changed[id] ?? .distantPast) + 0.001)
        }
        for id in favouriteIDs.subtracting(visited) { changed[id] = Self.nextDate(after: changed[id]) }
        favouriteIDs = visited
        wantToVisitIDs = list.stadiumIDs
        wantToVisitChanged = list.changed
        saveVisits()
        onVisitsChanged()
    }
    #endif

    func setDetailedIDs(_ ids: Set<Int>) {
        guard ids != detailedIDs else { return }
        detailedIDs = ids
        storage.defaults.set(ids.sorted(), forKey: Self.detailedKey)
        #if os(iOS)
        onVisitsChanged()
        #endif
    }

    private func saveVisits() {
        storage.save(favouriteIDs)
        wantToVisitStorage.save(wantToVisitIDs)
        saveDates(changed, forKey: Self.changedKey)
        saveDates(wantToVisitChanged, forKey: Self.wantToVisitChangedKey)
    }

    private static func savedAwayDayMiles(in defaults: UserDefaults) -> Int {
        let saved = defaults.integer(forKey: awayDayMilesKey)
        return Profile.awayDayChoices.contains(saved) ? saved : Profile.default.awayDayMiles
    }

    /// Property lists only allow text as keys.
    private func saveDates(_ dates: [Int: Date], forKey key: String) {
        storage.defaults.set(Dictionary(uniqueKeysWithValues: dates.map { (String($0.key), $0.value) }), forKey: key)
    }

    private static func loadDates(forKey key: String, from defaults: UserDefaults) -> [Int: Date] {
        let saved = defaults.dictionary(forKey: key) as? [String: Date] ?? [:]
        return Dictionary(saved.compactMap { key, date in Int(key).map { ($0, date) } }, uniquingKeysWith: max)
    }
}
