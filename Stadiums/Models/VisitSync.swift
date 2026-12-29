import Foundation
import WatchConnectivity

/// What one device has saved about visits, in the form sent to the other.
struct SavedVisits: Codable, Equatable {
    var visited: Set<Int> = []
    var wantToVisit: Set<Int> = []
    /// When each stadium was last marked or unmarked as visited. Those saved before syncing existed have no date.
    var changed: [Int: Date] = [:]
    /// When each stadium was last added to or taken off Want to visit.
    var wantToVisitChanged: [Int: Date] = [:]

    /// Combines both devices. The latest change to each list wins, including taking a stadium off it.
    /// If neither has a later date, being on the list wins, so the first sync loses no visits.
    ///
    /// The result is the same whichever device works it out, so they always end up matching.
    func merged(with other: SavedVisits) -> SavedVisits {
        var result = SavedVisits()
        result.changed = changed.merging(other.changed, uniquingKeysWith: max)
        result.wantToVisitChanged = wantToVisitChanged.merging(other.wantToVisitChanged, uniquingKeysWith: max)
        result.visited = Self.latest(visited, changed, other.visited, other.changed)
        result.wantToVisit = Self.latest(wantToVisit, wantToVisitChanged, other.wantToVisit, other.wantToVisitChanged)
            // A visit takes a stadium off the list, unless it was added again later for a return trip.
            .filter { id in
                !result.visited.contains(id)
                    || result.wantToVisitChanged[id] ?? .distantPast > result.changed[id] ?? .distantPast
            }
        return result
    }

    private static func latest(_ mine: Set<Int>, _ myDates: [Int: Date], _ theirs: Set<Int>, _ theirDates: [Int: Date]) -> Set<Int> {
        mine.union(theirs).filter { id in
            let (myDate, theirDate) = (myDates[id] ?? .distantPast, theirDates[id] ?? .distantPast)
            return myDate == theirDate || (myDate > theirDate ? mine : theirs).contains(id)
        }
    }
}

/// Keeps visits and Want to visit the same on the iPhone and Apple Watch.
///
/// The two apps talk directly, so this needs no account or permission. The system holds the latest message until the
/// other app can take it, so they don't need to be open together. An iPad has no watch, so there it does nothing.
@MainActor
final class VisitSync: NSObject {
    private nonisolated static let key = "visits"
    private nonisolated static let detailedKey = "detailed"
    private let userData: UserData

    init(userData: UserData) {
        self.userData = userData
        super.init()
        guard WCSession.isSupported() else { return }
        userData.onVisitsChanged = { [weak self] in self?.send() }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func send() {
        guard WCSession.default.activationState == .activated,
              let data = try? JSONEncoder().encode(userData.savedVisits) else { return }
        // Fails if the other app isn't installed. Everything is sent again when that changes.
        var context: [String: Any] = [Self.key: data]
        #if os(iOS)
        context[Self.detailedKey] = userData.detailedIDs.sorted()
        #endif
        try? WCSession.default.updateApplicationContext(context)
    }

    #if os(watchOS)
    /// Waits for anything the system opened the app to deliver, then saves it. The app may be suspended straight after.
    func finishReceiving() async {
        let session = WCSession.default
        // Gives up after five seconds. Whatever is left arrives the next time the app opens.
        for _ in 0..<50 where session.activationState != .activated || session.hasContentPending {
            guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
        }
        // The usual delivery may still be waiting its turn. Reading the same message twice does no harm.
        receive(session.receivedApplicationContext)
    }
    #endif

    private func receive(_ context: [String: Any]) {
        receive(context[Self.key] as? Data, detailed: context[Self.detailedKey] as? [Int])
    }

    private func receive(_ data: Data?, detailed: [Int]?) {
        #if os(watchOS)
        if let detailed { userData.setDetailedIDs(Set(detailed)) }
        #endif
        guard let data, let theirs = try? JSONDecoder().decode(SavedVisits.self, from: data) else { return }
        userData.merge(theirs)
        // Reply only if the other device is missing something, or they'd go on for ever.
        if userData.savedVisits != theirs { send() }
    }
}

extension VisitSync: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        let waiting = session.receivedApplicationContext[Self.key] as? Data
        let detailed = session.receivedApplicationContext[Self.detailedKey] as? [Int]
        Task { @MainActor in
            receive(waiting, detailed: detailed)
            send()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[Self.key] as? Data
        let detailed = context[Self.detailedKey] as? [Int]
        Task { @MainActor in receive(data, detailed: detailed) }
    }

    #if os(iOS)
    /// The watch app may have just been installed.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in send() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Someone has changed to a different watch.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
    #else
    /// The watch often finds the iPhone app a few seconds after opening, and anything sent before then is lost.
    nonisolated func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        Task { @MainActor in send() }
    }
    #endif
}
