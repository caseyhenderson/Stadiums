//
//  FanProfileHost.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//


import SwiftUI

struct ProfileHost: View {
    @Environment(UserData.self) private var userData
    @State private var isEditing = false
    @State private var draftProfile = Profile.default
    /// Nil until someone has chosen one.
    @State private var draftClub: Club?

    var body: some View {
        Group {
            if isEditing {
                ProfileEditor(profile: $draftProfile, club: $draftClub)
            } else {
                FanProfileSummary(profile: userData.profile)
            }
        }
        .navigationDestination(for: AchievementLink.self) { link in
            switch link {
            case .all: AchievementsView()
            case .badge(let id): AchievementDetail(id: id)
            }
        }
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        // Cancel takes the place of the back button, so leaving always means choosing whether to save.
        .navigationBarBackButtonHidden(isEditing)
        .toolbar {
            if isEditing {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isEditing = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit", action: edit)
                }
            }
        }
    }

    private func edit() {
        draftProfile = userData.profile
        draftClub = userData.hasChosenClub ? userData.favouriteClub : nil
        isEditing = true
    }

    private func save() {
        if let draftClub { userData.setFavouriteClub(draftClub) }
        userData.profile = draftProfile
        isEditing = false
    }
}

struct ProfileHost_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { ProfileHost() }.environment(UserData()).environment(StadiumAlerts())
    }
}
