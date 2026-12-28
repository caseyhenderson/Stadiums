/* Home.swift, CH 2020*/

import SwiftUI
import CoreLocation
import MapKit
//standard imports
// stadiums by category.
struct CategoryHome: View {
    /// The screens opened from here, as values so that every link in the stack works the same way.
    private enum Screen: Hashable {
        case allStadiums
    }

    @Environment(UserData.self) private var userData
    @Environment(AlertTaps.self) private var alertTaps: AlertTaps?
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
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .allStadiums: StadiumList()
                }
            }
            .opensStadiumsAndVisits()
        }
        // `initial` covers an alert that opened the app, as it's tapped before this appears.
        .onChange(of: alertTaps?.stadiumID, initial: true) { _, id in
            guard let id else { return }
            alertTaps?.stadiumID = nil
            guard let stadium = userData.stadiums.first(where: { $0.id == id }) else { return }
            path = NavigationPath([stadium])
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
