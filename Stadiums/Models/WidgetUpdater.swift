import Foundation
import Observation
import WidgetKit

/// Keeps the widgets' copy up to date, even when the app is opened in the background with no screen.
@MainActor
final class WidgetUpdater {
    private let userData: UserData
    private let file: URL?
    private let reload: () -> Void
    private var saved: WidgetSnapshot?

    init(userData: UserData, file: URL? = WidgetSnapshot.file,
         reload: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.userData = userData
        self.file = file
        self.reload = reload
        saved = WidgetSnapshot.load(from: file)
        update()
    }

    /// Notices which values were read, and runs again when any of them changes. SwiftUI does this for screens by itself.
    private func update() {
        let snapshot = withObservationTracking {
            WidgetSnapshot(userData)
        } onChange: { [weak self] in
            // This is called just before the change, so wait for it.
            Task { @MainActor in self?.update() }
        }
        guard snapshot != saved, let file, (try? snapshot.save(to: file)) != nil else { return }
        saved = snapshot
        reload()
    }
}

extension WidgetSnapshot {
    /// Counts the same way as the profile: a visited ground that has left the data isn't counted.
    @MainActor init(_ userData: UserData) {
        func count(_ stadiums: [Stadium], league: String?) -> Count {
            Count(league: league, visited: stadiums.count { userData.favouriteIDs.contains($0.id) }, total: stadiums.count)
        }
        let stadiums = userData.stadiums
        all = count(stadiums, league: nil)
        leagues = Stadium.Category.allCases.map { league in count(stadiums.filter { $0.category == league }, league: league.rawValue) }
    }
}
