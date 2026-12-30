import CloudKit
import SwiftData
import XCTest
@testable import Stadiums

/// The rules for combining two devices. Every test also checks that both devices reach the same answer.
class LogMergeTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func visit(_ note: String = "", edited: TimeInterval = 0) -> VisitCopy {
        VisitCopy(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, stadiumID: 1083, note: note,
                  created: start, changed: start + edited)
    }

    private func merge(_ a: VisitCopy, _ b: VisitCopy, line: UInt = #line) -> VisitCopy {
        XCTAssertEqual(a.merged(with: b), b.merged(with: a), "Both devices must agree", line: line)
        return a.merged(with: b)
    }

    func testTheLaterEditWinsAsAWhole() {
        var early = visit("Great pie", edited: 1)
        early.homeScore = 2
        let late = visit("Freezing", edited: 2)
        XCTAssertEqual(merge(early, late), late)
        XCTAssertNil(merge(early, late).homeScore, "Two edits are never mixed")
        XCTAssertEqual(merge(late, late), late)
    }

    func testDeletingRemovesTheVersionThatWasDeleted() {
        let saved = visit("Great pie", edited: 1)
        XCTAssertTrue(merge(saved, saved.deleted).isDeleted)
        XCTAssertTrue(merge(visit("Older"), saved.deleted).isDeleted)
        XCTAssertEqual(saved.deleted.note, "", "Nothing private is left behind")
    }

    func testAnEditTheDeletionDidNotKnowAboutWins() {
        let edited = visit("Edited on the iPad", edited: 5)
        XCTAssertEqual(merge(visit(edited: 1).deleted, edited), edited)
    }

    func testVersionsWithTheSameDateStillAgree() {
        let result = merge(visit("One"), visit("Two"))
        XCTAssertTrue(["One", "Two"].contains(result.note))
        var quick = visit()
        quick.isQuick = true
        XCTAssertEqual(merge(quick, visit("Details")).note, "Details")
    }

    func testThreeDevicesAgreeInAnyOrder() {
        let versions = [visit("One", edited: 1), visit("Two", edited: 2), visit(edited: 2).deleted, visit("Three", edited: 2)]
        let results = versions.permutations.map { order in order.dropFirst().reduce(order[0]) { $0.merged(with: $1) } }
        XCTAssertEqual(results.count, 24)
        XCTAssertTrue(results.allSatisfy { $0 == results[0] })
    }

    func testOnlySpareBlankVisitsAreRemoved() {
        func add(_ stadiumID: Int, after seconds: TimeInterval, quick: Bool = true, date: Date? = nil) -> VisitCopy {
            VisitCopy(id: UUID(), stadiumID: stadiumID, date: date, isQuick: quick, created: start + seconds, changed: start + seconds)
        }
        let older = add(1083, after: 0), newer = add(1083, after: 1)
        let detailed = add(1083, after: 2, quick: false), dated = add(1083, after: 3, date: start), elsewhere = add(1002, after: 4)
        let all = [newer, detailed, older, dated, elsewhere]
        XCTAssertEqual(all.spareBlanks, [newer])
        XCTAssertEqual(all.reversed().spareBlanks, [newer])
        XCTAssertEqual([older.deleted, newer].spareBlanks, [])
    }

    func testWantToVisitKeepsTheLatestChange() {
        let phone = WantToVisitList(stadiumIDs: [1, 2], changed: [1: start, 2: start, 3: start + 5])
        let pad = WantToVisitList(stadiumIDs: [3, 4], changed: [2: start + 1, 3: start, 4: start])
        let result = phone.merged(with: pad, visitsAdded: [:])
        XCTAssertEqual(result, pad.merged(with: phone, visitsAdded: [:]))
        XCTAssertEqual(result.stadiumIDs, [1, 4])
        XCTAssertEqual(result.merged(with: phone, visitsAdded: [:]), result, "Merging again changes nothing")
    }

    func testAVisitTakesAStadiumOffTheListUnlessItWasAddedAgain() {
        let list = WantToVisitList(stadiumIDs: [1, 2, 3], changed: [1: start, 2: start + 10])
        let visits: [Int: Date] = [1: start + 5, 2: start + 5, 3: start + 5]
        XCTAssertEqual(list.merged(with: WantToVisitList(), visitsAdded: visits).stadiumIDs, [2])
        XCTAssertEqual(WantToVisitList().merged(with: list, visitsAdded: visits).stadiumIDs, [2])
    }
}

private extension Array {
    var permutations: [[Element]] {
        guard count > 1 else { return [self] }
        return indices.flatMap { index in
            var rest = self
            let first = rest.remove(at: index)
            return rest.permutations.map { [first] + $0 }
        }
    }
}

/// Two devices sharing a pretend iCloud. Like the real one, it refuses a change to a version the device hasn't seen.
@MainActor
class LogSyncTests: XCTestCase {
    private var cloud: PretendCloud!
    private var phone: Device!
    private var pad: Device!

    override func setUp() async throws {
        cloud = PretendCloud()
        phone = try Device("phone", cloud)
        pad = try Device("pad", cloud)
    }

    override func tearDown() async throws {
        phone.remove()
        pad.remove()
    }

    /// Syncs until nothing is left to do, then checks both devices match and stay that way.
    private func syncAll(line: UInt = #line) throws {
        for _ in 0..<3 { try phone.sync(); try pad.sync() }
        XCTAssertEqual(phone.contents, pad.contents, "Both devices must match", line: line)
        for device in [phone!, pad!] {
            XCTAssertEqual(device.sync.unsent, [], "\(device.name) has finished", line: line)
            XCTAssertEqual(device.userData.favouriteIDs, Set(device.log.visits.map(\.stadiumID)), line: line)
            XCTAssertEqual(device.sync.state.waitingPhotos, [:], line: line)
        }
        let saves = cloud.saves
        try phone.sync(); try pad.sync()
        XCTAssertEqual(cloud.saves, saves, "Nothing goes back and forth", line: line)
    }

    func testANewDeviceGetsEverything() throws {
        try phone.add(1083, note: "Great pie", photos: 2)
        phone.log.markVisited(stadiumID: 1002)
        phone.want(1101)
        try syncAll()
        let visit = try XCTUnwrap(pad.visit(1083))
        XCTAssertEqual(visit.note, "Great pie")
        XCTAssertEqual(visit.sortedPhotos.map(\.data), phone.visit(1083)?.sortedPhotos.map(\.data))
        XCTAssertEqual(visit.sortedPhotos.count, 2)
        XCTAssertEqual(pad.userData.wantToVisitIDs, [1101])
        XCTAssertEqual(pad.userData.detailedIDs, [1083])

        try pad.reopen()
        XCTAssertEqual(pad.contents, phone.contents)
        try syncAll()
    }

    func testDevicesThatBothHadVisitsKeepThemAll() throws {
        for device in [phone!, pad!] { device.log.markVisited(stadiumID: 1083) }
        phone.log.markVisited(stadiumID: 1002)
        try pad.add(1083, note: "From the iPad")
        phone.want(1101)
        pad.want(1024)
        try syncAll()
        XCTAssertEqual(phone.log.visits(to: 1083).count, 2, "One blank visit and one with a note")
        XCTAssertEqual(phone.userData.favouriteIDs, [1002, 1083])
        XCTAssertEqual(pad.userData.wantToVisitIDs, [1024, 1101])
    }

    /// "Find past visits" adds a date to a visit with none. The other device's clock may be ahead.
    func testADateFoundInPhotosReachesTheOtherDevice() throws {
        phone.log.markVisited(stadiumID: 1083)
        try syncAll()
        let visit = try XCTUnwrap(phone.visit(1083))
        visit.changed = .now + 60
        try pad.sync()
        let before = visit.changed
        try phone.log.addPastVisits([PastVisit(stadiumID: 1083, day: "2022-03-12", photoIDs: [], isOftenNearby: false)])
        XCTAssertGreaterThan(try XCTUnwrap(phone.visit(1083)).changed, before)
        try syncAll()
        XCTAssertNotNil(pad.visit(1083)?.date)
        XCTAssertEqual(pad.log.visits.count, 1)
    }

    func testBadgesEarnedElsewhereArriveQuietly() async throws {
        let achievements = Achievements(userData: pad.userData, log: pad.log, defaults: nil)
        // Without anything saved, the first look is always quiet, so look again after one badge.
        pad.log.markVisited(stadiumID: 1002)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(achievements.toCelebrate.isEmpty)
        achievements.finishCelebrating()

        for stadium in stadiumData.prefix(12) { phone.log.markVisited(stadiumID: stadium.id) }
        try syncAll()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNotNil(achievements.earned["grounds-10"])
        XCTAssertTrue(achievements.toCelebrate.isEmpty, "It was celebrated on the other device")

        for stadium in stadiumData where !pad.userData.isFavourite(stadium) { pad.log.markVisited(stadiumID: stadium.id) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(achievements.toCelebrate.isEmpty, "Badges earned here still get a message")
    }

    func testTheLaterEditWins() throws {
        try phone.add(1083, note: "First")
        try syncAll()
        try phone.edit(1083) { $0.note = "Phone" }
        try pad.edit(1083) { $0.note = "iPad" }
        try syncAll()
        XCTAssertEqual(phone.visit(1083)?.note, "iPad")
    }

    func testPhotosAddedOnBothAreKept() throws {
        try phone.add(1083, note: "First", photos: 1)
        try syncAll()
        try phone.edit(1083) { $0.photos.append(.sample("phone")) }
        try pad.edit(1083) { $0.photos.append(.sample("pad")) }
        try syncAll()
        XCTAssertEqual(phone.visit(1083)?.photos?.count, 3)
    }

    func testDeletingReachesTheOtherDevice() throws {
        try phone.add(1083, note: "First", photos: 2)
        try syncAll()
        try pad.log.delete(try XCTUnwrap(pad.visit(1083)))
        try syncAll()
        XCTAssertEqual(phone.log.visits.count, 0)
        XCTAssertEqual(phone.userData.favouriteIDs, [])
        XCTAssertEqual(cloud.photoCount, 0, "Photos don't stay in iCloud")
        XCTAssertFalse(cloud.contains(text: "First"), "Nor does the note")

        try phone.reopen()
        XCTAssertEqual(phone.log.visits.count, 0, "It must not come back as a blank visit")
    }

    func testRemovingAPhotoReachesTheOtherDevice() throws {
        try phone.add(1083, note: "First", photos: 2)
        try syncAll()
        try pad.edit(1083) { $0.photos.removeFirst() }
        try syncAll()
        XCTAssertEqual(phone.visit(1083)?.photos?.count, 1)
        XCTAssertEqual(cloud.photoCount, 1)
    }

    func testAnEditBeatsADeletionItHadNotSeen() throws {
        for deleterGoesFirst in [true, false] {
            try phone.add(1083, note: "First", photos: 2)
            try syncAll()
            try phone.log.delete(try XCTUnwrap(phone.visit(1083)))
            try pad.edit(1083) { $0.note = "Edited" }
            if !deleterGoesFirst { try pad.sync() }
            try syncAll()
            XCTAssertEqual(phone.visit(1083)?.note, "Edited")
            XCTAssertEqual(phone.visit(1083)?.photos?.count, 2, "Its photos come back too")
            XCTAssertEqual(phone.userData.favouriteIDs, [1083])
            phone.log.deleteAll(stadiumID: 1083)
            try syncAll()
        }
    }

    func testVisitingTakesAStadiumOffTheOtherDevicesList() throws {
        phone.want(1083)
        try syncAll()
        XCTAssertEqual(pad.userData.wantToVisitIDs, [1083])
        try pad.add(1083)
        try syncAll()
        XCTAssertEqual(phone.userData.wantToVisitIDs, [])
        phone.want(1083)
        try syncAll()
        XCTAssertEqual(pad.userData.wantToVisitIDs, [1083], "A return trip")
        XCTAssertEqual(pad.userData.favouriteIDs, [1083])
    }

    func testMarksFromTheWatchReachTheIPad() throws {
        try phone.add(1002, note: "Has details")
        try syncAll()
        let watch = SavedVisits(visited: [1083, 1002], changed: [1083: .now])
        phone.userData.merge(watch)
        try syncAll()
        XCTAssertEqual(pad.userData.favouriteIDs, [1002, 1083])

        // Deleting it on the iPad must reach the watch, not be undone by it.
        pad.log.deleteAll(stadiumID: 1083)
        try syncAll()
        let told = watch.merged(with: phone.userData.savedVisits)
        XCTAssertEqual(told.visited, [1002])
        phone.userData.merge(told)
        try syncAll()
        XCTAssertEqual(pad.userData.favouriteIDs, [1002])
    }

    func testPhotosCanArriveBeforeTheirVisit() throws {
        try phone.add(1083, note: "First", photos: 1)
        try phone.sync()
        let items = cloud.items
        try pad.sync.receive(items.filter { if case .photo = $0 { true } else { false } })
        XCTAssertEqual(pad.log.visits.count, 0)
        try pad.reopen()
        try pad.sync.receive(items.filter { if case .visit = $0 { true } else { false } })
        XCTAssertEqual(pad.visit(1083)?.photos?.count, 1)
        try syncAll()
    }

    func testLosingTheLogFetchesItAgainInsteadOfDeletingItEverywhere() throws {
        try phone.add(1083, note: "First", photos: 1)
        try phone.add(1002, note: "Second")
        try syncAll()
        try pad.loseLog()
        XCTAssertEqual(pad.log.visits.map(\.note).filter { !$0.isEmpty }, [])
        try syncAll()
        XCTAssertEqual(Set(pad.log.visits.map(\.note)).isSuperset(of: ["First", "Second"]), true)
        XCTAssertEqual(pad.visit(1083, note: "First")?.photos?.count, 1)
    }

    func testStartingAgainWithICloudAddsNothing() throws {
        try phone.add(1083, note: "First", photos: 1)
        phone.want(1101)
        try syncAll()
        let before = phone.contents
        pad.sync.forgetCloud()
        pad.known = [:]
        pad.position = 0
        try syncAll()
        XCTAssertEqual(phone.contents, before)
    }

    func testEmptyICloudIsFilledAgain() throws {
        try phone.add(1083, note: "First", photos: 1)
        try syncAll()
        cloud = PretendCloud()
        for device in [phone!, pad!] {
            device.cloud = cloud
            device.sync.forgetCloud()
            device.known = [:]
            device.position = 0
        }
        try syncAll()
        XCTAssertEqual(cloud.photoCount, 1)
        XCTAssertTrue(cloud.contains(text: "First"))
    }

    func testAVisitChangedElsewhereWhileTheFormIsOpen() throws {
        try phone.add(1083, note: "First", photos: 1)
        try syncAll()
        let visit = try XCTUnwrap(phone.visit(1083)), stadium = try phone.stadium(1083)
        let (copy, before) = (visit.copy, VisitDetails(visit, at: stadium))
        var after = before
        after.note = "Typed on the phone"

        try pad.edit(1083) { $0.photos.append(.sample("pad")) }
        try syncAll()
        try phone.log.update(copy, from: before, to: after, at: stadium)
        try syncAll()
        XCTAssertEqual(pad.visit(1083)?.note, "Typed on the phone")
        XCTAssertEqual(pad.visit(1083)?.photos?.count, 2, "The iPad's photo isn't lost")

        // Deleted while the form is open. Saving brings it back.
        let again = try XCTUnwrap(phone.visit(1083)), start = VisitDetails(again, at: stadium), copied = again.copy
        after = start
        after.note = "Still typing"
        pad.log.deleteAll(stadiumID: 1083)
        try syncAll()
        XCTAssertNil(phone.visit(1083))
        try phone.log.update(copied, from: start, to: after, at: stadium)
        try syncAll()
        XCTAssertEqual(pad.visit(1083)?.note, "Still typing")
        XCTAssertEqual(pad.visit(1083)?.photos?.count, 2)
        XCTAssertEqual(pad.userData.favouriteIDs, [1083])
    }

    /// Random changes on both devices, syncing at random moments. The seed is fixed, so a failure can be repeated.
    func testRandomChangesAlwaysEndUpMatching() throws {
        for seed in 1...8 {
            phone.remove(); pad.remove()
            try setUpAgain()
            var random = SeededRandom(seed: UInt64(seed))
            for step in 0..<40 {
                let device = Bool.random(using: &random) ? phone! : pad!
                let id = [1083, 1002, 1101].randomElement(using: &random)!
                let visit = device.log.visits(to: id).randomElement(using: &random)
                switch Int.random(in: 0..<9, using: &random) {
                case 0: if visit == nil { device.log.markVisited(stadiumID: id) }
                case 1: try device.add(id, note: "\(step)", photos: 1)
                case 2: if let visit { try device.edit(visit) { $0.note = "\(step)" } }
                case 3: if let visit { try device.edit(visit) { $0.photos.append(.sample("\(step)")) } }
                case 4: if let visit { try device.edit(visit) { if !$0.photos.isEmpty { $0.photos.removeFirst() } } }
                case 5: if let visit { try device.log.delete(visit) }
                case 6: device.want(id)
                case 7: try device.reopen()
                default: try device.sync()
                }
            }
            try syncAll()
            let photos = phone.log.visits.reduce(0) { $0 + ($1.photos?.count ?? 0) }
            XCTAssertEqual(cloud.photoCount, photos, "Seed \(seed) left photos behind")
        }
    }

    private func setUpAgain() throws {
        cloud = PretendCloud()
        phone = try Device("phone", cloud)
        pad = try Device("pad", cloud)
    }
}

private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 33)
    }
}

@MainActor
private final class PretendCloud {
    private var saved: [LogItemID: (version: Int, item: LogItem)] = [:]
    private var history: [LogItemID] = []
    private(set) var saves = 0

    var items: [LogItem] { saved.values.map(\.item) }
    var photoCount: Int { items.filter { if case .photo(let photo) = $0 { !photo.isDeleted } else { false } }.count }
    func contains(text: String) -> Bool { "\(items)".contains(text) }

    func changes(after position: Int) -> (items: [(Int, LogItem)], erased: [UUID], position: Int) {
        let ids = Set(history.dropFirst(position))
        let erased = ids.filter { saved[$0] == nil }.compactMap { id in if case .photo(let id) = id { id } else { nil } }
        return (ids.compactMap { saved[$0] }, erased, history.count)
    }

    func item(_ id: LogItemID) -> (version: Int, item: LogItem)? { saved[id] }

    /// The new version, or nil if the device hasn't seen the latest.
    func save(_ item: LogItem, over version: Int?) -> Int? {
        guard saved[item.id]?.version == version || saved[item.id] == nil else { return nil }
        saves += 1
        history.append(item.id)
        saved[item.id] = (saves, item)
        return saves
    }

    func erase(photo id: UUID) {
        guard saved.removeValue(forKey: .photo(id)) != nil else { return }
        saves += 1
        history.append(.photo(id))
    }
}

@MainActor
private final class Device {
    let name: String
    var cloud: PretendCloud
    var known: [LogItemID: Int] = [:]
    var position = 0
    private(set) var log: VisitLog!
    private(set) var userData: UserData!
    private(set) var sync: LogSync!
    private let folder: URL
    private let suite: String
    private var saved = LogSyncState(accountID: "me")

    init(_ name: String, _ cloud: PretendCloud) throws {
        self.name = name
        self.cloud = cloud
        suite = "LogSyncTests-\(name)"
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try reopen()
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Like closing the app and opening it again.
    func reopen() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        userData = UserData(storage: FavouritesStorage(defaults: defaults))
        log = try VisitLog(userData: userData, configuration: ModelConfiguration(url: folder.appending(path: "Visits.store"), cloudKitDatabase: .none))
        sync = LogSync(log: log, userData: userData, state: saved) { [weak self] in self?.saved = $0 }
        sync.checkForLosses()
    }

    func loseLog() throws {
        for visit in log.visits { log.context.delete(visit) }
        try log.saveFromCloud()
        try reopen()
        XCTAssertNil(saved.engine)
        position = 0
        known = [:]
    }

    func sync(line: UInt = #line) throws {
        for _ in 0..<10 {
            let new = cloud.changes(after: position)
            position = new.position
            for (version, item) in new.items { known[item.id] = version }
            var missing = try sync.receive(new.items.map(\.1), erasedPhotos: new.erased)
            for id in sync.unsent {
                guard let item = sync.item(for: id) else { continue }
                if let version = cloud.save(item, over: known[id]) {
                    known[id] = version
                    sync.confirmSaved(item)
                } else if let theirs = cloud.item(id) {
                    known[id] = theirs.version
                    missing += try sync.receive([theirs.item])
                }
            }
            for id in sync.state.unneededPhotos {
                cloud.erase(photo: id)
                sync.confirmErased(photoID: id)
            }
            try sync.receive(missing.compactMap { cloud.item($0)?.item })
            if sync.unsent.isEmpty { return }
        }
        XCTFail("\(name) never finished: \(sync.unsent)", line: line)
    }

    /// Everything the user would see, in a form that can be compared.
    var contents: [String] {
        log.visits.map { visit in
            "\(visit.copy) photos: \(visit.sortedPhotos.map { "\($0.id) \($0.data?.count ?? 0)" })"
        }.sorted() + ["want: \(userData.wantToVisitIDs.sorted())"]
    }

    func stadium(_ id: Int) throws -> Stadium { try XCTUnwrap(stadiumData.first { $0.id == id }) }
    func visit(_ stadiumID: Int, note: String? = nil) -> Visit? {
        log.visits(to: stadiumID).first { note == nil || $0.note == note }
    }
    func want(_ id: Int) { userData.toggleWantToVisit(stadiumData.first { $0.id == id }!) }

    func add(_ id: Int, note: String = "", photos: Int = 0) throws {
        var details = VisitDetails(newVisitTo: try stadium(id))
        details.note = note
        details.photos = (0..<photos).map { .sample("\(name) \($0)") }
        try log.add(details, to: stadium(id))
    }

    func edit(_ id: Int, _ change: (inout VisitDetails) -> Void) throws { try edit(try XCTUnwrap(visit(id)), change) }

    func edit(_ visit: Visit, _ change: (inout VisitDetails) -> Void) throws {
        let stadium = try stadium(visit.stadiumID)
        var details = VisitDetails(visit, at: stadium)
        change(&details)
        try log.update(visit, with: details, at: stadium)
    }
}

private extension DraftPhoto {
    static func sample(_ text: String) -> DraftPhoto { DraftPhoto(data: Data("photo \(text)".utf8)) }
}

/// The CloudKit part, without a connection. Real syncing needs real devices.
@MainActor
class CloudKitLogTests: XCTestCase {
    private var device: Device!
    private var defaults: UserDefaults!
    private var cloudLog: CloudKitLog!

    override func setUp() async throws {
        device = try Device("cloud", PretendCloud())
        defaults = try XCTUnwrap(UserDefaults(suiteName: "CloudKitLogTests"))
        defaults.removePersistentDomain(forName: "CloudKitLogTests")
        defaults.set(true, forKey: CloudKitLog.key)
        cloudLog = CloudKitLog(sync: device.sync, defaults: defaults)
        try device.add(1083, note: "Great pie", photos: 1)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: "CloudKitLogTests")
        device.remove()
    }

    private func record(_ item: LogItem) throws -> CKRecord {
        let record = CKRecord(recordType: item.id.recordType, recordID: item.id.recordID)
        try item.fill(record)
        return record
    }

    private func sendEverything() throws {
        for id in device.sync.unsent { cloudLog.confirmSaved(try record(try XCTUnwrap(device.sync.item(for: id)))) }
        XCTAssertEqual(device.sync.unsent, [])
    }

    func testRecordsKeepEverythingExactly() throws {
        var visit = VisitCopy(id: UUID(), stadiumID: 1083, date: Date(timeIntervalSinceReferenceDate: 700_000_000.123_456_7),
                              homeTeam: "Liverpool", awayTeam: "Everton", homeClubID: "liverpool", awayClubID: "everton",
                              homeScore: 2, awayScore: 0, companions: "Dad", note: "Freezing ❄️", extras: .full, created: .now, changed: .now + 0.000_123)
        let photo = PhotoCopy(id: UUID(), visitID: visit.id, created: .now, data: Data("photo".utf8))
        let list = WantToVisitList(stadiumIDs: [1, 2], changed: [1: .now, 3: .now + 0.000_123])
        for item in [LogItem.visit(visit), .photo(photo), .wantToVisit(list), .visit(VisitCopy(id: UUID(), stadiumID: 1, created: .now, changed: .now))] {
            let record = try record(item)
            XCTAssertEqual(LogItem(record: record), item)
            XCTAssertEqual(LogItemID(record.recordID), item.id)
            XCTAssertEqual(record.recordID.zoneID.zoneName, "Visits")
        }

        // Deleting it clears the record that's already there.
        let record = try record(.visit(visit))
        visit = visit.deleted
        try LogItem.visit(visit).fill(record)
        XCTAssertEqual(LogItem(record: record), .visit(visit))
        XCTAssertNil(record.encryptedValues["date"])
        XCTAssertNil(record.encryptedValues["votes"])
        XCTAssertNil(record.encryptedValues["tripID"])
    }

    /// Once the layout is live its fields are permanent, so a wrong name would be too.
    func testVisitsUseExactlyTheFieldsInTheLayout() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CloudKit/schema.ckdb")
        let layout = try String(contentsOf: file, encoding: .utf8)
        let fields = try XCTUnwrap(layout.components(separatedBy: "RECORD TYPE Visit (").last?.components(separatedBy: ");").first)
        let names = fields.matches(of: #/(\w+) ENCRYPTED/#).map { String($0.1) }
        let visit = VisitCopy(id: UUID(), stadiumID: 1083, date: .now, homeTeam: "Liverpool", awayTeam: "Everton", homeClubID: "liverpool",
                              awayClubID: "everton", homeScore: 2, awayScore: 0, extras: .full, created: .now, changed: .now)
        XCTAssertEqual(try record(.visit(visit)).encryptedValues.allKeys().sorted(), names.sorted())
    }

    func testOnlyThePhotoFileIsLeftToCloudKitToEncrypt() throws {
        for id in device.sync.unsent {
            let item = try XCTUnwrap(device.sync.item(for: id))
            let record = try record(item)
            // Encrypted fields aren't listed here.
            XCTAssertEqual(record.allKeys().filter { record[$0] != nil && !record.encryptedValues.allKeys().contains($0) },
                           id.recordType == "VisitPhoto" ? ["photo"] : [])
        }
    }

    func testRecordsThatCannotBeReadAreIgnored() throws {
        let unknown = CKRecord(recordType: "Later", recordID: CKRecord.ID(recordName: "later", zoneID: CloudKitLog.zoneID))
        let empty = CKRecord(recordType: "Visit", recordID: LogItemID.visit(UUID()).recordID)
        cloudLog.receive([unknown, empty])
        XCTAssertEqual(device.log.visits.count, 1)
        XCTAssertNil(CKRecord(savedDetails: Data("nonsense".utf8)))
        let saved = try XCTUnwrap(CKRecord(savedDetails: empty.savedDetails))
        XCTAssertEqual(saved.recordID, empty.recordID)
    }

    func testAConflictTakesTheLaterEdit() throws {
        try sendEverything()
        var theirs = try XCTUnwrap(device.visit(1083)).copy
        theirs.note = "From the iPad"
        theirs.changed += 60
        let error = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: try record(.visit(theirs))])
        cloudLog.saveFailed(LogItemID.visit(theirs.id).recordID, error)
        XCTAssertEqual(device.visit(1083)?.note, "From the iPad")
        XCTAssertEqual(device.sync.unsent, [])
    }

    func testADifferentAccountIsNeverMixedIn() throws {
        XCTAssertTrue(cloudLog.accept(account: "me"))
        try sendEverything()
        XCTAssertFalse(cloudLog.accept(account: "someone else"))
        XCTAssertEqual(cloudLog.status, .differentAccount)
        XCTAssertEqual(device.sync.state.accountID, "me")
        XCTAssertEqual(device.log.visits.count, 1)
        XCTAssertTrue(cloudLog.accept(account: "me"), "Going back to the first account carries on")
    }

    func testTheFirstAccountBecomesTheirs() throws {
        device.sync.updateState { $0 = LogSyncState() }
        XCTAssertTrue(cloudLog.accept(account: "me"))
        XCTAssertEqual(device.sync.state.accountID, "me")
    }

    func testDeletingTheICloudCopyKeepsVisitsAndTurnsSyncingOff() throws {
        for reason in [CKDatabase.DatabaseChange.Deletion.Reason.purged, .deleted] {
            defaults.set(true, forKey: CloudKitLog.key)
            cloudLog = CloudKitLog(sync: device.sync, defaults: defaults)
            try sendEverything()
            cloudLog.zoneDeleted(reason)
            XCTAssertEqual(cloudLog.isOn, false)
            XCTAssertEqual(cloudLog.status, .removed)
            XCTAssertEqual(device.visit(1083)?.note, "Great pie")
            XCTAssertEqual(device.visit(1083)?.photos?.count, 1)
            XCTAssertEqual(device.sync.state, LogSyncState())
        }
    }

    func testResettingEncryptedDataSendsEverythingAgain() throws {
        try sendEverything()
        cloudLog.zoneDeleted(.encryptedDataReset)
        XCTAssertEqual(cloudLog.isOn, true)
        XCTAssertEqual(Set(device.sync.unsent.map(\.recordType)), ["Visit", "VisitPhoto", "WantToVisit"])
        XCTAssertEqual(device.log.visits.count, 1)
    }

    func testAFullICloudKeepsVisitsWaiting() throws {
        let id = try XCTUnwrap(device.sync.unsent.first)
        cloudLog.saveFailed(id.recordID, CKError(.quotaExceeded))
        XCTAssertEqual(cloudLog.status, .storageFull)
        XCTAssertTrue(device.sync.unsent.contains(id))
        try device.edit(1083) { $0.note = "Still saves" }
        XCTAssertEqual(device.visit(1083)?.note, "Still saves")
        XCTAssertEqual(cloudLog.status, .storageFull)
    }

    func testALostConnectionIsNotShownAsAProblem() {
        cloudLog.saveFailed(LogItemID.wantToVisit.recordID, CKError(.networkUnavailable))
        XCTAssertNotEqual(cloudLog.status, .failed)
    }

    func testSomeoneSignedInIsNotAskedToSignIn() async {
        for (account, expected) in [(CKAccountStatus.temporarilyUnavailable, CloudKitLog.Status.notReady), (.couldNotDetermine, .notReady),
                                    (.restricted, .notReady), (.noAccount, .signedOut)] {
            cloudLog = CloudKitLog(sync: device.sync, defaults: defaults, pretendAccountStatus: { account })
            await cloudLog.start()
            XCTAssertEqual(cloudLog.status, expected)
        }
    }

    func testTheAccountIsCheckedAgainWhenItChanges() async throws {
        var account = CKAccountStatus.temporarilyUnavailable
        cloudLog = CloudKitLog(sync: device.sync, defaults: defaults, pretendAccountStatus: { account })
        await cloudLog.start()
        XCTAssertEqual(cloudLog.status, .notReady)
        account = .noAccount
        NotificationCenter.default.post(name: .CKAccountChanged, object: nil)
        for _ in 0..<100 where cloudLog.status == .notReady { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(cloudLog.status, .signedOut)
        // Turned off, it leaves iCloud alone.
        cloudLog.turnOff()
        NotificationCenter.default.post(name: .CKAccountChanged, object: nil)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(cloudLog.status, .off)
    }

    func testTheUITestsNeverReachICloud() async throws {
        cloudLog = CloudKitLog(sync: device.sync, defaults: defaults, isPretend: true)
        await cloudLog.start()
        XCTAssertEqual(cloudLog.status, .signedOut)
        do {
            try await cloudLog.deleteFromCloud()
            XCTFail("There's no iCloud copy to delete")
        } catch {}
        XCTAssertEqual(device.log.visits.count, 1)
    }

    func testTheChoiceIsRemembered() throws {
        defaults.removePersistentDomain(forName: "CloudKitLogTests")
        XCTAssertNil(CloudKitLog(sync: device.sync, defaults: defaults).isOn, "Not asked yet")
        cloudLog = CloudKitLog(sync: device.sync, defaults: defaults)
        cloudLog.turnOff()
        XCTAssertEqual(CloudKitLog(sync: device.sync, defaults: defaults).isOn, false)
    }
}

private extension VisitExtras {
    /// Everything filled in, with a code and an event from a later version of the app.
    static let full = VisitExtras(
        kickOff: 15 * 60, competition: Competition.league.rawValue, division: "Premier League", seat: "106, 12, 84", weather: "hail",
        weatherSource: "apple", attendance: 60_123, transport: Transport.train.rawValue,
        events: [MatchEvent(kind: MatchEvent.Kind.goal.rawValue, player: "Salah", minute: 90, addedTime: 2, isHome: true), MatchEvent(kind: "drone")],
        playerOfTheMatch: "Alisson", rating: 4, ratedBy: 3, votes: [Vote(name: "Sam", rating: 5), Vote(name: "Priya", rating: 4)],
        atmosphere: 5, journey: 2, food: 3, facilities: 4, tripID: UUID())
}

/// The details that nobody has to fill in.
@MainActor
final class VisitExtrasTests: XCTestCase {
    private var file: URL!
    private var suite: String!
    private var userData: UserData!

    override func setUp() async throws {
        file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).store")
        suite = UUID().uuidString
        userData = UserData(storage: FavouritesStorage(defaults: try XCTUnwrap(UserDefaults(suiteName: suite))))
    }

    override func tearDown() async throws {
        UserDefaults().removePersistentDomain(forName: suite)
        for end in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: file.path() + end) }
    }

    private func openLog() throws -> VisitLog {
        try VisitLog(userData: userData, configuration: ModelConfiguration(url: file, cloudKitDatabase: .none))
    }

    func testTheyAreSavedAndSurviveAnEdit() throws {
        let anfield = try XCTUnwrap(userData.stadiums.first { $0.id == 1083 })
        var details = VisitDetails(newVisitTo: anfield)
        details.awayTeam = "Everton"
        details.extras = .full
        details.extras.seat = " 106, 12, 84 "
        try openLog().add(details, to: anfield)

        let log = try openLog()
        let visit = try XCTUnwrap(log.visits.first)
        XCTAssertEqual(visit.extras, .full, "Saved without the spaces")
        var edit = VisitDetails(visit, at: anfield)
        edit.note = "Freezing"
        try log.update(visit, with: edit, at: anfield)
        XCTAssertEqual(log.visits.first?.extras, .full)
        XCTAssertEqual(VisitCopy(id: visit.id, stadiumID: 1083, extras: .full, created: .now, changed: .now).deleted.extras, VisitExtras())
    }

    func testALogFromBeforeTheyExistedStillOpens() throws {
        let id = UUID(), day = Date(timeIntervalSinceReferenceDate: 700_000_000)
        do {
            let container = try ModelContainer(for: Before.Visit.self, configurations: ModelConfiguration(url: file, cloudKitDatabase: .none))
            let visit = Before.Visit()
            (visit.id, visit.stadiumID, visit.date, visit.homeTeam, visit.homeScore, visit.note) = (id, 1083, day, "Liverpool", 2, "Freezing")
            container.mainContext.insert(visit)
            let photo = Before.VisitPhoto()
            photo.data = Data("photo".utf8)
            container.mainContext.insert(photo)
            photo.visit = visit
            try container.mainContext.save()
        }
        let log = try openLog()
        let visit = try XCTUnwrap(log.visits.first { $0.id == id })
        XCTAssertEqual(visit.stadiumID, 1083)
        XCTAssertEqual(visit.date, day)
        XCTAssertEqual(visit.homeTeam, "Liverpool")
        XCTAssertEqual(visit.homeScore, 2)
        XCTAssertEqual(visit.note, "Freezing")
        XCTAssertEqual(visit.sortedPhotos.first?.data, Data("photo".utf8))
        XCTAssertEqual(visit.extras, VisitExtras())
    }

    /// The saved log as it was before the details were added.
    enum Before {
        @Model
        final class Visit {
            var id = UUID()
            var stadiumID = 0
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
            var created = Date.now
            var changed = Date.now
            @Relationship(deleteRule: .cascade, inverse: \VisitPhoto.visit) var photos: [VisitPhoto]?

            init() {}
        }

        @Model
        final class VisitPhoto {
            var id = UUID()
            var created = Date.now
            @Attribute(.externalStorage) var data: Data?
            var visit: Visit?

            init() {}
        }
    }
}
