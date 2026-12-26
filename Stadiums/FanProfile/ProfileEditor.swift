//
//  ProfileEditor.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
struct ProfileEditor: View {
    @Binding var profile: Profile
    @Binding var club: Club
    @Environment(UserData.self) private var userData

    /// Includes the saved club even if it has left the data, so opening the editor can't change it.
    private var clubs: [Club] {
        let clubs = Club.all(in: userData.stadiums)
        let saved = userData.favouriteClub
        return clubs.contains(saved) ? clubs : clubs + [saved]
    }

//    var dateRange: ClosedRange<Date> {
//        let min = Calendar.current.date(byAdding: .year, value: -1, to: profile.goalDate)!
//        let max = Calendar.current.date(byAdding: .year, value: 1, to: profile.goalDate)!
//        return min...max
//    }
    
    var body: some View {
        List {
            Text("Fav Club: \(club.name)")
            // now: somehow pass this to the other view
            HStack {
                Text("Username").bold()
                Divider()
                TextField("Username", text: $profile.fanname)
            }
            
            Toggle(isOn: $profile.notificationPreference) {
                Text("Enable Notifications")
            }
            VStack(alignment: .leading, spacing: 20) {
                Text("Favourite Club").bold()

                Picker("", selection: $club) {
                    ForEach(clubs) { club in
                        Text(club.name).tag(club)
                    }
                }
                .pickerStyle(WheelPickerStyle())
            }
            .padding(.top)
            
//            VStack(alignment: .leading, spacing: 20) {
//                Text("Goal Date").bold()
//                DatePicker(
//                    "Goal Date",
//                    selection: $profile.goalDate,
//                    in: dateRange,
//                    displayedComponents: .date)
//            }
            .padding(.top)
        }
    }
}
struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        ProfileEditor(profile: .constant(.default), club: .constant(.default)).environment(UserData())
    }
}

