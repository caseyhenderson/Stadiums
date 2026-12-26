//
//  StadiumDetail.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The View that is displayed when a user selects a stadium. Map of the surrounding area at the top, circular image in the middle, credit as caption and stadium info towards the bottom. Wikipedia, visited and want to visit buttons there too.

import SwiftUI
import MapKit


struct StadiumDetail: View {
        @Environment(UserData.self) var userData
        var stadium: Stadium

        @Environment(\.dynamicTypeSize) private var textSize

        var body: some View {
            // Very large text doesn't fit on one screen, so scroll rather than cut off names or the photo's credit.
            if textSize.isAccessibilitySize {
                ScrollView { details(mapHeight: 300) }
                    .ignoresSafeArea(edges: .top)
            } else {
                details(mapHeight: nil)
            }
        }

        /// Without a height, the map fills whatever space is left.
        private func details(mapHeight: CGFloat?) -> some View {
        //contained in a vstack for layout purposes
            VStack {

                // mapview displaying local area.
 
                MapView(coordinate: stadium.locationCoordinate)
                    .edgesIgnoringSafeArea(.all)
                 // again change to .top if necessary still deciding
                 // also could set fixed height???????
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: mapHeight ?? 0, maxHeight: mapHeight ?? .infinity)
            // image of stadium, cropped to be a nice circle.
                CircleImage(image: stadium.image(.large))
                    .offset(y: -130)
                    .padding(.bottom, -130)
            //credit for image
                Text(stadium.credit)
                    .font(.caption)
            // another VStack, containing stadium name, club name, county, and visited and want to visit buttons.
                VStack(alignment: .leading) {
                    HStack {
                    // stadium name as title
                        Text(stadium.name)
                            .font(.title)
                    // button to mark as visited
        
                        Button(action: {
                            self.userData.toggleFavourite(self.stadium)
                            }) {
                                Image(systemName: userData.isFavourite(stadium) ? "checkmark.circle.fill" : "checkmark.circle")
                                .imageScale(.large)
                                .foregroundColor(.green)
                        }
                        .accessibility(label: Text(userData.isFavourite(stadium) ? "Mark as not visited" : "Mark as visited"))

                    // A visited stadium can't be on the list, so there's nothing to offer.
                        if !userData.isFavourite(stadium) {
                            Button(action: { userData.toggleWantToVisit(stadium) }) {
                                Image(systemName: userData.wantsToVisit(stadium) ? "bookmark.fill" : "bookmark")
                                    .imageScale(.large)
                            }
                            .accessibility(label: Text(userData.wantsToVisit(stadium) ? "Remove from Want to visit" : "Add to Want to visit"))
                        }
 
                }
                // Smaller HStack containing club name and county name, which are aligned and subheadlines.
                HStack (alignment: .top) {
                    Text(stadium.club)
                            .font(.subheadline)
                    Spacer()
                    Text(stadium.county)
                            .font(.subheadline)
                }
            }
            .padding()

            
            // separate HStack containing the wikipedia button.
                HStack (alignment: .center) {
                    if let link = URL(string: stadium.wikiLink) {
                        Link("View on Wikipedia", destination: link)
                        ShareLink(item: link) { Text("Share") }
                    }
            }


        }
}
}







//struct StadiumDetail_Previews: PreviewProvider {
//    static var previews: some View {
//        let userData = UserData()
//        return StadiumDetail(stadium: userData.stadiums[0], favs: favs[]).environment(userData)
//    }
//}

// array of favs
// then set defaults
