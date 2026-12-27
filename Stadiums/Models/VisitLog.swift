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
    var created = Date.now
    var changed = Date.now

    init(stadiumID: Int, date: Date? = nil) {
        self.stadiumID = stadiumID
        self.date = date
    }
}

/// Saves the user's visits on this device.
@MainActor
final class VisitLog {
    /// The app uses CloudKit for stadium data, so SwiftData would also start syncing visits unless told not to.
    static let standard = ModelConfiguration("Visits", cloudKitDatabase: .none)

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(configuration: ModelConfiguration = VisitLog.standard) throws {
        container = try ModelContainer(for: Visit.self, configurations: configuration)
    }

    func visits() throws -> [Visit] {
        try context.fetch(FetchDescriptor<Visit>())
    }

    /// Gives each visited stadium that isn't in the log a visit with no date. Safe to run more than once.
    func addMissingVisits(for stadiumIDs: Set<Int>) throws {
        let missing = stadiumIDs.subtracting(try visits().map(\.stadiumID))
        guard !missing.isEmpty else { return }
        for id in missing.sorted() { context.insert(Visit(stadiumID: id)) }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
