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


/// This wraps UIKit's map because SwiftUI's draws every pin at once, piled on top of each other. This one hides
/// overlapping pins until there's room.
struct CountryMap: UIViewRepresentable {
    var stadiums: [Stadium]
    /// Called when someone taps the button on a pin's label.
    var open: (Stadium) -> Void = { _ in }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.addAnnotations(Self.pins(for: stadiums))
        if let region = Self.region(for: stadiums) { map.setRegion(region, animated: false) }
        return map
    }

    /// The map stays open in its tab, so it has to follow a newly downloaded set of stadiums.
    /// Setting the region here would move the map back while someone is using it.
    func updateUIView(_ map: MKMapView, context: Context) {
        let pins = map.annotations.compactMap { $0 as? StadiumPin }
        guard Set(pins.map(\.stadium)) != Set(stadiums) else { return }
        map.removeAnnotations(pins)
        map.addAnnotations(Self.pins(for: stadiums))
    }

    func makeCoordinator() -> Coordinator { Coordinator(open: open) }

    /// One pin for each stadium. They're replaced only when the stadiums change.
    static func pins(for stadiums: [Stadium]) -> [StadiumPin] {
        stadiums.map(StadiumPin.init)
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

        init(open: @escaping (Stadium) -> Void) { self.open = open }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let pin = annotation as? StadiumPin else { return nil }
            let view = mapView.dequeueReusableAnnotationView(
                withIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier, for: annotation)
            view.canShowCallout = true
            let button = UIButton(type: .detailDisclosure)
            button.accessibilityLabel = "Open \(pin.stadium.name)"
            view.rightCalloutAccessoryView = button
            return view
        }

        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
            guard let pin = view.annotation as? StadiumPin else { return }
            open(pin.stadium)
        }
    }
}

final class StadiumPin: MKPointAnnotation {
    let stadium: Stadium

    init(_ stadium: Stadium) {
        self.stadium = stadium
        super.init()
        coordinate = stadium.locationCoordinate
        title = stadium.name
        subtitle = stadium.club
    }
}

struct CountryMap_Previews: PreviewProvider {
    static var previews: some View {
        CountryMap(stadiums: UserData().stadiums)
    }
}


