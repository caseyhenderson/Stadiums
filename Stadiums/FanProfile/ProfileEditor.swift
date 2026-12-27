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

    var body: some View {
        List {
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

                Picker("Favourite Club", selection: $club) {
                    ForEach(clubs) { club in
                        Text(club.name).tag(club)
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
            }
            .padding(.top)
        }
    }
}

struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        ProfileEditor(profile: .constant(.default), club: .constant(.default)).environment(UserData())
    }
}
