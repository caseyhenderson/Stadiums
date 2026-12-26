import SwiftUI

@main
struct WatchStadiumsApp: App {
    @State private var userData: UserData
    @Environment(\.scenePhase) private var scenePhase
    private let repository: StadiumRepository

    init() {
        let repository = StadiumRepository(source: CloudKitStadiums())
        self.repository = repository
        _userData = State(initialValue: UserData(stadiums: repository.stadiums))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(userData)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { updateStadiums() }
                }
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
