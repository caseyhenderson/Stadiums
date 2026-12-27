import Foundation
import WatchConnectivity

/// What one device has saved about visits, in the form sent to the other.
struct SavedVisits: Codable, Equatable {
    var visited: Set<Int> = []
    var wantToVisit: Set<Int> = []
    /// When each stadium was last changed. Those saved before syncing existed have no date.
    var changed: [Int: Date] = [:]

    private enum Status: Int { case neither, wantToVisit, visited }

    private func status(of id: Int) -> Status {
        visited.contains(id) ? .visited : wantToVisit.contains(id) ? .wantToVisit : .neither
    }

    /// Combines both devices. The latest change to each stadium wins, including taking it off a list.
    /// If neither has a later date, a visit beats Want to visit, which beats nothing, so the first sync loses no visits.
    ///
    /// The result is the same whichever device works it out, so they always end up matching.
    func merged(with other: SavedVisits) -> SavedVisits {
        var result = SavedVisits()
        result.changed = changed.merging(other.changed, uniquingKeysWith: max)
        for id in visited.union(wantToVisit).union(other.visited).union(other.wantToVisit) {
            let (mine, theirs) = (changed[id] ?? .distantPast, other.changed[id] ?? .distantPast)
            let (myStatus, theirStatus) = (status(of: id), other.status(of: id))
            let winner = mine == theirs ? (myStatus.rawValue > theirStatus.rawValue ? myStatus : theirStatus)
                : mine > theirs ? myStatus : theirStatus
            switch winner {
            case .visited: result.visited.insert(id)
            case .wantToVisit: result.wantToVisit.insert(id)
            case .neither: break
            }
        }
        return result
    }
}

/// Keeps visits and Want to visit the same on the iPhone and Apple Watch.
///
/// The two apps talk directly, so this needs no account or permission. The system holds the latest message until the
/// other app can take it, so they don't need to be open together. An iPad has no watch, so there it does nothing.
@MainActor
final class VisitSync: NSObject {
    private nonisolated static let key = "visits"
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
        try? WCSession.default.updateApplicationContext([Self.key: data])
    }

    private func receive(_ data: Data?) {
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
        Task { @MainActor in
            receive(waiting)
            send()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[Self.key] as? Data
        Task { @MainActor in receive(data) }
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
