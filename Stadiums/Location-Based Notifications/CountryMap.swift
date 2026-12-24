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


struct CountryMap: UIViewRepresentable {
    // all the necessary vars.
    var coordinate: CLLocationCoordinate2D // we're no longer hard coding
    @EnvironmentObject var userData: UserData
    var stadium: Stadium
    var stadiumIndex: Int {
        userData.stadiums.firstIndex(where: { $0.id == stadium.id })!
    }
    // setting the visible portion of the map to cover the UK (initial view, no zooming)
    public var latDelta = 15.0
    public var longDelta = 15.0
    
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.addAnnotations(Self.pins(for: stadiumData))
        return map
    }
    // Defines span and region for the map, centering it on the centre point of England.
    func updateUIView(_ uiView: MKMapView, context: Context) {
        let span = MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: longDelta)
        let region = MKCoordinateRegion(center:coordinate, span: span)
        uiView.setRegion(region, animated: true)
    }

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
        CountryMap(coordinate: stadiumData[0].locationCoordinate, stadium: stadiumData[0])
    }
}


