import SwiftUI

@main
struct WatchStadiumsApp: App {
    @State private var userData: UserData
    private let repository: StadiumRepository

    init() {
        let repository = StadiumRepository()
        self.repository = repository
        _userData = State(initialValue: UserData(stadiums: repository.stadiums))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(userData)
        }
    }
}
