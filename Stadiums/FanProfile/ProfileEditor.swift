//
//  ProfileEditor.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

/// The part of Settings about the person: their name, club and home town.
struct ProfileEditor: View {
    @Binding var profile: Profile
    @Environment(UserData.self) private var userData
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isChoosingHome = false

    var body: some View {
        Section {
            // The name of a field sits above it with the largest text, so neither is cut short.
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                Text("Your name").accessibilityHidden(true)
                TextField("Your name", text: $profile.fanname, prompt: Text("Your name").foregroundStyle(Color.quiet),
                          axis: textSize.isAccessibilitySize ? .vertical : .horizontal)
                    .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
                    .textContentType(.name)
                    .submitLabel(.done)
            }
            NavigationLink(value: SettingsLink.club) {
                SettingRow("My club", value: userData.hasChosenClub ? userData.favouriteClub.name : "Not chosen")
            }
            Button { isChoosingHome = true } label: {
                SettingRow("Home town", value: profile.homeTown?.name ?? clubHome?.name ?? "Not chosen")
            }
            .foregroundStyle(Color.primary)
            // On the button, as a sheet on the section goes to every row and never opens.
            .sheet(isPresented: $isChoosingHome) { HomeTownPicker(homeTown: $profile.homeTown) }
            if profile.homeTown != nil {
                Button("Use my club's ground instead") { profile.homeTown = nil }
            }
        } header: {
            Text("You").foregroundStyle(Color.quiet)
        } footer: {
            Text("Distances are counted from your home town, or your club's ground if you haven't chosen one. It stays on this device.")
                .foregroundStyle(Color.quiet)
        }
    }

    private var clubHome: HomeTown? {
        userData.hasChosenClub ? userData.clubHome(userData.favouriteClub) : nil
    }
}

/// A name with its value beside it, or underneath when the text is too large. Darker than the system's own grey.
struct SettingRow: View {
    let name: String
    let value: String

    init(_ name: String, value: String) {
        self.name = name
        self.value = value
    }

    var body: some View {
        LabeledContent(name) { Text(value).foregroundStyle(Color.quiet) }
    }
}

/// Every club, with a search. Choosing one saves it straight away.
struct ClubPicker: View {
    @Environment(UserData.self) private var userData
    var title = "My club"
    /// Shown above the clubs, until someone searches.
    var introduction: String?
    @State private var searchText = ""

    /// Includes the saved club even if it has left the data.
    private var clubs: [Club] {
        let clubs = Club.all(in: userData.stadiums)
        let saved = userData.favouriteClub
        let all = clubs.contains(saved) ? clubs : clubs + [saved]
        return searchText.isEmpty ? all : all.filter { $0.name.localizedStandardContains(searchText) }
    }

    var body: some View {
        List {
            if let introduction, searchText.isEmpty { Section { Text(introduction) } }
            Section { ForEach(clubs, content: row) }
        }
        .overlay {
            if clubs.isEmpty { ContentUnavailableView.search(text: searchText) }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Club")
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ club: Club) -> some View {
        let isChosen = userData.hasChosenClub && club == userData.favouriteClub
        return Button { userData.setFavouriteClub(club) } label: {
            HStack {
                Text(club.name).foregroundStyle(Color.primary)
                Spacer()
                if isChosen { Image(systemName: "checkmark").fontWeight(.semibold).accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { Form { ProfileEditor(profile: .constant(.default)) } }.environment(UserData())
    }
}
