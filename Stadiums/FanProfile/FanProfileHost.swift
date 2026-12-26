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
    @Environment(UserData.self) var userData
    @State var draftProfile = Profile.default
    @State private var draftClub = Club.default
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                if self.mode?.wrappedValue == .active {
                    Button("Cancel") {
                        self.draftProfile = self.userData.profile
                        self.draftClub = self.userData.favouriteClub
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
                        self.draftClub = self.userData.favouriteClub
                    }
                    .onDisappear {
                        self.userData.setFavouriteClub(self.draftClub)
                        self.userData.profile = self.draftProfile
                    }
            }
        }
        .padding()
    }
}

struct ProfileHost_Previews: PreviewProvider {
    static var previews: some View {
        ProfileHost().environment(UserData()).environment(StadiumAlerts())
    }
}
