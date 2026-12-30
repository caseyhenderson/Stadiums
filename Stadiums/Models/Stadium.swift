//
//  Stadium.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
import CoreLocation
import MapKit
// creates the structure of Stadium and its many, many vars
struct Stadium: Hashable, Codable, Identifiable {
    var id: Int
    var name: String
    /// The photo supplied with the app. `StadiumPhotos` may have a newer one.
    var imageName: String
    /// Goes up when the photo changes.
    var photoVersion: Int
    var coordinates: Coordinates
    var county: String
    var city: String
    var club: String
    /// Never changes, even if the club is renamed or moves ground.
    var clubID: String
    var category: Category
    var isFeatured: Bool
    // this is default
    var wikiLink: String
    var credit: String
    /// The photo's original page.
    var sourceURL: String
    /// Nil if the photo doesn't need a licence, such as one in the public domain.
    var licenceURL: String?
   // a more complicated var, containing lat and long of stadiums
    var locationCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: coordinates.latitude,
            longitude: coordinates.longitude)
    }
    // nice big enum for category, containing all the cases. Featured almost treated as its own league here.
    public enum Category: String, CaseIterable, Codable, Hashable {
//        case featured = "Featured"
        case international = "International"
        case premierleague = "Premier League"
        case championship = "EFL Championship"
        case leagueone = "EFL League One"
        case leaguetwo = "EFL League Two"

    }
}

extension Stadium {
    /// Whether every word is somewhere in the name, club, city or county. Ignores capitals, accents and punctuation,
    /// so "st andrews" finds St Andrew's.
    func matches(_ search: String) -> Bool {
        func simplified(_ text: String) -> String {
            text.filter { !$0.isPunctuation }
        }
        let text = simplified([name, club, city, county].joined(separator: " "))
        return search.split(whereSeparator: \.isWhitespace)
            .map { simplified(String($0)) }
            .allSatisfy { $0.isEmpty || text.localizedStandardContains($0) }
    }
}

struct Coordinates: Hashable, Codable {
    var latitude: Double
    var longitude: Double
}

// helps to handle the appropriate images for stadium.
extension Stadium {
    @MainActor func image(_ size: PhotoSize) -> Image {
        ImageStore.shared.image(at: StadiumPhotos.shared.file(for: self, size: size), size: size, label: "Photo of \(name)")
    }
}

// needed later, particularly for wikiLink
extension URL {
    init(staticString string:StaticString) {
        guard let url = URL(string: "\(string)") else {
            preconditionFailure("Invalid static URL string: \(string)")
            }
        self = url
    }
        
}
//list of favs
//then defaults.bool forKey favs
