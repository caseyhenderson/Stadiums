import Foundation

/// A complete set of stadiums. A higher version is newer.
struct StadiumRelease: Codable, Equatable {
    var version: Int
    var stadiums: [Stadium]

    /// The set supplied with the app. A stadium that can't be read is skipped, and the rest are kept.
    static let bundled: StadiumRelease = {
        guard let file = Bundle.main.url(forResource: "stadiumData", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return StadiumRelease(version: 0, stadiums: []) }
        return StadiumRelease(bundledData: data)
    }()

    init(version: Int, stadiums: [Stadium]) {
        self.version = version
        self.stadiums = stadiums
    }

    init(bundledData data: Data) {
        struct File: Decodable {
            let version: Int
            let stadiums: [Skippable<Stadium>]
        }
        let file = try? JSONDecoder().decode(File.self, from: data)
        self.init(version: file?.version ?? 0, stadiums: file?.stadiums.compactMap(\.value) ?? [])
    }
}

/// A short description of the newest release, read before deciding whether to download it.
struct StadiumReleaseSummary: Equatable {
    /// The newest format this version of the app can read.
    static let supportedFormat = 1

    var version: Int
    var stadiumCount: Int
    var formatVersion: Int
}

/// The online copy of the stadiums. A protocol, so tests can use a fake.
protocol StadiumSource: Sendable {
    func latestRelease() async throws -> StadiumReleaseSummary
    /// Throws `UnreadableStadium` if any record can't be read, because something went wrong with the upload.
    func currentStadiums() async throws -> [Stadium]
}

struct UnreadableStadium: Error {}

/// Where the app gets its stadiums: the last good download, or the set supplied with the app if that's newer.
/// Each app makes one of these and passes its stadiums on, so nothing else needs to know where they came from.
@MainActor
final class StadiumRepository {
    static let lastCheckedKey = "stadiumsLastChecked"
    static let timeBetweenChecks: TimeInterval = 24 * 60 * 60

    var stadiums: [Stadium] { release.stadiums }

    private var release: StadiumRelease
    private let source: StadiumSource?
    private let savedFile: URL
    private let defaults: UserDefaults
    private let now: () -> Date
    private var isUpdating = false

    init(bundled: StadiumRelease = .bundled,
         source: StadiumSource? = nil,
         savedFile: URL = .applicationSupportDirectory.appending(path: "stadiums.json"),
         defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init) {
        self.source = source
        self.savedFile = savedFile
        self.defaults = defaults
        self.now = now
        release = bundled
        if let saved = Self.load(from: savedFile), saved.version > bundled.version { release = saved }
    }

    /// Checks for newer stadiums, at most once a day. Returns true if there's a new set to use.
    ///
    /// If anything is wrong with a download, the stadiums stay as they are. A lost connection is tried again the
    /// next time the app opens. A bad release waits a day, so it isn't downloaded over and over.
    func update() async -> Bool {
        guard let source, !isUpdating, isCheckDue else { return false }
        isUpdating = true
        defer { isUpdating = false }

        do {
            let latest = try await source.latestRelease()
            guard latest.version > release.version, latest.formatVersion <= StadiumReleaseSummary.supportedFormat else {
                recordCheck()
                return false
            }
            let stadiums = try await source.currentStadiums()
            guard Self.isComplete(stadiums, for: latest) else {
                recordCheck()
                return false
            }
            let new = StadiumRelease(version: latest.version, stadiums: stadiums)
            try save(new)
            release = new
            recordCheck()
            return true
        } catch is UnreadableStadium {
            recordCheck()
            return false
        } catch {
            return false
        }
    }

    static func isComplete(_ stadiums: [Stadium], for summary: StadiumReleaseSummary) -> Bool {
        !stadiums.isEmpty
            && stadiums.count == summary.stadiumCount
            && Set(stadiums.map(\.id)).count == stadiums.count
            && Set(stadiums.map(\.clubID)).count == stadiums.count
    }

    // MARK: - When to check

    private var isCheckDue: Bool {
        guard let last = defaults.object(forKey: Self.lastCheckedKey) as? Date else { return true }
        // A date in the future means the clock was wrong, so check again.
        return last > now() || now().timeIntervalSince(last) >= Self.timeBetweenChecks
    }

    private func recordCheck() {
        defaults.set(now(), forKey: Self.lastCheckedKey)
    }

    // MARK: - The saved copy

    /// Returns nil if there's no saved copy, or an app update has changed the format. The supplied set is used instead.
    private static func load(from file: URL) -> StadiumRelease? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(StadiumRelease.self, from: data)
    }

    private func save(_ release: StadiumRelease) throws {
        try FileManager.default.createDirectory(at: savedFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Atomic, so a crash part-way can't leave half a file.
        try JSONEncoder().encode(release).write(to: savedFile, options: .atomic)
    }
}
