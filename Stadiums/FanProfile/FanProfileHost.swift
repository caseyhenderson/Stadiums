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

    var body: some View {
        FanProfileSummary(profile: userData.profile)
            .navigationDestination(for: AchievementLink.self) { link in
                switch link {
                case .all: AchievementsView()
                case .badge(let id): AchievementDetail(id: id)
                }
            }
            .navigationDestination(for: SettingsLink.self) { link in
                switch link {
                case .settings: SettingsView()
                case .club: ClubPicker()
                case .about: AboutView()
                case .privacy: PrivacyView()
                case .credits: CreditsView()
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: SettingsLink.settings) { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
    }
}

struct ProfileHost_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { ProfileHost() }.environment(UserData()).environment(StadiumAlerts())
    }
}
