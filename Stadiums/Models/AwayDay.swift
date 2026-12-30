import CoreLocation
import MapKit

/// Where an away day starts: a ground, a town, or a place found with Apple Maps.
struct StartingPlace: Hashable, Identifiable {
    var name: String
    /// A line to tell similar names apart, such as the club.
    var detail = ""
    var coordinates: Coordinates
    /// Set when it's a ground, so it isn't listed as being near itself.
    var stadiumID: Int?

    var id: Self { self }

    init(name: String, detail: String = "", coordinates: Coordinates, stadiumID: Int? = nil) {
        self.name = name
        self.detail = detail
        self.coordinates = coordinates
        self.stadiumID = stadiumID
    }

    init(_ stadium: Stadium) {
        self.init(name: stadium.name, detail: stadium.club, coordinates: stadium.coordinates, stadiumID: stadium.id)
    }

    /// Towns with a ground, then grounds, that match what was typed. This needs no connection.
    static func matching(_ search: String, in stadiums: [Stadium]) -> [StartingPlace] {
        guard !search.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let towns = Dictionary(grouping: stadiums, by: \.city)
            .filter { $0.key.localizedStandardContains(search) }
            .map { town, grounds in
                // The middle of its grounds, which is close enough for a town.
                StartingPlace(name: town, detail: grounds.count == 1 ? "1 ground" : "\(grounds.count) grounds", coordinates: Coordinates(
                    latitude: grounds.map(\.coordinates.latitude).reduce(0, +) / Double(grounds.count),
                    longitude: grounds.map(\.coordinates.longitude).reduce(0, +) / Double(grounds.count)))
            }
        let grounds = stadiums.filter { $0.matches(search) }.map { StartingPlace($0) }
        func inOrder(_ places: [StartingPlace]) -> [StartingPlace] {
            places.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return inOrder(towns) + inOrder(grounds)
    }
}

/// The grounds near a place, nearest first.
struct AwayDay {
    struct Ground: Identifiable {
        var stadium: Stadium
        /// In a straight line.
        var distance: Measurement<UnitLength>
        var id: Int { stadium.id }
    }

    /// How many to show when there's nothing near.
    static let fallback = 3

    var grounds: [Ground]
    /// Whether these are the nearest few, because none are within the limit.
    var isBeyondLimit: Bool

    init(from start: StartingPlace, stadiums: [Stadium], visited: Set<Int>, includesVisited: Bool, miles: Int = Profile.default.awayDayMiles) {
        let here = CLLocation(latitude: start.coordinates.latitude, longitude: start.coordinates.longitude)
        let sorted = stadiums
            .filter { $0.id != start.stadiumID && (includesVisited || !visited.contains($0.id)) }
            .map { stadium in
                let there = CLLocation(latitude: stadium.coordinates.latitude, longitude: stadium.coordinates.longitude)
                return Ground(stadium: stadium, distance: Measurement(value: here.distance(from: there), unit: .meters))
            }
            .sorted { $0.distance < $1.distance }
        let limit = Measurement(value: Double(miles), unit: UnitLength.miles)
        let near = sorted.filter { $0.distance <= limit }
        isBeyondLimit = near.isEmpty && !sorted.isEmpty
        grounds = isBeyondLimit ? Array(sorted.prefix(Self.fallback)) : near
    }
}

/// Finds places the app doesn't know. What's typed goes to Apple Maps, so this runs only when someone taps Search.
enum PlaceSearch {
    @MainActor static func places(matching text: String) async throws -> [StartingPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .address
        // Great Britain, where the grounds are.
        request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 54, longitude: -2.5),
                                            span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 8))
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.prefix(10).compactMap { item in
            guard let name = item.name else { return nil }
            let place = item.placemark
            return StartingPlace(name: name, detail: [place.administrativeArea, place.country].compactMap { $0 }.joined(separator: ", "),
                                 coordinates: Coordinates(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude))
        }
    }
}

extension Stadium {
    /// Opens Apple Maps with directions from wherever the person is.
    /// What someone gets when a ground is shared: its place on Apple Maps, with its name.
    var mapLink: URL {
        // The place never needs changing to fit in a link, and an unusual name is made safe.
        URL(string: "https://maps.apple.com/")!.appending(queryItems: [
            URLQueryItem(name: "ll", value: "\(coordinates.latitude),\(coordinates.longitude)"),
            URLQueryItem(name: "q", value: name)
        ])
    }

    @MainActor func openDirections(by transport: Transport) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: locationCoordinate))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: transport == .car ? MKLaunchOptionsDirectionsModeDriving : MKLaunchOptionsDirectionsModeTransit])
    }
}

extension Coordinates {
    /// In a straight line.
    func distance(to other: Coordinates) -> Measurement<UnitLength> {
        let here = CLLocation(latitude: latitude, longitude: longitude)
        return Measurement(value: here.distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude)), unit: .meters)
    }
}
