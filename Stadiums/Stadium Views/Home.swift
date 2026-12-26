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

    // sorts the stadiums into their categories
    var categories: [String: [Stadium]] {
        Dictionary(
            grouping: userData.stadiums,
            by: { $0.category.rawValue }
        )
    }
    // featured
    var featured: [Stadium] {
        userData.stadiums.filter { $0.isFeatured }
    }

    var body: some View {
        NavigationStack {
            List {
                // Featured Stadiums.
                FeaturedStadiums(stadiums: featured)
                    .scaledToFill()
                    .frame(height: 200)
                    .clipped()
                    .listRowInsets(EdgeInsets())
                // sorts categories
                ForEach(categories.keys.sorted(), id: \.self) { key in
                    CategoryRow(categoryName: key, items: self.categories[key] ?? [])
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
                case .map: Country()
                case .profile: ProfileHost()
                case .allStadiums: StadiumList()
                }
            }
            // Opens a stadium from any list, however deep.
            .navigationDestination(for: Stadium.self) { StadiumDetail(stadium: $0) }
        }
    }
}

struct FeaturedStadiums: View {
    var stadiums: [Stadium]
    var body: some View {
        stadiums.first?.image(.large).resizable()
    }
}

struct CategoryHome_Previews: PreviewProvider {
    static var previews: some View {
        CategoryHome()
            .environment(UserData())
    }
}
