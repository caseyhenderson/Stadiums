//
//  FanProfileSummary.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI


struct FanProfileSummary: View {
//    @State var favs = [Helper.getFavourites()]
    @State var numberOfFavs = Helper.getNumberFavs()
    @EnvironmentObject var userData: UserData
    @ObservedObject var settingsStore: SettingsStore = SettingsStore()
    @State var clubFav: [Club] = [.arsenal, .doncaster, .burton, .oxford, .portsmouth]
    var profile: Profile
//    static let goalFormat: DateFormatter = {
//        let formatter = DateFormatter()
//        formatter.dateStyle = .long
//        formatter.timeStyle = .none
//        return formatter
//    }()

    var body: some View {
        
        List {
            Text(profile.fanname)
                .bold()
                .font(.title)
            
            Text("Notifications: \(self.profile.notificationPreference ? "On": "Off" )")
            Text("Favourite club: \(settingsStore.clubFav.rawValue)")
            
            
//            Text("Goal Date: \(self.profile.goalDate, formatter: Self.goalFormat)")
//
            VStack(alignment: .leading) {
                Text("Stadium Progress")
                    .font(.headline)
                ScrollView {
                    HStack {
                        viewEvaluator()
                    }
                .frame(height: 140)
                }
//
//            VStack(alignment: .leading) {
//                Text("Recent Hikes")
//                    .font(.headline)
//
//                HikeView(hike: hikeData[0])
//            }
        }
    }
    }
    func viewEvaluator() -> AnyView {
        switch numberOfFavs {
        case 0: return AnyView(StadBadge(name: "Getting started!"))
        case 1...9: return AnyView(StadBadge(name: "The Journey Begins (1+ Stadiums)"))
        case 10...19: return AnyView(StadBadge(name: "Home and Away (10+ Stadiums)"))
        case 20...29: return AnyView(StadBadge(name: "Twenty's Plenty! (20+ Stadiums)"))
        case 30...39: return AnyView(StadBadge(name: "Groundhopper (30+ Stadiums)!"))
        case 40...49: return AnyView(StadBadge(name: "Seasoned Away Fan (40+ Stadiums)"))
        case 50...59: return AnyView(StadBadge(name: "This is Why We Follow (50+ Stadiums)"))
        case 60...69: return AnyView(StadBadge(name: "Up and Down the Land (60+ Stadiums)"))
        case 70...79: return AnyView(StadBadge(name: "Let's All Have a Disco (70+ Stadiums)"))
        case 80...89: return AnyView(StadBadge(name: "By Far The Greatest Team (The Stadiums App has Ever Seen?) (80+ Stadiums!)"))
        case 90...91: return AnyView(StadBadge(name: "Everywhere We Go! (90+ Stadiums!)"))
        case 92: return AnyView(StadBadge(name: "Champion! All Stadiums complete!"))
        default: return AnyView(StadBadge(name: "Achievement in progress."))
        }
    }
}

struct ProfileSummary_Previews: PreviewProvider {
    static var previews: some View {
        FanProfileSummary(profile: Profile.default)
    }
}


// LOGIC: displaying different UI elements (badges) depending on the number of favourites
// need to access favourites as it is at the time
// if favs >= 10: ten badges
// if favs >= 20 ten, 20
//etc..
// check favourites numbers.

// helper? new method to get number? iterate through list of stads, number of favs
// notes for improvement: this badge and this badge and this badge .....
// more than 1
// return multiple views? is it possible? is it necessary?
