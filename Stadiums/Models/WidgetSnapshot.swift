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

    var all: Count
    /// In the order the app shows them.
    var leagues: [Count]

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
