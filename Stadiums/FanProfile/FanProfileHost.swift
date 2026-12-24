//
//  FanProfileHost.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//


import SwiftUI

struct ProfileHost: View {
    @Environment(\.editMode) var mode
    @EnvironmentObject var userData: UserData
    @State var draftProfile = Profile.default
    @State private var draftClub = FavouriteClubStorage().load()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                if self.mode?.wrappedValue == .active {
                    Button("Cancel") {
                        self.draftProfile = self.userData.profile
                        self.draftClub = FavouriteClubStorage().load()
                        self.mode?.animation().wrappedValue = .inactive
                    }
                }
                
                Spacer()
                
                EditButton()
            }
            
            if self.mode?.wrappedValue == .inactive {
                FanProfileSummary(profile: userData.profile)
            } else {
                ProfileEditor(profile: $draftProfile, club: $draftClub)
                    .onAppear {
                        self.draftProfile = self.userData.profile
                        self.draftClub = FavouriteClubStorage().load()
                    }
                    .onDisappear {
                        // Only save a change, so a club this version doesn't know isn't replaced by the default.
                        if self.draftClub != FavouriteClubStorage().load() { FavouriteClubStorage().save(self.draftClub) }
                        // Last, because this is what refreshes the summary.
                        self.userData.profile = self.draftProfile
                    }
            }
        }
        .padding()
    }
}

struct ProfileHost_Previews: PreviewProvider {
    static var previews: some View {
        ProfileHost().environmentObject(UserData()).environmentObject(StadiumAlerts())
    }
}
