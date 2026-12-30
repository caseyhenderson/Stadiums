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
    @Binding var club: Club?
    @Environment(UserData.self) private var userData
    @Environment(StadiumAlerts.self) private var stadiumAlerts
    @State private var isChoosingHome = false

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

            if stadiumAlerts.isAvailable {
                Toggle(isOn: $profile.notificationPreference) {
                    Text("Enable Notifications")
                }
            }

            // Without Apple Intelligence there's nothing to choose.
            if VisitReader.appleIntelligence != nil {
                Toggle(isOn: $profile.usesAppleIntelligence) {
                    Text("Use Apple Intelligence")
                    Text("Fills in a visit from your description. When it's off, a simpler method is used, which misses more names. Both stay on this device.")
                }
            }

            Section {
                Picker("Grounds nearby", selection: $profile.awayDayMiles) {
                    ForEach(Profile.awayDayChoices, id: \.self) { Text("\($0) miles").tag($0) }
                }
            } footer: {
                Text("How far to look when you plan an away day.").foregroundStyle(Color.quiet)
            }

            Section {
                homeTown
            } footer: {
                Text("Your miles are counted from here. It stays on this device.").foregroundStyle(Color.quiet)
            }

            VStack(alignment: .leading, spacing: 20) {
                Text("Favourite Club").bold()

                Picker("Favourite Club", selection: $club) {
                    // Only until they choose. A picker needs a row for every value it can hold.
                    if !userData.hasChosenClub { Text("Not chosen").tag(Club?.none) }
                    ForEach(clubs) { club in
                        Text(club.name).tag(Club?.some(club))
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
            }
            .padding(.top)
        }
        .sheet(isPresented: $isChoosingHome) { HomeTownPicker(homeTown: $profile.homeTown) }
    }

    /// The club's ground, unless they've chosen somewhere else.
    @ViewBuilder private var homeTown: some View {
        let clubHome = club.flatMap { userData.clubHome($0) }
        Button { isChoosingHome = true } label: {
            LabeledContent("Home town", value: profile.homeTown?.name ?? clubHome?.name ?? "Not chosen")
        }
        .foregroundStyle(Color.primary)
        if profile.homeTown != nil {
            Button("Use my club's ground instead") { profile.homeTown = nil }
        }
    }
}

struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        ProfileEditor(profile: .constant(.default), club: .constant(nil)).environment(UserData()).environment(StadiumAlerts())
    }
}
