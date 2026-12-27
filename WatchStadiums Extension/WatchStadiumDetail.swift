//
//  WatchStadiumDetail.swift
//  WatchStadiums Extension
//
//  Created by Casey Henderson on 31/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct WatchStadiumDetail: View {
    @Environment(UserData.self) var userData
    var stadium: Stadium
           
    var body: some View {
            ScrollView {
                VStack {
                    CircleImage(image: self.stadium.image(.medium).resizable())
                        .scaledToFit()
                    
                    Text(self.stadium.name)
                        .font(.headline)
                    
                    visitButtons

                    Divider()
                    
                    Text(self.stadium.county)
                        .font(.caption)
                        .bold()
                    
                    Text(self.stadium.club)
                        .font(.caption)
                    
                    Divider()
                    
                    WatchMapView(stadium: self.stadium)
                        .scaledToFit()
                        .padding()
                }
                .padding(16)
            }
            .navigationTitle(stadium.name)
        }

    @ViewBuilder private var visitButtons: some View {
        let isVisited = userData.isFavourite(stadium)
        Button { userData.toggleFavourite(stadium) } label: {
            Label(isVisited ? "Visited" : "Mark as visited", systemImage: isVisited ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .tint(.green)
        .accessibilityLabel(isVisited ? "Mark as not visited" : "Mark as visited")

        // A visited stadium can't be on the list, so there's nothing to offer.
        if !isVisited {
            let isWanted = userData.wantsToVisit(stadium)
            Button { userData.toggleWantToVisit(stadium) } label: {
                Label("Want to visit", systemImage: isWanted ? "bookmark.fill" : "bookmark")
            }
            .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
        }
    }
       
}

struct WatchStadiumDetail_Previews: PreviewProvider {
    static var previews: some View {
        let userData = UserData()
        return Group {
            WatchStadiumDetail(stadium: userData.stadiums[0]).environment(userData)
                .previewDevice("Apple Watch Series 4 - 44mm")
            
            WatchStadiumDetail(stadium: userData.stadiums[1]).environment(userData)
                .previewDevice("Apple Watch Series 2 - 38mm")
        }
    }
}
