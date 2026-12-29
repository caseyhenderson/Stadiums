import Foundation
import Observation
import WidgetKit

/// Keeps the widgets' copy up to date, even when the app is opened in the background with no screen.
@MainActor
final class WidgetUpdater {
    private let userData: UserData
    private let memories: () -> [WidgetSnapshot.Memory]
    private let file: URL?
    private let reload: () -> Void
    private var saved: WidgetSnapshot?

    /// `memories` is read again whenever anything it uses changes.
    init(userData: UserData, memories: @escaping () -> [WidgetSnapshot.Memory] = { [] }, file: URL? = WidgetSnapshot.file,
         reload: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.userData = userData
        self.memories = memories
        self.file = file
        self.reload = reload
        saved = WidgetSnapshot.load(from: file)
        update()
    }

    /// Notices which values were read, and runs again when any of them changes. SwiftUI does this for screens by itself.
    private func update() {
        let snapshot = withObservationTracking {
            WidgetSnapshot(userData, memories: memories())
        } onChange: { [weak self] in
            // This is called just before the change, so wait for it.
            Task { @MainActor in self?.update() }
        }
        save(snapshot)
    }

    /// Saves the latest without waiting to notice a change, for when the app is about to be suspended.
    func saveNow() {
        save(WidgetSnapshot(userData, memories: memories()))
    }

    private func save(_ snapshot: WidgetSnapshot) {
        guard snapshot != saved, let file, (try? snapshot.save(to: file)) != nil else { return }
        saved = snapshot
        reload()
    }
}

extension WidgetSnapshot {
    /// Counts the same way as the profile: a visited ground that has left the data isn't counted.
    @MainActor init(_ userData: UserData, memories: [Memory] = []) {
        func count(_ stadiums: [Stadium], league: String?) -> Count {
            Count(league: league, visited: stadiums.count { userData.favouriteIDs.contains($0.id) }, total: stadiums.count)
        }
        let stadiums = userData.stadiums
        self.memories = memories
        all = count(stadiums, league: nil)
        leagues = Stadium.Category.allCases.map { league in count(stadiums.filter { $0.category == league }, league: league.rawValue) }
    }
}

#if os(iOS)
extension VisitLog {
    /// Visits with a date, newest first. A ground that has left the data has no name to show, so it's left out.
    func memories(in stadiums: [Stadium]) -> [WidgetSnapshot.Memory] {
        let names = Dictionary(stadiums.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return visits.compactMap { visit in
            guard let date = visit.date, let ground = names[visit.stadiumID] else { return nil }
            return WidgetSnapshot.Memory(date: date, ground: ground, match: visit.matchText)
        }
    }
}
#endif
