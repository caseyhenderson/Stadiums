import Observation
import Photos
import UIKit

enum PhotoAccess: Sendable {
    /// `some` means the person chose which photos the app can see.
    case notAsked, all, some, refused
}

/// Where photos come from, so tests can use made-up ones.
protocol PhotoSource: Sendable {
    func access() -> PhotoAccess
    func requestAccess() async -> PhotoAccess
    /// Passes on the photos that have a place, a batch at a time, with how much has been read, from 0 to 1.
    /// Throws if the task is cancelled.
    func read(_ receive: ([PhotoPlace], Double) -> Void) throws
    /// Small versions of a picture, each better than the last. Empty if there isn't one on this device.
    func thumbnails(_ id: String, side: CGFloat) -> AsyncStream<UIImage>
}

/// The person's own library. The app never changes it.
struct PhotoLibrary: PhotoSource {
    func access() -> PhotoAccess {
        Self.access(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    /// Photos has no smaller request that allows reading, so this asks for more than the app uses.
    func requestAccess() async -> PhotoAccess {
        Self.access(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

    private static func access(_ status: PHAuthorizationStatus) -> PhotoAccess {
        switch status {
        case .notDetermined: .notAsked
        case .authorized: .all
        case .limited: .some
        default: .refused
        }
    }

    /// Photos can't search by place, so this goes through every photo. It reads only details, never the pictures.
    func read(_ receive: ([PhotoPlace], Double) -> Void) throws {
        let options = PHFetchOptions()
        options.includeHiddenAssets = false
        let photos = PHAsset.fetchAssets(with: .image, options: options)
        for start in stride(from: 0, to: photos.count, by: 500) {
            try Task.checkCancellation()
            let end = min(start + 500, photos.count)
            // Frees each batch before reading the next.
            autoreleasepool {
                let places = photos.objects(at: IndexSet(start..<end)).compactMap { photo -> PhotoPlace? in
                    guard let date = photo.creationDate, let place = photo.location?.coordinate else { return nil }
                    return PhotoPlace(id: photo.localIdentifier, date: date, latitude: place.latitude, longitude: place.longitude)
                }
                receive(places, Double(end) / Double(photos.count))
            }
        }
    }

    func thumbnails(_ id: String, side: CGFloat) -> AsyncStream<UIImage> {
        AsyncStream { continuation in
            guard let photo = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return continuation.finish() }
            let options = PHImageRequestOptions()
            // Passes on a quick version if there is one, then a sharper one.
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            let request = PHImageManager.default().requestImage(for: photo, targetSize: CGSize(width: side, height: side),
                                                                contentMode: .aspectFill, options: options) { image, info in
                if let image { continuation.yield(image) }
                if info?[PHImageResultIsDegradedKey] as? Bool != true { continuation.finish() }
            }
            continuation.onTermination = { reason in
                if case .cancelled = reason { PHImageManager.default().cancelImageRequest(request) }
            }
        }
    }
}

/// One search of the photo library for past visits.
@MainActor @Observable
final class PastVisitSearch {
    enum State: Equatable {
        case notStarted, refused, finished
        /// How much has been searched, from 0 to 1.
        case searching(Double)
    }

    private(set) var state = State.notStarted
    /// Whether only the photos the person chose could be searched.
    private(set) var isLimited = false
    private(set) var suggestions: [PastVisit] = []

    @ObservationIgnored let source: any PhotoSource
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var finder: PastVisitFinder?
    /// Only the ground and day are kept.
    private static let notVisitsKey = "notPastVisits"

    init(source: any PhotoSource = PhotoLibrary(), defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
    }

    /// Asks for permission if it hasn't been asked for, so only call this when someone wants to search.
    /// Cancelling the task stops the search.
    func start(stadiums: [Stadium], logged: Set<String>) async {
        var access = source.access()
        if access == .notAsked { access = await source.requestAccess() }
        guard access == .all || access == .some else {
            state = .refused
            return
        }
        isLimited = access == .some
        state = .searching(0)
        // Progress arrives in order, and only the newest matters if the screen falls behind.
        let (progress, report) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        async let result = Self.search(source, for: PastVisitFinder(stadiums: stadiums), report: report)
        for await share in progress { state = .searching(share) }
        guard let found = try? await result else {
            state = .notStarted
            return
        }
        finder = found
        update(logged: logged)
        state = .finished
    }

    /// Leaves out days that are in the log, or were marked as not a visit.
    func update(logged: Set<String>) {
        suggestions = finder?.suggestions(hiding: logged.union(notVisits)) ?? []
    }

    func hide(_ visit: PastVisit) {
        defaults.set(notVisits.union([visit.id]).sorted(), forKey: Self.notVisitsKey)
        suggestions.removeAll { $0.id == visit.id }
    }

    private var notVisits: Set<String> { Set(defaults.stringArray(forKey: Self.notVisitsKey) ?? []) }

    /// `@concurrent` always runs away from the main thread, so the screen stays responsive.
    @concurrent private static func search(_ source: any PhotoSource, for finder: PastVisitFinder,
                                           report: AsyncStream<Double>.Continuation) async throws -> PastVisitFinder {
        defer { report.finish() }
        var finder = finder
        try source.read { photos, share in
            for photo in photos { finder.add(photo) }
            report.yield(share)
        }
        return finder
    }
}
