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
    @State private var isShowingDetailsWarning = false
           
    var body: some View {
            // The buttons come first, so they're on the screen without scrolling.
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(stadium.name)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(Club.shortName(stadium.club))
                        .font(.caption)
                        .foregroundStyle(Color.quiet)

                    visitButtons

                    stadium.image(.medium)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 12))
                    Text(stadium.county)
                        .font(.caption)
                    WatchMapView(stadium: stadium)
                        .scaledToFit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Long names wrap instead of ending in dots.
                .fixedSize(horizontal: false, vertical: true)
            }
        }

    @ViewBuilder private var visitButtons: some View {
        let isVisited = userData.isFavourite(stadium)
        Button {
            // The iPhone would put it straight back, so say so instead.
            if isVisited && userData.detailedIDs.contains(stadium.id) {
                isShowingDetailsWarning = true
            } else {
                userData.toggleFavourite(stadium)
            }
        } label: {
            Label(isVisited ? "Visited" : "Mark as visited", systemImage: isVisited ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .tint(.pitch)
        .accessibilityLabel(isVisited ? "Mark as not visited" : "Mark as visited")
        .alert("This visit has details", isPresented: $isShowingDetailsWarning) {
            Button("OK") {}
        } message: {
            Text("Delete it in Stadiums on your iPhone.")
        }

        let isWanted = userData.wantsToVisit(stadium)
        Button { userData.toggleWantToVisit(stadium) } label: {
            Label("Want to visit", systemImage: isWanted ? "bookmark.fill" : "bookmark")
        }
        .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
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
