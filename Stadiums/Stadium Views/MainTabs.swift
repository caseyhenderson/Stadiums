import SwiftUI

/// The first screen. Each tab keeps its own place, so switching tabs doesn't lose it.
struct MainTabs: View {
    var body: some View {
        TabView {
            CategoryHome()
                .tabItem { Label("Stadiums", systemImage: "sportscourt") }
            MapTab()
                .tabItem { Label("Map", systemImage: "map") }
            Journal()
                .tabItem { Label("Journal", systemImage: "book") }
            NavigationStack { ProfileHost() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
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
                .opensStadiumsAndVisits()
        }
    }
}

extension View {
    /// Lets any link in a `NavigationStack` open a stadium or a visit, however deep. Use once, on its first screen.
    func opensStadiumsAndVisits() -> some View {
        navigationDestination(for: Stadium.self) { StadiumDetail(stadium: $0) }
            .navigationDestination(for: VisitLink.self) { VisitDetail(id: $0.id) }
    }
}

struct MainTabs_Previews: PreviewProvider {
    static var previews: some View {
        MainTabs().environment(UserData()).environment(StadiumAlerts())
    }
}
