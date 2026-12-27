import SwiftUI
import SwiftData

@main
struct StadiumsApp: App {
    @State private var userData: UserData
    @State private var stadiumAlerts: StadiumAlerts
    private let repository: StadiumRepository
    private let visitSync: VisitSync
    /// Empty if the log can't be opened. Visited stadiums are still shown, as they're saved separately.
    @State private var visitLog: VisitLog?
    /// Empty if there's no log to sync.
    @State private var cloudLog: CloudKitLog?

    init() {
        let repository = StadiumRepository(source: CloudKitStadiums())
        self.repository = repository
        let userData = UserData(stadiums: repository.stadiums)
        _userData = State(initialValue: userData)
        // Here rather than when a screen appears, as the system can open the app in the background to deliver changes.
        visitSync = VisitSync(userData: userData)
        let visitLog = Self.makeVisitLog(userData: userData)
        _visitLog = State(initialValue: visitLog)
        // Here too, as changes from iCloud can arrive in the background.
        let cloudLog = visitLog.map { Self.makeCloudLog(log: $0, userData: userData) }
        _cloudLog = State(initialValue: cloudLog)
        Task { await cloudLog?.start() }
        _stadiumAlerts = State(initialValue: StadiumAlerts(stadiums: repository.stadiums))
    }

    var body: some Scene {
        WindowGroup {
            MainTabs()
                .environment(userData)
                .environment(stadiumAlerts)
                .environment(visitLog)
                .environment(cloudLog)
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
                    Task { await cloudLog?.start() }
                }
        }
    }

    private static func makeVisitLog(userData: UserData) -> VisitLog? {
        #if DEBUG
        // The UI tests replace the saved visits for one run, so they mustn't touch the real log.
        if UserDefaults.standard.bool(forKey: "usesTemporaryVisitLog") {
            return try? VisitLog(userData: userData,
                                 configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
        #endif
        return try? VisitLog(userData: userData)
    }

    private static func makeCloudLog(log: VisitLog, userData: UserData) -> CloudKitLog {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "usesTemporaryVisitLog") {
            // Forget the last test's answer. One given at launch still counts.
            UserDefaults.standard.removeObject(forKey: CloudKitLog.key)
            return CloudKitLog(sync: LogSync(log: log, userData: userData, state: LogSyncState()) { _ in }, isPretend: true)
        }
        #endif
        let file = URL.applicationSupportDirectory.appending(path: "VisitSync.json")
        // If this can't be read, everything is compared with iCloud again, which loses nothing.
        let state = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(LogSyncState.self, from: $0) }
        return CloudKitLog(sync: LogSync(log: log, userData: userData, state: state ?? LogSyncState()) { state in
            try? JSONEncoder().encode(state).write(to: file, options: .atomic)
        })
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
