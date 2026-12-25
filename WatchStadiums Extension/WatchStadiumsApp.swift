import SwiftUI

@main
struct WatchStadiumsApp: App {
    @State private var userData = UserData()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(userData)
        }
    }
}
