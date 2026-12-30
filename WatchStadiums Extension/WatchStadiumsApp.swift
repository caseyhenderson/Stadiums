import SwiftUI

@main
struct WatchStadiumsApp: App {
    @State private var userData: UserData
    @Environment(\.scenePhase) private var scenePhase
    private let repository: StadiumRepository
    private let visitSync: VisitSync
    private let widgetUpdater: WidgetUpdater

    init() {
        let repository = StadiumRepository(source: CloudKitStadiums())
        self.repository = repository
        let userData = UserData(stadiums: repository.stadiums)
        _userData = State(initialValue: userData)
        // Here rather than when a screen appears, as the system can open the app in the background to deliver changes.
        visitSync = VisitSync(userData: userData)
        widgetUpdater = WidgetUpdater(userData: userData)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(userData)
                .tint(.pitch)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { updateStadiums() }
                }
        }
        // The system opens the app in the background when the iPhone sends visits, and suspends it when this ends.
        .backgroundTask(.watchConnectivity) {
            await visitSync.finishReceiving()
            await widgetUpdater.saveNow()
        }
    }

    /// Swaps in newer stadiums, if there are any.
    private func updateStadiums() {
        Task {
            if await repository.update() { userData.setStadiums(repository.stadiums) }
            await repository.downloadPhotos()
        }
    }
}
