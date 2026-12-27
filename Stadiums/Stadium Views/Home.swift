/* Home.swift, CH 2020*/

import SwiftUI
import CoreLocation
import MapKit
//standard imports
// stadiums by category.
struct CategoryHome: View {
    /// The screens opened from here, as values so that every link in the stack works the same way.
    private enum Screen: Hashable {
        case map, profile, allStadiums
    }

    @Environment(UserData.self) private var userData
    /// The screens open now. Adding a stadium opens it.
    @State private var path = NavigationPath()

    // sorts the stadiums into their categories
    var categories: [Stadium.Category: [Stadium]] {
        Dictionary(grouping: userData.stadiums, by: \.category)
    }
    // featured
    var featured: [Stadium] {
        userData.stadiums.filter { $0.isFeatured }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                // Featured Stadiums.
                if let stadium = featured.first {
                    FeaturedStadium(stadium: stadium) { path.append(stadium) }
                        .listRowInsets(EdgeInsets())
                }
                // sorts categories
                // In the same order as the full list and the profile.
                ForEach(Stadium.Category.allCases, id: \.self) { category in
                    if let stadiums = categories[category] {
                        CategoryRow(categoryName: category.rawValue, items: stadiums)
                    }
                }
                .listRowInsets(EdgeInsets())
                // gateway to the full list
                NavigationLink("See All", value: Screen.allStadiums)
            }
            .navigationTitle("Stadiums")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Screen.map) { Image(systemName: "map") }
                        .accessibilityLabel("Map")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Screen.profile) { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("User Profile")
                }
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .map: Country { path.append($0) }
                case .profile: ProfileHost()
                case .allStadiums: StadiumList()
                }
            }
            // Opens a stadium from any list, however deep.
            .navigationDestination(for: Stadium.self) { StadiumDetail(stadium: $0) }
            .navigationDestination(for: VisitLink.self) { VisitDetail(id: $0.id) }
        }
    }
}

/// A button rather than a link, as a list would add an arrow beside the photo.
struct FeaturedStadium: View {
    var stadium: Stadium
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            stadium.image(.large)
                .resizable()
                .scaledToFill()
                .frame(minWidth: 0, maxWidth: .infinity)
                .frame(height: 200)
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    Text(stadium.name)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.top, 30)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Keeps the name readable over any photo.
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                }
                // The parts of the photo that are cut off still take taps otherwise.
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Featured stadium: \(stadium.name)")
    }
}

struct CategoryHome_Previews: PreviewProvider {
    static var previews: some View {
        CategoryHome()
            .environment(UserData())
    }
}
