import Foundation
import SwiftData

/// One visit to a stadium. A stadium can have several.
///
/// Every property is optional or has a default, and none is marked unique, because syncing through iCloud needs both.
@Model
final class Visit {
    /// Made on the device, so copies of the same visit can be recognised.
    var id = UUID()
    var stadiumID = 0
    /// Empty when the date isn't known, as with visits saved before the log existed.
    var date: Date?
    /// Names, so any team can be entered. The club IDs are filled in when it's a club in the app.
    var homeTeam = ""
    var awayTeam = ""
    var homeClubID: String?
    var awayClubID: String?
    var homeScore: Int?
    var awayScore: Int?
    var companions = ""
    var note = ""
    /// Marked with one tap and never edited, so there's nothing to lose by unmarking it.
    var isQuick = false
    var created = Date.now
    var changed = Date.now

    init(stadiumID: Int, date: Date? = nil, isQuick: Bool = false) {
        self.stadiumID = stadiumID
        self.date = date
        self.isQuick = isQuick
    }
}

/// The user's visits, saved on this device.
///
/// `UserData` keeps the simple list of visited stadiums that the watch, syncing and progress use. Changes made here
/// are passed on to it, and changes from the watch are copied from it.
@MainActor @Observable
final class VisitLog {
    /// The app uses CloudKit for stadium data, so SwiftData would also start syncing visits unless told not to.
    static let standard = ModelConfiguration("Visits", cloudKitDatabase: .none)

    /// Newest first, then those with no date.
    private(set) var visits: [Visit] = []

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let userData: UserData
    private var context: ModelContext { container.mainContext }

    init(userData: UserData, configuration: ModelConfiguration = VisitLog.standard) throws {
        self.userData = userData
        container = try ModelContainer(for: Visit.self, configurations: configuration)
        try reload()
        matchAtLaunch()
        userData.onVisitsReceived = { [weak self] in self?.copyChangesFromWatch() }
    }

    func visits(to stadiumID: Int) -> [Visit] {
        visits.filter { $0.stadiumID == stadiumID }
    }

    /// Marks a stadium as visited with one tap. There's no date, as it's often a visit from years ago.
    func markVisited(stadiumID: Int) {
        context.insert(Visit(stadiumID: stadiumID, isQuick: true))
        // If this fails the stadium is still marked, and the visit is added at the next launch.
        try? save()
        userData.setVisited(true, stadiumID: stadiumID)
    }

    /// Deletes every visit to a stadium, so it no longer counts as visited.
    func deleteAll(stadiumID: Int) {
        for visit in visits(to: stadiumID) { context.delete(visit) }
        guard (try? save()) != nil else { return }
        userData.setVisited(false, stadiumID: stadiumID)
    }

    // MARK: - Matching the list of visited stadiums

    /// Anything in either place ends up in both, so a problem with one never loses a visit.
    private func matchAtLaunch() {
        let logged = Set(visits.map(\.stadiumID))
        let visited = userData.favouriteIDs
        for id in visited.subtracting(logged).sorted() { context.insert(Visit(stadiumID: id, isQuick: true)) }
        // If this fails, it's tried again next time.
        try? save()
        for id in logged.subtracting(visited) { userData.restoreVisited(stadiumID: id) }
    }

    private func copyChangesFromWatch() {
        let visited = userData.favouriteIDs
        let logged = Set(visits.map(\.stadiumID))
        for id in visited.subtracting(logged).sorted() {
            // Marked on the watch, most likely at the ground, so the day it was marked is the date.
            context.insert(Visit(stadiumID: id, date: userData.changed[id], isQuick: true))
        }
        for visit in visits where !visited.contains(visit.stadiumID) && visit.isQuick { context.delete(visit) }
        try? save()
        // The watch can't delete a visit with details, so put the mark back.
        for id in Set(visits.map(\.stadiumID)).subtracting(visited) { userData.restoreVisited(stadiumID: id) }
    }

    // MARK: - Saving

    private func save() throws {
        defer { try? reload() }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func reload() throws {
        visits = try context.fetch(FetchDescriptor<Visit>()).sorted {
            ($0.date ?? .distantPast, $0.created) > ($1.date ?? .distantPast, $1.created)
        }
        userData.setDetailedIDs(Set(visits.filter { !$0.isQuick }.map(\.stadiumID)))
    }
}
