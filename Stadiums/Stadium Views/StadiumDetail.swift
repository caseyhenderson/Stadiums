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
        /// Empty if the log can't be opened.
        @Environment(VisitLog.self) private var visitLog: VisitLog?
        var stadium: Stadium

        @Environment(\.dynamicTypeSize) private var textSize
        /// Compact when an iPhone is on its side.
        @Environment(\.verticalSizeClass) private var height

        var body: some View {
            // Very large text, or an iPhone on its side, doesn't fit on one screen. So scroll rather than cut anything off.
            if textSize.isAccessibilitySize || height == .compact {
                // A shorter map on its side, so the stadium's name shows without scrolling.
                ScrollView { details(mapHeight: height == .compact ? 160 : 300) }
                    .ignoresSafeArea(edges: .top)
            } else {
                details(mapHeight: nil)
            }
        }

        @ViewBuilder private var visitButtons: some View {
            let isVisited = userData.isFavourite(stadium)
            Button(action: toggleVisited) {
                Label {
                    // Green words on pale green are too faint to read.
                    Text(isVisited ? "Visited" : "Mark as visited").foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: isVisited ? "checkmark.circle.fill" : "checkmark.circle")
                }
            }
            .buttonStyle(.bordered)
            .tint(.green)
            .accessibilityLabel(isVisited ? "Mark as not visited" : "Mark as visited")

            let isWanted = userData.wantsToVisit(stadium)
            Button { userData.toggleWantToVisit(stadium) } label: {
                Label {
                    Text("Want to visit").foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: isWanted ? "bookmark.fill" : "bookmark")
                }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
        }

        private func toggleVisited() {
            guard let visitLog else { return userData.toggleFavourite(stadium) }
            if userData.isFavourite(stadium) {
                visitLog.deleteAll(stadiumID: stadium.id)
            } else {
                visitLog.markVisited(stadiumID: stadium.id)
            }
        }

        @ViewBuilder private func links(to article: URL) -> some View {
            Link("View on Wikipedia", destination: article)
            ShareLink(item: article) { Text("Share") }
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
                        .accessibilityAddTraits(.isHeader)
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
                if let link = URL(string: stadium.wikiLink) {
                    ViewThatFits(in: .horizontal) {
                        HStack { links(to: link) }
                        VStack { links(to: link) }
                    }
                    // Easier to tap than plain words, and blue on grey is too faint to read.
                    .buttonStyle(.bordered)
                    .tint(.primary)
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
