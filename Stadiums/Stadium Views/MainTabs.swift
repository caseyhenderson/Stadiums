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
    @Environment(UserData.self) private var userData
    @Environment(Achievements.self) private var achievements: Achievements?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    @State private var tab = Tab.stadiums
    @State private var isWelcoming = false
    @State private var profilePath = NavigationPath()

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
            NavigationStack(path: $profilePath) { ProfileHost() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .roomierText(userData.profile.hasRoomierText)
        .overlay(alignment: .bottom) { banner }
        // Otherwise the messages would all wait for someone to turn them back on.
        .onChange(of: achievements?.toCelebrate, initial: true) {
            if !userData.profile.celebrates { achievements?.finishCelebrating() }
        }
        .animation(.default, value: achievements?.toCelebrate)
        .sheet(isPresented: $isWelcoming) { WelcomeView(visitLog: visitLog).roomierText(userData.profile.hasRoomierText) }
        // Not when an alert opened the app, as that person has somewhere to go.
        .onAppear {
            if alertTaps?.stadiumID == nil, WelcomeView.isNeeded(for: userData, visits: visitLog?.visits.count ?? 0) { isWelcoming = true }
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

    /// Waits until the app is on the screen, as a visit can be logged from an alert or Siri.
    @ViewBuilder private var banner: some View {
        if userData.profile.celebrates, let achievements, !achievements.toCelebrate.isEmpty, scenePhase == .active {
            let badges = achievements.toCelebrate
            BadgeBanner(badges: badges) {
                tab = .profile
                profilePath.append(badges.count == 1 ? AchievementLink.badge(badges[0].id) : .all)
                achievements.finishCelebrating()
            } close: {
                achievements.finishCelebrating()
            }
            // Clear of the iPhone's tab bar.
            .padding(.bottom, 64)
            .transition(.opacity)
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
                        // Words, as the symbol alone was easy to miss.
                        NavigationLink("Plan a trip", value: AwayDayLink.choosePlace)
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
