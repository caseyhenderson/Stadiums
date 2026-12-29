import Foundation

/// The little that widgets need, copied from the app. The visits themselves stay where they are.
///
/// Widgets run apart from the app and can't see what it has saved. The app writes this to a folder they share, called
/// an App Group. The iPhone and watch each have their own.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Count: Codable, Equatable, Sendable {
        /// The league, as the app names it. Nil for every ground.
        var league: String?
        var visited: Int
        var total: Int
    }

    /// A dated visit for "On this day". Never its note, people or photos, as anyone can see a widget.
    struct Memory: Codable, Equatable, Sendable {
        var date: Date
        var ground: String
        /// Such as "Liverpool 2–1 Everton".
        var match: String?
    }

    var all: Count
    /// In the order the app shows them.
    var leagues: [Count]
    /// Newest first. Always empty on the watch, which doesn't have the visit log.
    var memories: [Memory] = []

    static let group = "group.caseyhenderson.Stadiums"

    /// Nil if the App Group isn't set up.
    static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "widgets.json")
    }

    /// Nil if the app hasn't been opened since widgets were added, or the file can't be read.
    static func load(from file: URL? = file) -> WidgetSnapshot? {
        file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func save(to file: URL) throws {
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    /// Nil if a league has left the app since it was chosen.
    func count(for league: String?) -> Count? {
        league == nil ? all : leagues.first { $0.league == league }
    }
}

extension WidgetSnapshot {
    /// The latest visit on this day in an earlier year, or else the latest visit. `years` is nil for the second.
    ///
    /// A visit on 29 February is shown on the 28th in other years.
    func memory(on day: Date, calendar: Calendar = .current) -> (memory: Memory, years: Int?)? {
        let today = calendar.dateComponents([.year, .month, .day], from: day)
        let isLeapYear = calendar.range(of: .day, in: .year, for: day)?.count == 366
        for memory in memories {
            var then = calendar.dateComponents([.year, .month, .day], from: memory.date)
            if then.month == 2, then.day == 29, !isLeapYear { then.day = 28 }
            guard then.month == today.month, then.day == today.day, let year = today.year, let thenYear = then.year,
                  thenYear < year else { continue }
            return (memory, year - thenYear)
        }
        return memories.first { $0.date <= day || calendar.isDate($0.date, inSameDayAs: day) }.map { ($0, nil) }
    }
}
