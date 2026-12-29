import SwiftUI

/// The stadium whose alert was tapped, until its screen is opened.
@MainActor @Observable
final class AlertTaps {
    var stadiumID: Int?
}

/// The first screen. Each tab keeps its own place, so switching tabs doesn't lose it.
struct MainTabs: View {
    private enum Tab {
        case stadiums, map, journal, profile
    }

    @Environment(AlertTaps.self) private var alertTaps: AlertTaps?
    @State private var tab = Tab.stadiums

    var body: some View {
        TabView(selection: $tab) {
            CategoryHome()
                .tabItem { Label("Stadiums", systemImage: "sportscourt") }
                .tag(Tab.stadiums)
            MapTab()
                .tabItem { Label("Map", systemImage: "map") }
                .tag(Tab.map)
            Journal()
                .tabItem { Label("Journal", systemImage: "book") }
                .tag(Tab.journal)
            NavigationStack { ProfileHost() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        // `CategoryHome` opens the stadium.
        .onChange(of: alertTaps?.stadiumID, initial: true) { _, id in
            if id != nil { tab = .stadiums }
        }
        // From a widget.
        .onOpenURL { url in
            switch url.host() {
            case "progress": tab = .profile
            case "journal": tab = .journal
            default: break
            }
        }
    }
}

private struct MapTab: View {
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            Country { path.append($0) }
                .navigationTitle("Map")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink(value: AwayDayLink.choosePlace) { Image(systemName: "signpost.right.and.left") }
                            .accessibilityLabel("Plan an away day")
                    }
                }
                .opensStadiumsAndVisits()
        }
    }
}

extension View {
    /// Lets any link in a `NavigationStack` open a stadium, a visit or the away-day planner, however deep. Use once, on its first screen.
    func opensStadiumsAndVisits() -> some View {
        navigationDestination(for: Stadium.self) { StadiumDetail(stadium: $0) }
            .navigationDestination(for: VisitLink.self) { VisitDetail(id: $0.id) }
            .navigationDestination(for: AwayDayLink.self) { link in
                switch link {
                case .choosePlace: ChoosePlaceView()
                case .near(let place): NearbyGroundsView(start: place)
                }
            }
    }
}

struct MainTabs_Previews: PreviewProvider {
    static var previews: some View {
        MainTabs().environment(UserData()).environment(StadiumAlerts())
    }
}
