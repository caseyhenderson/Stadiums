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

    /// Around a pin that isn't filled in, and for the symbol inside it. Lighter in dark mode.
    var edge: UIColor {
        switch self {
        case .visited: .white
        case .wantToVisit: UIColor(Color.wanted)
        case .notVisited: UIColor(Color.quiet)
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

    /// Someone returning to a ground has visited it and wants to visit it.
    func includes(_ ground: MapGround) -> Bool {
        isInLeague(ground) && (status == nil || ground.status == status || (status == .wantToVisit && ground.wantsToReturn))
    }

    func isInLeague(_ ground: MapGround) -> Bool {
        league == nil || ground.stadium.category == league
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
    /// Goes up each time a zoom button is tapped, so the map knows there's something new to do.
    struct Zoom: Equatable {
        private(set) var taps = 0
        private(set) var scale = 1.0
        mutating func closer() { taps += 1; scale = 0.5 }
        mutating func further() { taps += 1; scale = 2 }
    }

    var grounds: [MapGround]
    /// The chosen league. The map moves to fit it when it changes.
    var league: Stadium.Category?
    /// Where the map moves to: every stadium in the league, even those the filter hides.
    var area: [Stadium]
    var zoom = Zoom()
    /// The stadium whose card is open.
    @Binding var chosenID: Int?

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.tintColor = UIColor(Color.pitch)
        map.register(StadiumPinView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        map.register(StadiumGroupView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier)
        map.addAnnotations(Self.pins(for: grounds))
        if let region = Self.region(for: area) { map.setRegion(region, animated: false) }
        context.coordinator.league = league
        context.coordinator.zoom = zoom
        return map
    }

    /// The map stays open in its tab, so it has to follow new visits and a newly downloaded set of stadiums.
    /// It moves only for a new league, a zoom button or a pin its card would hide. Anything else would pull it away from
    /// someone using it.
    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.chosenID = $chosenID
        var new = Dictionary(uniqueKeysWithValues: grounds.map { ($0.stadium, $0) })
        var old: [StadiumPin] = []
        for pin in map.annotations.compactMap({ $0 as? StadiumPin }) {
            guard let ground = new.removeValue(forKey: pin.ground.stadium) else {
                old.append(pin)
                continue
            }
            guard ground != pin.ground else { continue }
            pin.ground = ground
            (map.view(for: pin) as? StadiumPinView)?.update()
        }
        map.removeAnnotations(old)
        map.addAnnotations(Self.pins(for: Array(new.values)))
        // A group's count depends on its stadiums.
        for group in map.annotations.compactMap({ $0 as? MKClusterAnnotation }) {
            (map.view(for: group) as? StadiumGroupView)?.update()
        }
        // The card was closed.
        if chosenID == nil {
            for pin in map.selectedAnnotations { map.deselectAnnotation(pin, animated: false) }
        }
        let moves = !UIAccessibility.isReduceMotionEnabled
        if context.coordinator.league != league {
            context.coordinator.league = league
            if let region = Self.region(for: area) { map.setRegion(region, animated: moves) }
        }
        if context.coordinator.zoom != zoom {
            context.coordinator.zoom = zoom
            map.setRegion(map.region.scaled(by: zoom.scale), animated: moves)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(chosenID: $chosenID) }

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

    final class Coordinator: NSObject, MKMapViewDelegate {
        var chosenID: Binding<Int?>
        /// The league the map last moved to.
        var league: Stadium.Category?
        var zoom = Zoom()

        init(chosenID: Binding<Int?>) { self.chosenID = chosenID }

        /// Opens a stadium's card, or zooms in on a group until it splits up.
        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            if let pin = annotation as? StadiumPin {
                chosenID.wrappedValue = pin.ground.stadium.id
                keepInView(pin, on: mapView)
            }
            guard let group = annotation as? MKClusterAnnotation else { return }
            mapView.deselectAnnotation(group, animated: false)
            let stadiums = group.memberAnnotations.compactMap { ($0 as? StadiumPin)?.ground.stadium }
            guard let region = CountryMap.region(for: stadiums) else { return }
            mapView.setRegion(region, animated: !UIAccessibility.isReduceMotionEnabled)
        }

        func mapView(_ mapView: MKMapView, didDeselect annotation: MKAnnotation) {
            // Choosing another pin deselects this one first, and that one's card should stay.
            guard let pin = annotation as? StadiumPin, chosenID.wrappedValue == pin.ground.stadium.id else { return }
            chosenID.wrappedValue = nil
        }

        /// The card makes the map shorter, which can leave the chosen pin past its edge.
        private func keepInView(_ pin: StadiumPin, on map: MKMapView) {
            Task {
                // Until the card has appeared.
                try? await Task.sleep(for: .milliseconds(100))
                let place = map.convert(pin.coordinate, toPointTo: map)
                if !map.bounds.insetBy(dx: 24, dy: 24).contains(place) {
                    map.setCenter(pin.coordinate, animated: !UIAccessibility.isReduceMotionEnabled)
                }
            }
        }
    }
}

extension MKCoordinateRegion {
    /// Smaller than 1 is closer. Never further out than the whole world.
    func scaled(by scale: Double) -> MKCoordinateRegion {
        MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: min(span.latitudeDelta * scale, 120),
                                                                  longitudeDelta: min(span.longitudeDelta * scale, 120)))
    }
}

final class StadiumPin: MKPointAnnotation {
    var ground: MapGround

    init(_ ground: MapGround) {
        self.ground = ground
        super.init()
        coordinate = ground.stadium.locationCoordinate
        title = ground.stadium.name
    }
}

/// Draws itself again when dark mode, contrast or the text size changes.
class DrawnAnnotationView: MKAnnotationView {
    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityTraits = .button
        collisionMode = .circle
        prepare()
        // Replaces `traitCollectionDidChange`, and says exactly which changes matter.
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self,
                                 UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in view.update() }
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    /// The map chooses which pins to group by their size and settings, before it asks to show them. So they're ready as
    /// soon as the view has something to show.
    override var annotation: (any MKAnnotation)? { didSet { prepare() } }

    override func prepareForDisplay() {
        super.prepareForDisplay()
        // The card says more than Apple's label would. The map turns the label on by itself, so this turns it off last.
        canShowCallout = false
        update()
    }

    func prepare() { update() }

    func update() { setNeedsDisplay() }

    /// Grows with the text size, but not so far that one circle covers the map.
    func scaled(_ size: CGFloat, upTo limit: CGFloat) -> CGFloat {
        min(UIFontMetrics(forTextStyle: .footnote).scaledValue(for: size, compatibleWith: traitCollection), limit)
    }

    func circle(_ radius: CGFloat) -> UIBezierPath {
        UIBezierPath(arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
    }
}

/// One stadium: a green circle with a tick, a white one with a blue bookmark, or an empty one.
final class StadiumPinView: DrawnAnnotationView {
    override func prepare() {
        clusteringIdentifier = "stadium"
        // Lets pins give way to a group. A view like this starts as `.required`, which never does.
        displayPriority = .defaultHigh
        super.prepare()
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        setNeedsDisplay()
    }

    override func update() {
        super.update()
        // Large enough to tap, though the circle inside is smaller.
        let side = max(44, scaled(36, upTo: 60))
        bounds.size = CGSize(width: side, height: side)
        guard let ground = (annotation as? StadiumPin)?.ground else { return }
        accessibilityLabel = "\(ground.stadium.name), \(ground.statusText.lowercased())"
    }

    override func draw(_ rect: CGRect) {
        guard let ground = (annotation as? StadiumPin)?.ground else { return }
        let radius = scaled(isSelected ? 17 : 12, upTo: isSelected ? 26 : 20)
        let isVisited = ground.status == .visited
        (isVisited ? VisitStatus.visited.color : UIColor.systemBackground).setFill()
        circle(radius).fill()
        ground.status.edge.setStroke()
        let ring = circle(radius)
        ring.lineWidth = 3
        ring.stroke()
        guard ground.status != .notVisited else { return }
        let size = UIImage.SymbolConfiguration(pointSize: radius * 0.95, weight: .bold)
        guard let symbol = UIImage(systemName: ground.status.symbol, withConfiguration: size)?
            .withTintColor(ground.status.edge, renderingMode: .alwaysOriginal) else { return }
        symbol.draw(at: CGPoint(x: bounds.midX - symbol.size.width / 2, y: bounds.midY - symbol.size.height / 2))
    }
}

/// Several stadiums that are too close together to show. The ring fills as they're visited, and a blue dot means one of
/// them is on Want to visit.
final class StadiumGroupView: DrawnAnnotationView {
    private var summary: GroupSummary?

    override func prepare() {
        super.prepare()
        displayPriority = .required
        accessibilityHint = "Zooms in"
    }

    override func update() {
        super.update()
        let side = scaled(46, upTo: 84)
        bounds.size = CGSize(width: side, height: side)
        guard let group = annotation as? MKClusterAnnotation else { return }
        summary = GroupSummary(group.memberAnnotations.compactMap { ($0 as? StadiumPin)?.ground })
        accessibilityLabel = summary?.spokenText
    }

    override func draw(_ rect: CGRect) {
        guard let summary else { return }
        let line = bounds.width * 0.09, radius = (bounds.width - line) / 2 - 1
        UIColor.systemBackground.setFill()
        circle(radius).fill()
        UIColor.systemGray3.setStroke()
        let track = circle(radius)
        track.lineWidth = line
        track.stroke()
        if summary.visited > 0 {
            let start = -CGFloat.pi / 2
            let progress = UIBezierPath(arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: radius, startAngle: start,
                                        endAngle: start + 2 * .pi * CGFloat(summary.visited) / CGFloat(summary.total), clockwise: true)
            progress.lineWidth = line
            UIColor(Color.pitch).setStroke()
            progress.stroke()
        }
        // Shrinks to fit inside the ring.
        var font = UIFont.monospacedDigitSystemFont(ofSize: bounds.width * 0.32, weight: .bold)
        let width = (summary.text as NSString).size(withAttributes: [.font: font]).width, room = 2 * (radius - line)
        if width > room { font = font.withSize(font.pointSize * room / width) }
        let words = NSAttributedString(string: summary.text, attributes: [.font: font, .foregroundColor: UIColor.label])
        let size = words.size()
        words.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
        if summary.isWanted {
            let side = bounds.width * 0.28
            let dot = UIBezierPath(ovalIn: CGRect(x: bounds.maxX - side - 1, y: 1, width: side, height: side))
            UIColor(Color.wanted).setFill()
            dot.fill()
            UIColor.systemBackground.setStroke()
            dot.lineWidth = 2
            dot.stroke()
        }
    }
}

/// What a group of stadiums shows.
struct GroupSummary {
    let visited: Int
    let total: Int
    /// Whether any of them is on Want to visit.
    let isWanted: Bool
    /// The stadium nearest the middle, so each group has a name of its own.
    let middle: String

    init(_ grounds: [MapGround]) {
        visited = grounds.filter { $0.status == .visited }.count
        total = grounds.count
        isWanted = grounds.contains { $0.status == .wantToVisit || $0.wantsToReturn }
        let places = grounds.map(\.stadium.coordinates), count = Double(max(places.count, 1))
        let centre = Coordinates(latitude: places.map(\.latitude).reduce(0, +) / count, longitude: places.map(\.longitude).reduce(0, +) / count)
        middle = grounds.map(\.stadium).min { $0.coordinates.distance(to: centre) < $1.coordinates.distance(to: centre) }?.name ?? ""
    }

    var isComplete: Bool { visited == total }
    /// The tick means it doesn't depend on colour.
    var text: String { isComplete ? "✓\u{2009}\(total)" : "\(visited)/\(total)" }
    var spokenText: String {
        "\(total) grounds around \(middle), \(isComplete ? "all" : "\(visited)") visited" + (isWanted ? ", one or more on your list" : "")
    }
}

struct CountryMap_Previews: PreviewProvider {
    static var previews: some View {
        CountryMap(grounds: UserData().mapGrounds, area: UserData().stadiums, chosenID: .constant(nil))
    }
}


