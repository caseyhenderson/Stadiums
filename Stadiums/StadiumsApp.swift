import SwiftUI

@main
struct StadiumsApp: App {
    @State private var userData: UserData
    @State private var stadiumAlerts: StadiumAlerts
    private let repository: StadiumRepository
    private let visitSync: VisitSync
    /// Empty if the log can't be opened. Visited stadiums are still shown, as they're saved separately.
    private let visitLog: VisitLog?

    init() {
        let repository = StadiumRepository(source: CloudKitStadiums())
        self.repository = repository
        let userData = UserData(stadiums: repository.stadiums)
        _userData = State(initialValue: userData)
        // Here rather than when a screen appears, as the system can open the app in the background to deliver changes.
        visitSync = VisitSync(userData: userData)
        visitLog = try? VisitLog()
        // If this fails, nothing is lost and it's tried again next time.
        try? visitLog?.addMissingVisits(for: userData.favouriteIDs)
        _stadiumAlerts = State(initialValue: StadiumAlerts(stadiums: repository.stadiums))
    }

    var body: some Scene {
        WindowGroup {
            CategoryHome()
                .environment(userData)
                .environment(stadiumAlerts)
                .onAppear {
                    startAlerts()
                    updateStadiums()
                }
                .onChange(of: userData.wantToVisitIDs) {
                    stadiumAlerts.setWantToVisit(userData.wantToVisit)
                }
                .onChange(of: userData.profile.notificationPreference) { _, isOn in
                    stadiumAlerts.setEnabled(isOn)
                }
                // The user may have travelled, or changed permissions in Settings, since the app was last open.
                .onReceive(NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification)) { _ in
                    stadiumAlerts.refresh()
                    updateStadiums()
                }
        }
    }

    /// Swaps in newer stadiums, if there are any.
    private func updateStadiums() {
        Task {
            if await repository.update() {
                userData.setStadiums(repository.stadiums)
                stadiumAlerts.setStadiums(userData.stadiums, wantToVisit: userData.wantToVisit)
            }
            await repository.downloadPhotos()
        }
    }

    /// Passes on the saved list and choice. The list comes first, so it's ready when alerts are turned on.
    private func startAlerts() {
        stadiumAlerts.onRefused = { [userData] in userData.profile.notificationPreference = false }
        stadiumAlerts.setWantToVisit(userData.wantToVisit)
        stadiumAlerts.setEnabled(userData.profile.notificationPreference)
    }
}
