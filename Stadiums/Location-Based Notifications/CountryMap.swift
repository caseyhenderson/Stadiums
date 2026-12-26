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
    var coordinate = CLLocationCoordinate2D(latitude: 51.554861, longitude: -0.108831)
    // setting the visible portion of the map to cover the UK (initial view, no zooming)
    public var latDelta = 15.0
    public var longDelta = 15.0
    
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.addAnnotations(Self.pins(for: stadiums))
        let span = MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: longDelta)
        map.setRegion(MKCoordinateRegion(center: coordinate, span: span), animated: false)
        return map
    }

    // Nothing to update. Setting the region here would move the map back while someone is using it.
    func updateUIView(_ uiView: MKMapView, context: Context) {}

    /// One pin for each stadium. They're added once, when the map is made, so updates don't duplicate them.
    static func pins(for stadiums: [Stadium]) -> [MKPointAnnotation] {
        stadiums.map { stadium in
            let pin = MKPointAnnotation()
            pin.coordinate = stadium.locationCoordinate
            pin.title = stadium.name
            pin.subtitle = stadium.club
            return pin
        }
    }
    
}

struct CountryMap_Previews: PreviewProvider {
    static var previews: some View {
        CountryMap(stadiums: UserData().stadiums)
    }
}


