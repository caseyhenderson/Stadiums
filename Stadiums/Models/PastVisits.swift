import Foundation

/// Where and when a photo was taken. The picture itself isn't needed.
struct PhotoPlace: Sendable {
    let id: String
    let date: Date
    let latitude: Double
    let longitude: Double
}

/// A day when photos were taken near a stadium, so there may have been a visit.
struct PastVisit: Identifiable, Hashable, Sendable {
    let stadiumID: Int
    /// "2022-03-12", in UK time, as every ground is in the UK.
    let day: String
    /// Oldest first.
    let photoIDs: [String]
    /// There are photos from here on so many days that the person may live or work nearby.
    let isOftenNearby: Bool

    var id: String { Self.id(stadiumID: stadiumID, day: day) }

    /// Midday, so it's the same day wherever the phone is later.
    var date: Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return PastVisitFinder.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? .distantPast
    }

    static func id(stadiumID: Int, day: String) -> String { "\(stadiumID) \(day)" }
}

/// Turns photo dates and places into possible visits. It adds one photo at a time, so a large library needn't be in memory.
struct PastVisitFinder: Sendable {
    /// In metres, from the middle of the ground.
    static let radius = 300.0
    /// More days than this in any year means the person is often nearby.
    static let mostDaysInAYear = 10
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }()

    private struct Ground {
        let id: Int
        let latitude: Double
        let longitude: Double
        /// A degree of longitude gets shorter further north.
        let metresPerLongitude: Double
    }

    private static let metresPerLatitude = 111_195.0

    private let grounds: [Ground]
    private let now: Date
    private var photos: [Int: [String: [PhotoPlace]]] = [:]

    init(stadiums: [Stadium], now: Date = .now) {
        grounds = stadiums.map {
            Ground(id: $0.id, latitude: $0.coordinates.latitude, longitude: $0.coordinates.longitude,
                   metresPerLongitude: Self.metresPerLatitude * cos($0.coordinates.latitude * .pi / 180))
        }
        self.now = now
    }

    mutating func add(_ photo: PhotoPlace) {
        // A date in the future means the camera's clock was wrong.
        guard photo.date <= now, let id = stadiumID(near: photo) else { return }
        photos[id, default: [:]][Self.day(of: photo.date, in: Self.calendar), default: []].append(photo)
    }

    /// The nearest ground within range.
    private func stadiumID(near photo: PhotoPlace) -> Int? {
        var nearest: (id: Int, squared: Double)?
        for ground in grounds {
            let north = (photo.latitude - ground.latitude) * Self.metresPerLatitude
            // Rules out almost every photo before doing any more work.
            guard abs(north) <= Self.radius else { continue }
            let east = (photo.longitude - ground.longitude) * ground.metresPerLongitude
            let squared = north * north + east * east
            if squared <= Self.radius * Self.radius, squared < nearest?.squared ?? .infinity { nearest = (ground.id, squared) }
        }
        return nearest?.id
    }

    /// Newest first, with places the person is often near at the end. `hidden` holds the IDs of days already in the
    /// log, and those marked as not a visit.
    func suggestions(hiding hidden: Set<String> = []) -> [PastVisit] {
        photos.flatMap { stadiumID, days in
            // Every day counts here, including those already logged.
            let isOftenNearby = Dictionary(grouping: days.keys) { $0.prefix(4) }.values.contains { $0.count > Self.mostDaysInAYear }
            return days.map { day, photos in
                PastVisit(stadiumID: stadiumID, day: day, photoIDs: photos.sorted { $0.date < $1.date }.map(\.id),
                          isOftenNearby: isOftenNearby)
            }
        }
        .filter { !hidden.contains($0.id) }
        .sorted {
            if $0.isOftenNearby != $1.isOftenNearby { return !$0.isOftenNearby }
            return ($0.day, $1.stadiumID) > ($1.day, $0.stadiumID)
        }
    }

    static func day(of date: Date, in calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
