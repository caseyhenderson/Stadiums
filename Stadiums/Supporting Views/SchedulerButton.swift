//
//  SchedulerButton.swift
//  Stadiums
//
//  Created by Casey Henderson on 17/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

//import SwiftUI
//import UserNotifications
//import Combine
//import UIKit
//
//struct SchedulerButton: View {
//    @State var stadium: Stadium
//
//    let locationNotificationScheduler = LocationNotificationScheduler()
//    var notificationInfo =                LocationNotificationInfo(notificationId: stadium.name, locationId: stadium.county, radius: 500.0, latitude: stadium.locationCoordinate.latitude, longitude: stadium.locationCoordinate.longitude, title: stadium.name, body: stadium.club, data: ["location": "Location"])
//    var body: some View {
//
//        VStack {
//
//            Button(action: { self.locationNotificationScheduler.requestNotification(with: notificationInfo) }) {
//                   Text("Schedule Notification")
//               }
//        }
//    }
//}
//


// doing things in the wrong place
// set the function up to be used with a Stadium object with all the items

// need to define locationInfo with the stadium attributes, and pass it to the pre-exisitng function to schedule notification.
