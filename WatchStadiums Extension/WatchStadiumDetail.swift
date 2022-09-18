//
//  WatchStadiumDetail.swift
//  WatchStadiums Extension
//
//  Created by Casey Henderson on 31/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct WatchStadiumDetail: View {
    @EnvironmentObject var userData: UserData
    var stadium: Stadium
    var stadiumIndex: Int {
        userData.stadiums.firstIndex(where: { $0.id == stadium.id })!
    }
           
    var body: some View {
            ScrollView {
                VStack {
                    CircleImage(image: self.stadium.image.resizable())
                        .scaledToFit()
                    
                    Text(self.stadium.name)
                        .font(.headline)
                        .lineLimit(0)
                    
                     Button(action: {
                                 Helper.addRemoveFavourite(stadium: self.stadium)
                                 self.userData.stadiums[self.stadiumIndex].favourite.toggle()
                                 }) {
                                     Image(systemName: Helper.isFavourite(name: stadium.name) ? "star.fill" : "star")
                                     .foregroundColor(.yellow)
                            }
                    
  
                    
                    Divider()
                    
                    Text(self.stadium.county)
                        .font(.caption)
                        .bold()
                        .lineLimit(0)
                    
                    Text(self.stadium.club)
                        .font(.caption)
                    
                    Divider()
                    
                    WatchMapView(stadium: self.stadium)
                        .scaledToFit()
                        .padding()
                }
                .padding(16)
            }
            .navigationBarTitle("Stadiums")
        }
       
}

struct WatchStadiumDetail_Previews: PreviewProvider {
    static var previews: some View {
        let userData = UserData()
        return Group {
            WatchStadiumDetail(stadium: userData.stadiums[0]).environmentObject(userData)
                .previewDevice("Apple Watch Series 4 - 44mm")
            
            WatchStadiumDetail(stadium: userData.stadiums[1]).environmentObject(userData)
                .previewDevice("Apple Watch Series 2 - 38mm")
        }
    }
}
