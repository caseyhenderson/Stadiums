//
//  FanProfile.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import Foundation

/// Where someone's trips start. Miles travelled are counted from here.
struct HomeTown: Codable, Equatable {
    var name: String
    var coordinates: Coordinates
}

struct Profile {
    var fanname: String
    var notificationPreference: Bool
    /// Only matters on a device that has it.
    var usesAppleIntelligence: Bool
    /// How far away a ground can be and still count as near, in miles.
    var awayDayMiles: Int
    /// Nil to use the favourite club's ground.
    var homeTown: HomeTown?
    static let awayDayChoices = [10, 25, 50, 75, 100, 150]
//    var badge: Badge
    
    static let `default` = Self(fanname: "Football fan")
    
    init(fanname: String, notificationPreference: Bool = false, usesAppleIntelligence: Bool = true, awayDayMiles: Int = 50,
         homeTown: HomeTown? = nil) {
        self.fanname = fanname
        self.notificationPreference = notificationPreference
        self.usesAppleIntelligence = usesAppleIntelligence
        self.awayDayMiles = awayDayMiles
        self.homeTown = homeTown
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
