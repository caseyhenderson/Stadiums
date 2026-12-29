import Foundation
import SwiftData

/// A photo in the form that's sent to the user's other devices. Its picture never changes.
struct PhotoCopy: Equatable, Sendable {
    var id: UUID
    var visitID: UUID
    var created: Date
    var data: Data?
    /// Taken out of a visit that's still there.
    var isDeleted = false
}

/// Something kept in iCloud.
enum LogItem: Equatable, Sendable {
    case visit(VisitCopy), photo(PhotoCopy), wantToVisit(WantToVisitList)

    var id: LogItemID {
        switch self {
        case .visit(let visit): .visit(visit.id)
        case .photo(let photo): .photo(photo.id)
        case .wantToVisit: .wantToVisit
        }
    }
}

enum LogItemID: Hashable, Sendable {
    case visit(UUID), photo(UUID), wantToVisit
}

/// What this device knows about iCloud. It's kept in its own file, so the visit log doesn't change to suit syncing.
struct LogSyncState: Codable, Equatable {
    /// Whose iCloud this is, so one person's visits are never mixed into another's. Nil until syncing first starts.
    var accountID: String?
    /// How far `CKSyncEngine` has got. Without it, everything is fetched again, which does no harm.
    var engine: Data?
    /// CloudKit's own details for each record, by name. It uses them to notice when two devices change the same one.
    var records: [String: Data] = [:]

    /// The versions last known to be in iCloud. Anything different on this device still needs sending.
    var visits: [UUID: VisitCopy] = [:]
    var photos: Set<UUID> = []
    var wantToVisit: WantToVisitList?

    /// Deleted here, but iCloud hasn't been told yet.
    var deletedVisits: [UUID: VisitCopy] = [:]
    /// Each photo with its visit.
    var deletedPhotos: [UUID: UUID] = [:]
    /// The photos of each visit in `deletedVisits`.
    var photosOfDeleted: [UUID: [UUID]] = [:]
    /// Photos whose visit iCloud knows is deleted, so they can go too.
    var unneededPhotos: Set<UUID> = []
    /// Each photo that arrived before its visit.
    var waitingPhotos: [UUID: UUID] = [:]
}

/// Works out what to send to iCloud, and combines what arrives with the visit log.
///
/// It knows nothing about CloudKit, so the tests can run it with a pretend iCloud. `CloudKitLog` does the sending.
@MainActor
final class LogSync {
    private(set) var state: LogSyncState
    private let log: VisitLog
    private let userData: UserData
    private let saveState: (LogSyncState) -> Void
    /// Called when there may be something new to send.
    var onUnsent: () -> Void = {}

    init(log: VisitLog, userData: UserData, state: LogSyncState, saveState: @escaping (LogSyncState) -> Void) {
        self.log = log
        self.userData = userData
        self.state = state
        self.saveState = saveState
        log.onSaved = { [weak self] in self?.noteSaved($0) }
        userData.onListsChanged = { [weak self] in self?.onUnsent() }
    }

    func updateState(_ change: (inout LogSyncState) -> Void) {
        let before = state
        change(&state)
        if state != before { saveState(state) }
    }

    // MARK: - Sending

    /// Everything that's different from iCloud. It's worked out afresh each time, so nothing is missed if the app stops
    /// before a change is sent.
    var unsent: [LogItemID] {
        var ids = log.visits.filter { state.visits[$0.id] != $0.copy }.map { LogItemID.visit($0.id) }
        let live = Set(log.visits.map(\.id))
        ids += state.deletedVisits.keys.filter { !live.contains($0) }.map { .visit($0) }
        ids += log.visits.flatMap { $0.photos ?? [] }
            .filter { !state.photos.contains($0.id) && $0.data != nil }.map { .photo($0.id) }
        ids += state.deletedPhotos.keys.map { .photo($0) }
        let list = userData.wantToVisitList
        if list != state.wantToVisit ?? WantToVisitList() { ids.append(.wantToVisit) }
        return ids
    }

    /// The latest version to send. Nil if there's no longer anything to send.
    func item(for id: LogItemID) -> LogItem? {
        switch id {
        case .visit(let id):
            if let visit = log.visits.first(where: { $0.id == id }) { return .visit(visit.copy) }
            return state.deletedVisits[id].map { .visit($0) }
        case .photo(let id):
            if let visitID = state.deletedPhotos[id] {
                return .photo(PhotoCopy(id: id, visitID: visitID, created: .distantPast, isDeleted: true))
            }
            for visit in log.visits {
                guard let photo = visit.photos?.first(where: { $0.id == id }), let data = photo.data else { continue }
                return .photo(PhotoCopy(id: id, visitID: visit.id, created: photo.created, data: data))
            }
            return nil
        case .wantToVisit:
            return .wantToVisit(userData.wantToVisitList)
        }
    }

    /// iCloud has saved this version. The user may have changed it again since, which `unsent` will notice.
    func confirmSaved(_ item: LogItem) {
        updateState { state in
            switch item {
            case .visit(let visit):
                state.visits[visit.id] = visit
                guard visit.isDeleted, state.deletedVisits[visit.id] == visit else { return }
                state.deletedVisits[visit.id] = nil
                state.unneededPhotos.formUnion(state.photosOfDeleted.removeValue(forKey: visit.id) ?? [])
            case .photo(let photo):
                if photo.isDeleted {
                    state.deletedPhotos[photo.id] = nil
                } else {
                    state.photos.insert(photo.id)
                }
            case .wantToVisit(let list):
                state.wantToVisit = list
            }
        }
    }

    func confirmErased(photoID id: UUID) {
        updateState { $0.unneededPhotos.remove(id) }
    }

    private func noteSaved(_ deletions: VisitLog.Deletions) {
        // Before syncing first starts, iCloud has nothing to delete.
        if state.accountID != nil {
            updateState { state in
                for (visit, photoIDs) in deletions.visits {
                    state.deletedVisits[visit.id] = visit.deleted
                    state.photosOfDeleted[visit.id] = photoIDs.filter { state.photos.contains($0) }
                    state.photos.subtract(photoIDs)
                }
                for photo in deletions.photos {
                    state.deletedPhotos[photo.id] = photo.visitID
                    state.photos.remove(photo.id)
                }
            }
        }
        onUnsent()
    }

    // MARK: - Receiving

    /// Combines items from iCloud with this device's. Returns any that need fetching again.
    ///
    /// Throws if the log can't be saved. Nothing is changed then, so the same items must be fetched again later.
    @discardableResult
    func receive(_ items: [LogItem], erasedPhotos: [UUID] = []) throws -> [LogItemID] {
        var next = state
        var missing: [LogItemID] = []
        var live = Dictionary(log.visits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let context = log.context

        // Visits first, as the photos and the list depend on them.
        for case .visit(let theirs) in items {
            let mine = live[theirs.id]?.copy ?? next.deletedVisits[theirs.id]
            let result = mine?.merged(with: theirs) ?? theirs
            next.visits[theirs.id] = theirs
            if result.isDeleted {
                if let visit = live.removeValue(forKey: theirs.id) {
                    next.photos.subtract((visit.photos ?? []).map(\.id))
                    context.delete(visit)
                }
                // If iCloud already knew, there's nothing left to tell it.
                if theirs.isDeleted {
                    next.deletedVisits[theirs.id] = nil
                    next.photosOfDeleted[theirs.id] = nil
                }
                continue
            }
            if let visit = live[theirs.id] {
                if visit.copy != result { visit.apply(result) }
            } else {
                let visit = Visit(result)
                context.insert(visit)
                live[theirs.id] = visit
                // It was deleted here, but edited elsewhere, so bring its photos back too.
                next.deletedVisits[theirs.id] = nil
                missing += (next.photosOfDeleted.removeValue(forKey: theirs.id) ?? []).map { .photo($0) }
            }
        }

        var savedPhotos: [UUID: VisitPhoto] = [:]
        for photo in try context.fetch(FetchDescriptor<VisitPhoto>()) where !photo.isDeleted { savedPhotos[photo.id] = photo }
        for case .photo(let theirs) in items {
            if theirs.isDeleted {
                if let photo = savedPhotos.removeValue(forKey: theirs.id) { context.delete(photo) }
                next.photos.remove(theirs.id)
                next.deletedPhotos[theirs.id] = nil
                next.waitingPhotos[theirs.id] = nil
                continue
            }
            // Skips any that can't be read. The photo stays in iCloud, and other devices still have it.
            guard let data = theirs.data, next.deletedPhotos[theirs.id] == nil,
                  live[theirs.visitID] != nil || next.visits[theirs.visitID] == nil else { continue }
            next.photos.insert(theirs.id)
            guard savedPhotos[theirs.id] == nil else { continue }
            let photo = VisitPhoto(id: theirs.id, created: theirs.created, data: data)
            context.insert(photo)
            savedPhotos[theirs.id] = photo
            next.waitingPhotos[theirs.id] = theirs.visitID
        }
        for (id, visitID) in next.waitingPhotos {
            if let photo = savedPhotos[id], let visit = live[visitID] {
                photo.visit = visit
                next.waitingPhotos[id] = nil
            } else if next.visits[visitID]?.isDeleted == true {
                if let photo = savedPhotos[id] { context.delete(photo) }
                next.photos.remove(id)
                next.waitingPhotos[id] = nil
            }
        }
        // Erased with a visit that had been edited here, so the visit stays. If the photo is still here, it's sent again.
        next.photos.subtract(erasedPhotos)

        // Both devices had marked a stadium before they first synced.
        var spares: [UUID] = []
        for spare in live.values.map(\.copy).spareBlanks {
            guard let visit = live.removeValue(forKey: spare.id) else { continue }
            context.delete(visit)
            next.deletedVisits[spare.id] = spare.deleted
            spares.append(spare.id)
        }

        let copies = live.values.map(\.copy)
        var list = userData.wantToVisitList
        for case .wantToVisit(let theirs) in items {
            next.wantToVisit = theirs
            list = list.merged(with: theirs, visitsAdded: copies.latestAdded)
        }
        // A visit that's just arrived may take a stadium off the list.
        list = list.merged(with: WantToVisitList(), visitsAdded: copies.latestAdded)

        try log.saveFromCloud()
        userData.setFromCloud(visited: Set(copies.map(\.stadiumID)), added: copies.latestAdded, wantToVisit: list)
        updateState { $0 = next }
        return missing
    }

    // MARK: - Starting again

    /// Forgets what's in iCloud, so everything here is compared with it again. Deletions are kept, as they still need sending.
    func forgetCloud() {
        updateState { state in
            state.engine = nil
            state.records = [:]
            state.visits = [:]
            state.photos = []
            state.wantToVisit = nil
        }
    }

    /// If the log has lost visits without the user deleting them, such as after a fault, they're fetched again. They must
    /// never be taken for deletions, which would delete them everywhere.
    func checkForLosses() {
        let live = Set(log.visits.map(\.id))
        let photos = Set(log.visits.flatMap { $0.photos ?? [] }.map(\.id))
        let lostVisits = state.visits.values.filter { !$0.isDeleted && !live.contains($0.id) && state.deletedVisits[$0.id] == nil }
        let lostPhotos = state.photos.subtracting(photos).subtracting(state.waitingPhotos.keys)
        guard !lostVisits.isEmpty || !lostPhotos.isEmpty else { return }
        updateState { state in
            state.engine = nil
            for visit in lostVisits { state.visits[visit.id] = nil }
            state.photos.subtract(lostPhotos)
        }
    }
}
