/*
See LICENSE folder for this sample’s licensing information.

Abstract:
A view that hosts a WatchKit map interface.
*/

import SwiftUI

struct WatchMapView: WKInterfaceObjectRepresentable {
    var stadium: Stadium
    
    func makeWKInterfaceObject(context: WKInterfaceObjectRepresentableContext<WatchMapView>) -> WKInterfaceMap {
        return WKInterfaceMap()
    }
    
    func updateWKInterfaceObject(_ map: WKInterfaceMap, context: WKInterfaceObjectRepresentableContext<WatchMapView>) {
        
        let span = MKCoordinateSpan(latitudeDelta: 0.02,
            longitudeDelta: 0.02)
        
        let region = MKCoordinateRegion(
            center: stadium.locationCoordinate,
            span: span)
        
        map.setRegion(region)
    }
}

struct WatchMapView_Previews: PreviewProvider {
    static var previews: some View {
        WatchMapView(stadium: UserData().stadiums[0])
    }
}
