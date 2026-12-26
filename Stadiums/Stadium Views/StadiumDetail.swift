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

        @ViewBuilder private var visitButtons: some View {
            let isVisited = userData.isFavourite(stadium)
            Button { userData.toggleFavourite(stadium) } label: {
                Label(isVisited ? "Visited" : "Mark as visited", systemImage: isVisited ? "checkmark.circle.fill" : "checkmark.circle")
            }
            .buttonStyle(.bordered)
            .tint(.green)
            .accessibilityLabel(isVisited ? "Mark as not visited" : "Mark as visited")

            // A visited stadium can't be on the list, so there's nothing to offer.
            if !isVisited {
                let isWanted = userData.wantsToVisit(stadium)
                Button { userData.toggleWantToVisit(stadium) } label: {
                    Label("Want to visit", systemImage: isWanted ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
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
                    // stadium name as title
                    Text(stadium.name)
                        .font(.title)
                // Smaller HStack containing club name and county name, which are aligned and subheadlines.
                HStack (alignment: .top) {
                    Text(stadium.club)
                            .font(.subheadline)
                    Spacer()
                    Text(stadium.county)
                            .font(.subheadline)
                }
                // Side by side if there's room, otherwise one above the other.
                ViewThatFits(in: .horizontal) {
                    HStack { visitButtons }
                    VStack(alignment: .leading) { visitButtons }
                }
                .padding(.top, 4)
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
