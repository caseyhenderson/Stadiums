import Foundation
import ImageIO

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
    /// The photo as a .jpg file.
    func photo(forStadium id: Int) async throws -> Data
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
    private let photos: StadiumPhotos
    private let savedFile: URL
    private let defaults: UserDefaults
    private let now: () -> Date
    private var isUpdating = false

    init(bundled: StadiumRelease = .bundled,
         source: StadiumSource? = nil,
         photos: StadiumPhotos = .shared,
         savedFile: URL = .applicationSupportDirectory.appending(path: "stadiums.json"),
         defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init) {
        self.source = source
        self.photos = photos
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
            let new = StadiumRelease(version: latest.version, stadiums: Self.inOrder(stadiums))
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

    /// Downloads any new or changed photos. Call this after every check, so photos missed earlier are tried again.
    func downloadPhotos() async {
        guard let source else { return }
        await photos.download(for: stadiums, from: source)
    }

    static func isComplete(_ stadiums: [Stadium], for summary: StadiumReleaseSummary) -> Bool {
        !stadiums.isEmpty
            && stadiums.count == summary.stadiumCount
            && Set(stadiums.map(\.id)).count == stadiums.count
            && Set(stadiums.map(\.clubID)).count == stadiums.count
    }

    /// By league, then club, like the supplied file. The home screen shows them in this order, but a download can
    /// arrive in any order.
    static func inOrder(_ stadiums: [Stadium]) -> [Stadium] {
        let leagues: [Stadium.Category] = [.premierleague, .championship, .leagueone, .leaguetwo, .international]
        return stadiums.sorted {
            let (first, second) = (leagues.firstIndex(of: $0.category) ?? leagues.count, leagues.firstIndex(of: $1.category) ?? leagues.count)
            return first == second ? $0.club < $1.club : first < second
        }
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

/// Finds each stadium's photo: the one supplied with the app, or a newer download.
///
/// Screens that show a photo update by themselves when a newer one arrives.
@MainActor @Observable
final class StadiumPhotos {
    static let shared = StadiumPhotos()
    /// Stops trying after this many failures, as the connection has probably gone.
    private static let maximumFailures = 3

    /// The version of each downloaded photo, by stadium ID.
    private var downloaded: [Int: Int] = [:]
    @ObservationIgnored private var isDownloading = false
    private let folder: URL
    private let supplied: [Int: Stadium]

    init(folder: URL = .applicationSupportDirectory.appending(path: "photos"), supplied: [Stadium] = stadiumData) {
        self.folder = folder
        self.supplied = Dictionary(supplied.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            // Named by stadium ID and version, such as "1083-2.jpg".
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 2 else { continue }
            if parts[1] > version(for: parts[0]) {
                downloaded[parts[0]] = parts[1]
            } else {
                // An app update has caught up with this one.
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Returns nil if there's no photo yet. Until a changed photo arrives, this is the older one.
    /// - Parameter size: `.large` looks for a larger copy in the app first. Not every ground has one, and the watch has none.
    func file(for stadium: Stadium, size: PhotoSize = .medium) -> URL? {
        if let version = downloaded[stadium.id] { return file(stadium.id, version) }
        guard let name = supplied[stadium.id]?.imageName else { return nil }
        if size == .large, let large = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "LargePhotos") { return large }
        return Bundle.main.url(forResource: name, withExtension: "jpg")
    }

    func download(for stadiums: [Stadium], from source: StadiumSource) async {
        guard !isDownloading else { return }
        isDownloading = true
        defer { isDownloading = false }
        var failures = 0
        for stadium in stadiums where stadium.photoVersion > version(for: stadium.id) {
            do {
                try save(try await source.photo(forStadium: stadium.id), for: stadium)
            } catch {
                failures += 1
                if failures == Self.maximumFailures { return }
            }
        }
    }

    private struct UnreadablePhoto: Error {}

    private func save(_ data: Data, for stadium: Stadium) throws {
        guard let image = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(image) > 0 else {
            throw UnreadablePhoto()
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file(stadium.id, stadium.photoVersion), options: .atomic)
        let old = downloaded.updateValue(stadium.photoVersion, forKey: stadium.id)
        if let old { try? FileManager.default.removeItem(at: file(stadium.id, old)) }
    }

    /// The version on this device, or 0 if there's no photo.
    private func version(for id: Int) -> Int {
        max(downloaded[id] ?? 0, supplied[id]?.photoVersion ?? 0)
    }

    private func file(_ id: Int, _ version: Int) -> URL {
        folder.appending(path: "\(id)-\(version).jpg")
    }
}
