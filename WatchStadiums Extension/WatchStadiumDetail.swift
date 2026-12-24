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
           
    var body: some View {
            ScrollView {
                VStack {
                    CircleImage(image: self.stadium.image.resizable())
                        .scaledToFit()
                    
                    Text(self.stadium.name)
                        .font(.headline)
                    
                     Button(action: {
                                 self.userData.toggleFavourite(self.stadium)
                                 }) {
                                     Image(systemName: userData.isFavourite(stadium) ? "checkmark.circle.fill" : "checkmark.circle")
                                     .foregroundColor(.green)
                            }
                            .accessibility(label: Text(userData.isFavourite(stadium) ? "Mark as not visited" : "Mark as visited"))
                    
  
                    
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
