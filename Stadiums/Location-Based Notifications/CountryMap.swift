//
//  CountryMap.swift
//  Stadiums
//
//  Created by Casey Henderson on 19/06/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// The one that does the actual work populating the map
import SwiftUI
import MapKit


/// How far someone has got with a stadium. The colours and symbols match the buttons on its screen.
enum VisitStatus: CaseIterable {
    case visited, wantToVisit, notVisited

    var name: String {
        switch self {
        case .visited: "Visited"
        case .wantToVisit: "Want to visit"
        case .notVisited: "Not visited"
        }
    }

    var symbol: String {
        switch self {
        case .visited: "checkmark"
        case .wantToVisit: "bookmark.fill"
        case .notVisited: "mappin"
        }
    }

    /// Dark enough for a white symbol to stand out, which the system's green and grey aren't.
    var color: UIColor {
        switch self {
        case .visited: UIColor(red: 0.05, green: 0.42, blue: 0.21, alpha: 1)
        case .wantToVisit: UIColor(red: 0.04, green: 0.36, blue: 0.77, alpha: 1)
        case .notVisited: UIColor(red: 0.42, green: 0.42, blue: 0.45, alpha: 1)
        }
    }
}

/// A stadium and what its pin should show.
struct MapGround: Hashable {
    let stadium: Stadium
    let status: VisitStatus
    /// Visited, and on Want to visit for another trip.
    var wantsToReturn = false

    var statusText: String { wantsToReturn ? "Visited, want to return" : status.name }
}

/// Which stadiums the map shows. Nothing chosen shows them all.
struct MapFilter: Equatable {
    var league: Stadium.Category?
    var status: VisitStatus?

    var isOn: Bool { self != MapFilter() }

    func includes(_ ground: MapGround) -> Bool {
        isInLeague(ground) && (status == nil || ground.status == status)
    }

    func isInLeague(_ ground: MapGround) -> Bool {
        league == nil || ground.stadium.category == league
    }

    /// For VoiceOver, such as "Premier League, visited".
    var summary: String {
        [league?.rawValue ?? "All leagues", status?.name.lowercased()].compactMap { $0 }.joined(separator: ", ")
    }
}

extension UserData {
    var mapGrounds: [MapGround] {
        stadiums.map { stadium in
            let isWanted = wantsToVisit(stadium)
            guard isFavourite(stadium) else {
                return MapGround(stadium: stadium, status: isWanted ? .wantToVisit : .notVisited)
            }
            return MapGround(stadium: stadium, status: .visited, wantsToReturn: isWanted)
        }
    }
}

/// This wraps UIKit's map because SwiftUI's draws every pin at once, piled on top of each other. This one joins
/// overlapping pins into a group until there's room.
struct CountryMap: UIViewRepresentable {
    var grounds: [MapGround]
    /// The chosen league. The map moves to fit it when it changes.
    var league: Stadium.Category?
    /// Where the map moves to: every stadium in the league, even those the filter hides.
    var area: [Stadium]
    /// Called when someone taps the button on a pin's label.
    var open: (Stadium) -> Void = { _ in }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.tintColor = UIColor(Color.pitch)
        map.register(StadiumGroupView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier)
        map.addAnnotations(Self.pins(for: grounds))
        if let region = Self.region(for: area) { map.setRegion(region, animated: false) }
        context.coordinator.league = league
        return map
    }

    /// The map stays open in its tab, so it has to follow new visits and a newly downloaded set of stadiums.
    /// It moves only when the league changes, as anything else would pull it away from someone using it.
    func updateUIView(_ map: MKMapView, context: Context) {
        var new = Dictionary(uniqueKeysWithValues: grounds.map { ($0.stadium, $0) })
        var old: [StadiumPin] = []
        for pin in map.annotations.compactMap({ $0 as? StadiumPin }) {
            guard let ground = new.removeValue(forKey: pin.ground.stadium) else {
                old.append(pin)
                continue
            }
            guard ground != pin.ground else { continue }
            // Changed in place, so an open label stays open.
            pin.ground = ground
            if let view = map.view(for: pin) { Coordinator.style(view, for: pin) }
        }
        map.removeAnnotations(old)
        map.addAnnotations(Self.pins(for: Array(new.values)))
        // A group's count depends on its stadiums.
        for group in map.annotations.compactMap({ $0 as? MKClusterAnnotation }) {
            (map.view(for: group) as? StadiumGroupView)?.update()
        }
        if context.coordinator.league != league {
            context.coordinator.league = league
            if let region = Self.region(for: area) {
                map.setRegion(region, animated: !UIAccessibility.isReduceMotionEnabled)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(open: open) }

    static func pins(for grounds: [MapGround]) -> [StadiumPin] {
        grounds.map(StadiumPin.init)
    }

    /// An area that shows every stadium, with a little space around them.
    static func region(for stadiums: [Stadium]) -> MKCoordinateRegion? {
        let latitudes = stadiums.map(\.locationCoordinate.latitude)
        let longitudes = stadiums.map(\.locationCoordinate.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return nil }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(latitudeDelta: max((north - south) * 1.2, 0.05), longitudeDelta: max((east - west) * 1.2, 0.05)))
    }

    /// Adds a button to each pin's label, and opens the stadium when it's tapped.
    final class Coordinator: NSObject, MKMapViewDelegate {
        private let open: (Stadium) -> Void
        /// The league the map last moved to.
        var league: Stadium.Category?

        init(open: @escaping (Stadium) -> Void) { self.open = open }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let pin = annotation as? StadiumPin else { return nil }
            let view = mapView.dequeueReusableAnnotationView(
                withIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier, for: annotation)
            view.canShowCallout = true
            let button = UIButton(type: .detailDisclosure)
            button.accessibilityLabel = "Open \(pin.ground.stadium.name)"
            view.rightCalloutAccessoryView = button
            Self.style(view, for: pin)
            return view
        }

        static func style(_ view: MKAnnotationView, for pin: StadiumPin) {
            guard let marker = view as? MKMarkerAnnotationView else { return }
            marker.clusteringIdentifier = "stadium"
            marker.markerTintColor = pin.ground.status.color
            marker.glyphImage = UIImage(systemName: pin.ground.status.symbol)
            marker.accessibilityLabel = "\(pin.ground.stadium.name), \(pin.ground.statusText.lowercased())"
        }

        /// Zooms in on a group until it splits up.
        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            guard let group = annotation as? MKClusterAnnotation else { return }
            mapView.deselectAnnotation(group, animated: false)
            let stadiums = group.memberAnnotations.compactMap { ($0 as? StadiumPin)?.ground.stadium }
            guard let region = CountryMap.region(for: stadiums) else { return }
            mapView.setRegion(region, animated: !UIAccessibility.isReduceMotionEnabled)
        }

        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
            guard let pin = view.annotation as? StadiumPin else { return }
            open(pin.ground.stadium)
        }
    }
}

final class StadiumPin: MKPointAnnotation {
    var ground: MapGround { didSet { describe() } }

    init(_ ground: MapGround) {
        self.ground = ground
        super.init()
        coordinate = ground.stadium.locationCoordinate
        title = ground.stadium.name
        describe()
    }

    private func describe() {
        subtitle = "\(ground.stadium.club) · \(ground.statusText)"
    }
}

/// A round badge for several stadiums that are too close together to show, such as "3/8" for three visited out of eight.
final class StadiumGroupView: MKAnnotationView {
    private let label = UILabel()
    private static let side: CGFloat = 44

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame.size = CGSize(width: Self.side, height: Self.side)
        label.frame = bounds.insetBy(dx: 5, dy: 0)
        label.textAlignment = .center
        label.textColor = .white
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .bold)
        label.adjustsFontSizeToFitWidth = true
        label.baselineAdjustment = .alignCenters
        layer.cornerRadius = Self.side / 2
        layer.borderWidth = 2
        layer.borderColor = UIColor.white.cgColor
        addSubview(label)
        collisionMode = .circle
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "Zooms in"
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func prepareForDisplay() {
        super.prepareForDisplay()
        displayPriority = .required
        update()
    }

    func update() {
        guard let group = annotation as? MKClusterAnnotation else { return }
        let summary = GroupSummary(group.memberAnnotations.compactMap { ($0 as? StadiumPin)?.ground })
        label.text = summary.text
        backgroundColor = summary.isComplete ? VisitStatus.visited.color : VisitStatus.notVisited.color
        accessibilityLabel = summary.spokenText
    }
}

/// What a group of stadiums shows.
struct GroupSummary {
    let visited: Int
    let total: Int

    init(_ grounds: [MapGround]) {
        visited = grounds.filter { $0.status == .visited }.count
        total = grounds.count
    }

    var isComplete: Bool { visited == total }
    /// The tick means it doesn't depend on colour.
    var text: String { isComplete ? "✓\u{2009}\(total)" : "\(visited)/\(total)" }
    var spokenText: String { isComplete ? "\(total) stadiums, all visited" : "\(total) stadiums, \(visited) visited" }
}

struct CountryMap_Previews: PreviewProvider {
    static var previews: some View {
        CountryMap(grounds: UserData().mapGrounds, area: UserData().stadiums)
    }
}


