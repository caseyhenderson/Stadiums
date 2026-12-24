//
//  FanProfile.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import Foundation
struct Profile {
    var fanname: String
    var notificationPreference: Bool
//    var badge: Badge
    
    static let `default` = Self(fanname: "Football fan")
    
    init(fanname: String, notificationPreference: Bool = false) {
        self.fanname = fanname
        self.notificationPreference = notificationPreference
//        self.badge = badge
    }
    
//    enum Badge: String, CaseIterable {
//        case arsenal = "Arsenal"
//        case doncaster = "Doncaster"
//        case burton = "Burton"
//        case oxford = "Oxford"
//        case portsmouth = "Portsmouth"
//        // either clubs or leagues idk
//        //  alos badges for multiple stad visits
//
//    }
}
