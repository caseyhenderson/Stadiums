import Foundation
import UserNotifications

/// Logs a visit from outside the app's own screens: the button on an arrival alert, Siri or Shortcuts.
///
/// It's the same as marking a stadium on the watch: a one-tap visit with a date, to fill in later.
@MainActor
final class CheckIn {
    enum Outcome: Equatable {
        /// `wasWanted` is whether this took the stadium off Want to visit, so undoing it can put it back.
        case logged(visitID: UUID, wasWanted: Bool)
        case alreadyLogged
        case failed
    }

    enum UndoOutcome {
        case removed, hasDetails, failed
    }

    private let userData: UserData
    /// Empty if the log can't be opened.
    private let log: VisitLog?

    init(userData: UserData, log: VisitLog?) {
        self.userData = userData
        self.log = log
    }

    func logVisit(stadiumID: Int, on date: Date = .now) -> Outcome {
        guard let log else { return .failed }
        let wasWanted = userData.wantToVisitIDs.contains(stadiumID)
        do {
            guard let visit = try log.addQuickVisit(stadiumID: stadiumID, on: date) else { return .alreadyLogged }
            return .logged(visitID: visit.id, wasWanted: wasWanted)
        } catch {
            return .failed
        }
    }

    func undo(visitID: UUID, wasWanted: Bool) -> UndoOutcome {
        guard let log else { return .failed }
        // Already deleted in the app, which is what the user wants.
        guard let visit = log.visits.first(where: { $0.id == visitID }) else { return .removed }
        guard visit.isQuick else { return .hasDetails }
        let stadiumID = visit.stadiumID
        guard (try? log.delete(visit)) != nil else { return .failed }
        if wasWanted, let stadium = stadium(stadiumID), !userData.wantsToVisit(stadium) { userData.toggleWantToVisit(stadium) }
        return .removed
    }

    func stadium(_ id: Int) -> Stadium? {
        userData.stadiums.first { $0.id == id }
    }
}

// MARK: - Alerts

/// What someone did with an alert.
enum AlertAction: Equatable {
    case open(stadiumID: Int)
    case logVisit(stadiumID: Int, date: Date)
    case undo(visitID: UUID, stadiumID: Int, wasWanted: Bool)

    static let logVisitButton = "logVisit", undoButton = "undoVisit"
    static let stadiumIDKey = "stadiumID", visitIDKey = "visitID", wasWantedKey = "wasWanted"

    /// `date` is when the alert appeared. Someone who answers it the next morning was there the day before.
    init?(button: String, info: [AnyHashable: Any], date: Date) {
        guard let stadiumID = info[Self.stadiumIDKey] as? Int else { return nil }
        switch button {
        case UNNotificationDefaultActionIdentifier: // The alert itself was tapped.
            self = .open(stadiumID: stadiumID)
        case Self.logVisitButton:
            self = .logVisit(stadiumID: stadiumID, date: date)
        case Self.undoButton:
            guard let visitID = (info[Self.visitIDKey] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
            self = .undo(visitID: visitID, stadiumID: stadiumID, wasWanted: info[Self.wasWantedKey] as? Bool ?? false)
        default:
            return nil
        }
    }
}

/// The kinds of alert, each with its own buttons. Neither opens the app, so a tap on the watch is handled by the iPhone.
enum AlertKind: String, CaseIterable {
    case arrival, visitLogged

    var category: UNNotificationCategory {
        let button = switch self {
        case .arrival:
            UNNotificationAction(identifier: AlertAction.logVisitButton, title: "Log Visit")
        case .visitLogged:
            // Marked destructive so that Double Tap on the watch, which presses the first safe button, can't undo it.
            UNNotificationAction(identifier: AlertAction.undoButton, title: "Undo", options: .destructive)
        }
        return UNNotificationCategory(identifier: rawValue, actions: [button], intentIdentifiers: [])
    }
}

extension CheckIn {
    /// Does what was asked for. Returns a silent alert that says what happened, if the user needs to know.
    func answer(_ action: AlertAction) -> UNNotificationRequest? {
        switch action {
        case .open:
            return nil
        case .logVisit(let stadiumID, let date):
            let name = stadium(stadiumID)?.name ?? "this stadium"
            switch logVisit(stadiumID: stadiumID, on: date) {
            case .logged(let visitID, let wasWanted):
                return reply("Visit to \(name) logged", "Add the score and photos when you're ready.", stadiumID,
                             kind: .visitLogged, info: [AlertAction.visitIDKey: visitID.uuidString, AlertAction.wasWantedKey: wasWanted])
            case .alreadyLogged:
                return reply("Already in your journal", "You've logged a visit to \(name) for that day.", stadiumID)
            case .failed:
                return reply("Visit to \(name) not logged", "Something went wrong. Open Stadiums to log it.", stadiumID)
            }
        case .undo(let visitID, let stadiumID, let wasWanted):
            let name = stadium(stadiumID)?.name ?? "this stadium"
            switch undo(visitID: visitID, wasWanted: wasWanted) {
            case .removed:
                return nil
            case .hasDetails:
                return reply("Visit to \(name) kept", "You've added details since. You can delete it in the app.", stadiumID)
            case .failed:
                return reply("Visit to \(name) not removed", "Something went wrong. You can delete it in the app.", stadiumID)
            }
        }
    }

    private func reply(_ title: String, _ body: String, _ stadiumID: Int, kind: AlertKind? = nil,
                       info: [String: Any] = [:]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = info.merging([AlertAction.stadiumIDKey: stadiumID]) { $1 }
        if let kind { content.categoryIdentifier = kind.rawValue }
        // The same name each time, so a newer reply replaces an older one. No trigger means it appears now.
        return UNNotificationRequest(identifier: "reply-\(stadiumID)", content: content, trigger: nil)
    }
}
