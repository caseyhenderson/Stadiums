//
//  StadiumDetail.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The View that is displayed when a user selects a stadium. Map of the surrounding area at the top, circular image in the middle, credit as caption and stadium info towards the bottom. Wikipedia and favourite/visited button there too.

import SwiftUI
import MapKit
import UserNotifications
import UIKit


struct StadiumDetail: View {
        @EnvironmentObject var userData: UserData
        @State var alertVisible = false
        @State var stadium: Stadium
        @State private var isShareViewPresented: Bool = false

//        let locationNotificationScheduler = LocationNotificationScheduler()
//        var notificationInfo =                LocationNotificationInfo(notificationId: stadium.name, locationId: stadium.county, radius: 500.0, latitude: stadium.locationCoordinate.latitude, longitude: stadium.locationCoordinate.longitude, title: stadium.name, body: stadium.club, data: ["location": "Location"])
        // schedule notification when near the stadium, using the example of a button
        var body: some View {
  
        //contained in a vstack for layout purposes
            VStack {

                // mapview displaying local area.
 
                MapView(coordinate: stadium.locationCoordinate)
                    .edgesIgnoringSafeArea(.all)
                 // again change to .top if necessary still deciding
                 // also could set fixed height???????
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            // image of stadium, cropped to be a nice circle.
                CircleImage(image: stadium.image)
                    .offset(y: -130)
                    .padding(.bottom, -130)
            //credit for image
                Text(stadium.credit)
                    .font(.caption)
            // another VStack, containing stadium name, club name, county, and fav/visited button.
                VStack(alignment: .leading) {
                    HStack {
                    // stadium name as title
                        Text(stadium.name)
                            .font(.title)
                    // button to add favourite
        
                        Button(action: {
                            self.userData.toggleFavourite(self.stadium)
                            }) {
                                Image(systemName: userData.isFavourite(stadium) ? "star.fill" : "star")
                                .foregroundColor(.yellow)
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
            // Handles button and URL link.

                    Button("View on Wikipedia", action: { guard let link = URL(string: self.stadium.wikiLink), UIApplication.shared.canOpenURL(link) else {
                    return
                        }
                // opens relevant wiki entry for stadium.
                        UIApplication.shared.open(link, options: [:],
                                          completionHandler: nil)
                
                    })
                    Button("Share") {
                        self.isShareViewPresented = true
                    }
                    .sheet(isPresented: $isShareViewPresented, onDismiss: {
                        print("Dismiss")
                    }, content: {
                        ActivityViewController(shareItems: [NSURL(string: self.stadium.wikiLink)!] as [Any], appActivities: nil) })
//                    Button("Schedule", action: { locationNotificationScheduler.requestNotification(with: notificationInfo)})
//                                
//                }

            }


        }
}
}







//struct StadiumDetail_Previews: PreviewProvider {
//    static var previews: some View {
//        let userData = UserData()
//        return StadiumDetail(stadium: userData.stadiums[0], favs: favs[]).environmentObject(userData)
//    }
//}

// array of favs
// then set defaults
