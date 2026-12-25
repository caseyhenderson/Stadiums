import SwiftUI
import MapKit

/// A still map of the area around a stadium. Tapping it opens Maps.
struct WatchMapView: View {
    var stadium: Stadium

    var body: some View {
        Button(action: openMaps) {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: stadium.locationCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))),
                interactionModes: [])
                // The map would keep the tap for itself, so put something clear on top for the button.
                .allowsHitTesting(false)
                .overlay { Color.clear.contentShape(Rectangle()) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(stadium.name) in Maps")
    }

    private func openMaps() {
        let place = MKMapItem(placemark: MKPlacemark(coordinate: stadium.locationCoordinate))
        place.name = stadium.name
        place.openInMaps()
    }
}

struct WatchMapView_Previews: PreviewProvider {
    static var previews: some View {
        WatchMapView(stadium: UserData().stadiums[0])
    }
}
