import SwiftUI

@main
struct StadiumsApp: App {
    @StateObject private var userData = UserData()
    @StateObject private var stadiumAlerts = StadiumAlerts()

    var body: some Scene {
        WindowGroup {
            CategoryHome()
                .environmentObject(userData)
                .environmentObject(stadiumAlerts)
                .onAppear(perform: startAlerts)
                .onChange(of: userData.wantToVisitIDs) {
                    stadiumAlerts.setWantToVisit(userData.wantToVisit)
                }
                .onChange(of: userData.profile.notificationPreference) { _, isOn in
                    stadiumAlerts.setEnabled(isOn)
                }
                // The user may have travelled, or changed permissions in Settings, since the app was last open.
                .onReceive(NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification)) { _ in
                    stadiumAlerts.refresh()
                }
        }
    }

    /// Passes on the saved list and choice. The list comes first, so it's ready when alerts are turned on.
    private func startAlerts() {
        stadiumAlerts.onRefused = { [userData] in userData.profile.notificationPreference = false }
        stadiumAlerts.setWantToVisit(userData.wantToVisit)
        stadiumAlerts.setEnabled(userData.profile.notificationPreference)
    }
}
