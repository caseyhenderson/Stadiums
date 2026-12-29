import Foundation

/// A plain copy of a visit, in the form that's compared and sent to the user's other devices.
struct VisitCopy: Codable, Equatable, Sendable {
    var id: UUID
    var stadiumID: Int
    var date: Date?
    var homeTeam = ""
    var awayTeam = ""
    var homeClubID: String?
    var awayClubID: String?
    var homeScore: Int?
    var awayScore: Int?
    var companions = ""
    var note = ""
    var isQuick = false
    var created: Date
    /// When it was last edited. Each edit must be later than the one before, even if the clock has gone back.
    var changed: Date
    /// A deleted visit leaves an empty copy behind, so the user's other devices know to delete it too.
    /// It keeps `changed` from the visit it deleted, which shows whether another device has edited the visit since.
    var isDeleted = false

    var deleted: VisitCopy {
        VisitCopy(id: id, stadiumID: stadiumID, created: created, changed: changed, isDeleted: true)
    }

    /// Whether marking a stadium with one tap is all this says.
    var isBlank: Bool { isQuick && date == nil && !isDeleted }

    /// Chooses between two copies of the same visit. The later edit wins as a whole, as a mix of two scores would be
    /// worse than either. A deletion beats the version that was deleted, but not an edit it didn't know about.
    ///
    /// The result is the same whichever device works it out, so they always end up matching.
    func merged(with other: VisitCopy) -> VisitCopy {
        if self == other { return self }
        if changed != other.changed { return changed > other.changed ? self : other }
        if isDeleted != other.isDeleted { return isDeleted ? self : other }
        if isQuick != other.isQuick { return isQuick ? other : self }
        return tieBreaker > other.tieBreaker ? self : other
    }

    /// Only for two different versions with the same date, which shouldn't happen. Either would do if both devices agree.
    private var tieBreaker: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}

extension Collection where Element == VisitCopy {
    /// Marking a stadium with one tap on two devices, before they first sync, makes two blank visits. Only the oldest is
    /// needed. Visits with a date or any details are always kept, as they may be real return trips.
    var spareBlanks: [VisitCopy] {
        Dictionary(grouping: filter(\.isBlank), by: \.stadiumID).values.flatMap { blanks in
            blanks.sorted { ($0.created, $0.id.uuidString) < ($1.created, $1.id.uuidString) }.dropFirst()
        }
    }

    /// When the newest visit to each stadium was added.
    var latestAdded: [Int: Date] {
        Dictionary(filter { !$0.isDeleted }.map { ($0.stadiumID, $0.created) }, uniquingKeysWith: Swift.max)
    }
}

/// The user's "Want to visit" list, in the form sent to their other devices.
struct WantToVisitList: Codable, Equatable, Sendable {
    var stadiumIDs: Set<Int> = []
    /// When each stadium was last added or taken off.
    var changed: [Int: Date] = [:]

    /// The latest change to each stadium wins. A visit takes a stadium off the list, unless it was added again later for
    /// a return trip.
    ///
    /// `visitsAdded` comes from the visits, which are the same on every device, so they all reach the same answer.
    func merged(with other: WantToVisitList, visitsAdded: [Int: Date]) -> WantToVisitList {
        let dates = changed.merging(other.changed, uniquingKeysWith: max)
        let latest = SavedVisits.latest(stadiumIDs, changed, other.stadiumIDs, other.changed)
        return WantToVisitList(stadiumIDs: latest.filter { id in
            guard let added = visitsAdded[id] else { return true }
            return dates[id] ?? .distantPast > added
        }, changed: dates)
    }
}
