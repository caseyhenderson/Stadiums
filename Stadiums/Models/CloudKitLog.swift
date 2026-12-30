import CloudKit
import Observation
import os

/// Syncs the visit log through the user's own iCloud. The developer can't read any of it.
///
/// `CKSyncEngine` decides when to send and fetch, and tries again after a lost connection. SwiftData could sync by itself,
/// but it deletes everything from the device when someone signs out of iCloud. Here, nothing that happens to an iCloud
/// account ever deletes a visit from the device.
@MainActor @Observable
final class CloudKitLog {
    enum Status: Equatable {
        case off, waiting, upToDate, signedOut, storageFull
        /// Someone is signed in, but the device can't use their iCloud at the moment.
        case notReady
        /// Someone else has signed in to iCloud. Nothing is sent until the user says so.
        case differentAccount
        /// The iCloud copy was deleted, in Settings or on another device, so syncing was turned off.
        case removed
        case failed
    }

    private(set) var status: Status = .off
    /// Nil until the user has chosen.
    private(set) var isOn: Bool?

    nonisolated static let key = "syncsVisitsWithICloud"
    nonisolated static let zoneID = CKRecordZone.ID(zoneName: "Visits")
    private static let logger = Logger(subsystem: "caseyhenderson.Stadiums", category: "iCloud")

    @ObservationIgnored let sync: LogSync
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var engine: CKSyncEngine?
    @ObservationIgnored private var isStarting = false
    /// Asked to start again while already starting. The account may have changed since it was checked.
    @ObservationIgnored private var shouldCheckAgain = false
    @ObservationIgnored private var isWatchingAccount = false
    /// Set by a problem that trying again straight away won't fix. Cleared when the app is next opened.
    @ObservationIgnored private var isBlocked = false
    @ObservationIgnored private var otherAccountID: String?
    /// For the UI tests, which must never reach a real iCloud account.
    @ObservationIgnored private let isPretend: Bool
    /// For the unit tests. Nil asks iCloud.
    @ObservationIgnored private let pretendAccountStatus: (() -> CKAccountStatus)?

    /// Kept, because account changes are only announced while there's a container.
    @ObservationIgnored private lazy var container = CKContainer(identifier: CloudKitStadiums.containerID)
    private var database: CKDatabase { container.privateCloudDatabase }

    init(sync: LogSync, defaults: UserDefaults = .standard, isPretend: Bool = false, pretendAccountStatus: (() -> CKAccountStatus)? = nil) {
        self.sync = sync
        self.defaults = defaults
        self.isPretend = isPretend
        self.pretendAccountStatus = pretendAccountStatus
        isOn = defaults.object(forKey: Self.key) == nil ? nil : defaults.bool(forKey: Self.key)
        sync.onUnsent = { [weak self] in self?.queueUnsent() }
    }

    // MARK: - The user's choices

    // Not in a `didSet`, which `@Observable` also runs when `init` sets the value.
    private func remember(isOn: Bool) {
        self.isOn = isOn
        defaults.set(isOn, forKey: Self.key)
    }

    func turnOn() {
        remember(isOn: true)
        status = .waiting
        Task { await start() }
    }

    func turnOff() {
        remember(isOn: false)
        stop(.off)
    }

    /// Whether this device has put anything in iCloud that could be deleted.
    var hasCloudCopy: Bool { sync.state.accountID != nil }

    /// Leaves this device's visits alone. The user's other devices turn syncing off when they notice.
    func deleteFromCloud() async throws {
        // Someone else may have signed in since, and theirs mustn't be touched.
        guard !isPretend, try await container.userRecordID().recordName == sync.state.accountID else { throw CKError(.notAuthenticated) }
        let wasOn = isOn
        stop(.waiting)
        do {
            _ = try await database.deleteRecordZone(withID: Self.zoneID)
        } catch let error as CKError where [.zoneNotFound, .userDeletedZone].contains(error.code) {
            // Already gone.
        } catch {
            status = .failed
            if wasOn == true { await start() } else { status = .off }
            throw error
        }
        remember(isOn: false)
        startAgain(as: nil)
        status = .off
    }

    /// The user wants this device's visits in the iCloud account that's signed in now.
    func useDifferentAccount() {
        guard let otherAccountID else { return }
        startAgain(as: otherAccountID)
        self.otherAccountID = nil
        turnOn()
    }

    // MARK: - Starting and stopping

    /// Safe to call often. The app calls it each time it's opened.
    func start() async {
        guard isOn == true else { return }
        guard !isStarting else { return shouldCheckAgain = true }
        guard !isPretend else { return status = .signedOut }
        isStarting = true
        defer { isStarting = false }
        watchAccount()
        repeat {
            shouldCheckAgain = false
            await connect()
        } while shouldCheckAgain && engine == nil && isOn == true
    }

    private func connect() async {
        isBlocked = false
        if let engine {
            queueUnsent()
            try? await engine.fetchChanges()
            updateStatus()
            return
        }
        // Keeps any message about the account until there's a new answer, so it doesn't flicker.
        if ![.signedOut, .notReady].contains(status) { status = .waiting }
        do {
            let problem = Self.problem(with: try await accountStatus())
            guard isOn == true else { return }
            if let problem { return status = problem }
            status = .waiting
            let account = try await container.userRecordID().recordName
            guard isOn == true, accept(account: account) else { return }
        } catch {
            Self.logger.error("Couldn't check the iCloud account: \(error)")
            // Offline. The next opening tries again.
            return
        }
        sync.checkForLosses()
        let saved = sync.state.engine.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(database: database, stateSerialization: saved, delegate: self))
        self.engine = engine
        if saved == nil { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))]) }
        // Fetching first means that a new device sends only what iCloud doesn't have.
        try? await engine.fetchChanges()
        queueUnsent()
        updateStatus()
    }

    private func accountStatus() async throws -> CKAccountStatus {
        if let pretendAccountStatus { return pretendAccountStatus() }
        return try await container.accountStatus()
    }

    /// Nil if the account can be used.
    private static func problem(with account: CKAccountStatus) -> Status? {
        switch account {
        case .available: nil
        case .noAccount: .signedOut
        default: .notReady
        }
    }

    /// Tries again when the user signs in, or iCloud becomes ready. Once syncing has started, `CKSyncEngine` watches the account itself.
    private func watchAccount() {
        guard !isWatchingAccount else { return }
        isWatchingAccount = true
        let changes = NotificationCenter.default.notifications(named: .CKAccountChanged)
        Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                if engine == nil, status != .failed { await start() }
            }
        }
    }

    private func stop(_ status: Status) {
        engine = nil
        self.status = status
    }

    private func startAgain(as accountID: String?) {
        sync.updateState { $0 = LogSyncState(accountID: accountID) }
    }

    /// Whether this is the same person as before. The first account to sync becomes theirs.
    func accept(account: String) -> Bool {
        if let mine = sync.state.accountID, mine != account {
            otherAccountID = account
            stop(.differentAccount)
            return false
        }
        if sync.state.accountID == nil { sync.updateState { $0.accountID = account } }
        return true
    }

    // MARK: - Sending

    private func queueUnsent() {
        guard let engine, !isBlocked else { return }
        let saves = sync.unsent.map { CKSyncEngine.PendingRecordZoneChange.saveRecord($0.recordID) }
        let deletions = sync.state.unneededPhotos.map { CKSyncEngine.PendingRecordZoneChange.deleteRecord(LogItemID.photo($0).recordID) }
        guard !saves.isEmpty || !deletions.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges: saves + deletions)
        status = .waiting
    }

    /// Nil if it's been dealt with since it was queued.
    private func record(for id: CKRecord.ID) -> CKRecord? {
        guard let itemID = LogItemID(id), let item = sync.item(for: itemID) else { return nil }
        let record = sync.state.records[id.recordName].flatMap(CKRecord.init(savedDetails:))
            ?? CKRecord(recordType: itemID.recordType, recordID: id)
        do {
            try item.fill(record)
            return record
        } catch {
            Self.logger.error("Couldn't prepare \(id.recordName): \(error)")
            return nil
        }
    }

    private func updateStatus() {
        guard engine != nil, !isBlocked else { return }
        status = sync.unsent.isEmpty && sync.state.unneededPhotos.isEmpty ? .upToDate : .waiting
    }

    // MARK: - What iCloud says

    func receive(_ records: [CKRecord], deleted: [CKRecord.ID] = []) {
        let items = records.compactMap(LogItem.init(record:))
        let erased = deleted.compactMap { id in if case .photo(let id)? = LogItemID(id) { id } else { nil } }
        do {
            let missing = try sync.receive(items, erasedPhotos: erased)
            sync.updateState { state in
                for record in records { state.records[record.recordID.recordName] = record.savedDetails }
                for id in deleted { state.records[id.recordName] = nil }
            }
            if !missing.isEmpty { Task { await fetchAgain(missing) } }
        } catch {
            // The log couldn't be saved. Stop before `CKSyncEngine` notes these as received, and fetch them again next time.
            Self.logger.error("Couldn't save visits from iCloud: \(error)")
            stop(.failed)
            sync.updateState { $0.engine = nil }
        }
    }

    private func fetchAgain(_ ids: [LogItemID]) async {
        guard let results = try? await database.records(for: ids.map(\.recordID)) else {
            // They're still in iCloud, so fetch everything again next time.
            stop(.failed)
            sync.updateState { $0.engine = nil }
            return
        }
        receive(results.values.compactMap { try? $0.get() })
        queueUnsent()
    }

    func confirmSaved(_ record: CKRecord) {
        guard let item = LogItem(record: record) else { return }
        sync.updateState { $0.records[record.recordID.recordName] = record.savedDetails }
        sync.confirmSaved(item)
    }

    /// `CKSyncEngine` deals with lost connections and busy servers itself.
    func saveFailed(_ id: CKRecord.ID, _ error: CKError) {
        switch error.code {
        case .serverRecordChanged:
            // Another device got there first.
            if let theirs = error.serverRecord { receive([theirs]) }
        case .unknownItem:
            // It was erased, so send it as new.
            sync.updateState { $0.records[id.recordName] = nil }
        case .zoneNotFound:
            sync.forgetCloud()
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
        case .userDeletedZone:
            cloudCopyRemoved()
        case .quotaExceeded:
            isBlocked = true
            status = .storageFull
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited, .notAuthenticated,
             .accountTemporarilyUnavailable, .operationCancelled, .batchRequestFailed:
            break
        default:
            Self.logger.error("Couldn't send \(id.recordName): \(error)")
            isBlocked = true
            status = .failed
        }
    }

    func zoneDeleted(_ reason: CKDatabase.DatabaseChange.Deletion.Reason) {
        switch reason {
        case .encryptedDataReset:
            // The user lost the key to what was there, so send everything again.
            sync.forgetCloud()
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            queueUnsent()
        default:
            cloudCopyRemoved()
        }
    }

    /// The user deleted it on purpose, so don't put it back. The visits on this device stay.
    private func cloudCopyRemoved() {
        remember(isOn: false)
        stop(.removed)
        startAgain(as: nil)
    }

    private func accountChanged(_ change: CKSyncEngine.Event.AccountChange.ChangeType) {
        switch change {
        case .signIn(let user):
            guard accept(account: user.recordName) else { return }
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            queueUnsent()
        case .signOut:
            stop(.signedOut)
            sync.updateState { $0.engine = nil }
        case .switchAccounts(_, let user):
            sync.updateState { $0.engine = nil }
            if accept(account: user.recordName) { stop(.waiting) }
        @unknown default:
            stop(.waiting)
        }
    }
}

extension CloudKitLog: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // An engine that's been stopped can still have events on the way.
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            let saved = try? JSONEncoder().encode(update.stateSerialization)
            sync.updateState { $0.engine = saved }
        case .accountChange(let change):
            accountChanged(change.changeType)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions where deletion.zoneID == Self.zoneID { zoneDeleted(deletion.reason) }
        case .fetchedRecordZoneChanges(let changes):
            receive(changes.modifications.map(\.record), deleted: changes.deletions.map(\.recordID))
            queueUnsent()
        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords { confirmSaved(record) }
            for failure in sent.failedRecordSaves { saveFailed(failure.record.recordID, failure.error) }
            let erased = sent.deletedRecordIDs + sent.failedRecordDeletes.filter { $0.value.code == .unknownItem }.map(\.key)
            for case .photo(let id)? in erased.map({ LogItemID($0) }) { sync.confirmErased(photoID: id) }
            PhotoFile.remove(sent.savedRecords.map(\.recordID) + sent.failedRecordSaves.map(\.record.recordID))
            queueUnsent()
        case .sentDatabaseChanges(let sent):
            for failure in sent.failedZoneSaves where failure.error.code == .quotaExceeded {
                isBlocked = true
                status = .storageFull
            }
        case .didFetchChanges, .didSendChanges:
            updateStatus()
        case .willFetchChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges, .willSendChanges:
            break
        @unknown default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard syncEngine === engine else { return nil }
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { id in
            if let record = await self.record(for: id) { return record }
            syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(id)])
            return nil
        }
    }
}

// MARK: - Records

extension LogItemID {
    var recordName: String {
        switch self {
        case .visit(let id): "visit-\(id.uuidString)"
        case .photo(let id): "photo-\(id.uuidString)"
        case .wantToVisit: "want-to-visit"
        }
    }

    var recordType: String {
        switch self {
        case .visit: "Visit"
        case .photo: "VisitPhoto"
        case .wantToVisit: "WantToVisit"
        }
    }

    var recordID: CKRecord.ID { CKRecord.ID(recordName: recordName, zoneID: CloudKitLog.zoneID) }

    init?(_ id: CKRecord.ID) {
        let name = id.recordName
        if name == "want-to-visit" {
            self = .wantToVisit
        } else if name.hasPrefix("visit-"), let id = UUID(uuidString: String(name.dropFirst(6))) {
            self = .visit(id)
        } else if name.hasPrefix("photo-"), let id = UUID(uuidString: String(name.dropFirst(6))) {
            self = .photo(id)
        } else {
            return nil
        }
    }
}

/// Every field is encrypted, which has to be decided before the layout goes live. Dates are numbers, as CloudKit rounds
/// real dates, and a rounded one would look like a different version.
extension LogItem {
    func fill(_ record: CKRecord) throws {
        let values = record.encryptedValues
        switch self {
        case .visit(let visit):
            values["stadiumID"] = visit.stadiumID
            values["date"] = visit.date?.timeIntervalSinceReferenceDate
            values["homeTeam"] = visit.homeTeam
            values["awayTeam"] = visit.awayTeam
            values["homeClubID"] = visit.homeClubID
            values["awayClubID"] = visit.awayClubID
            values["homeScore"] = visit.homeScore
            values["awayScore"] = visit.awayScore
            values["companions"] = visit.companions
            values["note"] = visit.note
            values["isQuick"] = visit.isQuick ? 1 : 0
            values["kickOff"] = visit.extras.kickOff
            values["attendance"] = visit.extras.attendance
            values["rating"] = visit.extras.rating
            values["ratedBy"] = visit.extras.ratedBy
            values["atmosphere"] = visit.extras.atmosphere
            values["journey"] = visit.extras.journey
            values["food"] = visit.extras.food
            values["facilities"] = visit.extras.facilities
            values["competition"] = visit.extras.competition
            values["division"] = visit.extras.division
            values["seat"] = visit.extras.seat
            values["weather"] = visit.extras.weather
            values["weatherSource"] = visit.extras.weatherSource
            values["transport"] = visit.extras.transport
            values["playerOfTheMatch"] = visit.extras.playerOfTheMatch
            values["events"] = visit.extras.events.json
            values["votes"] = visit.extras.votes.json
            values["tripID"] = visit.extras.tripID?.uuidString
            values["created"] = visit.created.timeIntervalSinceReferenceDate
            values["changed"] = visit.changed.timeIntervalSinceReferenceDate
            values["isDeleted"] = visit.isDeleted ? 1 : 0
        case .photo(let photo):
            values["visitID"] = photo.visitID.uuidString
            values["created"] = photo.created.timeIntervalSinceReferenceDate
            values["isDeleted"] = photo.isDeleted ? 1 : 0
            // CloudKit always encrypts files.
            record["photo"] = try photo.data.map { CKAsset(fileURL: try PhotoFile.write($0, for: record.recordID)) }
        case .wantToVisit(let list):
            values["list"] = try JSONEncoder().encode(list)
        }
    }

    /// Nil if anything needed is missing, such as in a record from a later version of the app.
    init?(record: CKRecord) {
        let values = record.encryptedValues
        func date(_ key: String) -> Date? { (values[key] as? Double).map(Date.init(timeIntervalSinceReferenceDate:)) }
        switch LogItemID(record.recordID) {
        case .visit(let id):
            guard let stadiumID = values["stadiumID"] as? Int, let created = date("created"), let changed = date("changed") else { return nil }
            self = .visit(VisitCopy(
                id: id, stadiumID: stadiumID, date: date("date"),
                homeTeam: values["homeTeam"] as? String ?? "", awayTeam: values["awayTeam"] as? String ?? "",
                homeClubID: values["homeClubID"] as? String, awayClubID: values["awayClubID"] as? String,
                homeScore: values["homeScore"] as? Int, awayScore: values["awayScore"] as? Int,
                companions: values["companions"] as? String ?? "", note: values["note"] as? String ?? "",
                isQuick: values["isQuick"] as? Int == 1, extras: VisitExtras(values), created: created, changed: changed,
                isDeleted: values["isDeleted"] as? Int == 1))
        case .photo(let id):
            guard let visitID = (values["visitID"] as? String).flatMap(UUID.init(uuidString:)), let created = date("created") else { return nil }
            let file = (record["photo"] as? CKAsset)?.fileURL
            self = .photo(PhotoCopy(id: id, visitID: visitID, created: created, data: file.flatMap { try? Data(contentsOf: $0) },
                                    isDeleted: values["isDeleted"] as? Int == 1))
        case .wantToVisit:
            guard let data = values["list"] as? Data, let list = try? JSONDecoder().decode(WantToVisitList.self, from: data) else { return nil }
            self = .wantToVisit(list)
        case nil:
            return nil
        }
    }
}

private extension VisitExtras {
    init(_ values: any CKRecordKeyValueSetting) {
        func text(_ key: String) -> String { values[key] as? String ?? "" }
        func number(_ key: String) -> Int? { values[key] as? Int }
        self.init(kickOff: number("kickOff"), competition: text("competition"), division: text("division"), seat: text("seat"),
                  weather: text("weather"), weatherSource: text("weatherSource"), attendance: number("attendance"),
                  transport: text("transport"), events: .init(json: values["events"] as? Data),
                  playerOfTheMatch: text("playerOfTheMatch"), rating: number("rating"), ratedBy: number("ratedBy"),
                  votes: .init(json: values["votes"] as? Data), atmosphere: number("atmosphere"), journey: number("journey"),
                  food: number("food"), facilities: number("facilities"), tripID: UUID(uuidString: text("tripID")))
    }
}

/// CloudKit sends a photo from a file, so each needs a temporary one.
enum PhotoFile {
    private static func url(for id: CKRecord.ID) -> URL {
        URL.temporaryDirectory.appending(path: "iCloud-\(id.recordName).jpg")
    }

    static func write(_ data: Data, for id: CKRecord.ID) throws -> URL {
        let url = url(for: id)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func remove(_ ids: [CKRecord.ID]) {
        for id in ids { try? FileManager.default.removeItem(at: url(for: id)) }
    }
}

extension CKRecord {
    /// CloudKit's own details, without the visit. They're needed to change a record that's already in iCloud.
    var savedDetails: Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    convenience init?(savedDetails data: Data) {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        self.init(coder: coder)
        coder.finishDecoding()
    }
}
