import AppIntents
import SwiftUI
import SwiftData

@main
struct StadiumsApp: App {
    @State private var userData: UserData
    @State private var stadiumAlerts: StadiumAlerts
    private let repository: StadiumRepository
    private let visitSync: VisitSync
    private let widgetUpdater: WidgetUpdater
    /// Empty if the log can't be opened. Visited stadiums are still shown, as they're saved separately.
    @State private var visitLog: VisitLog?
    /// Empty if there's no log to sync.
    @State private var cloudLog: CloudKitLog?
    @State private var alertTaps: AlertTaps
    /// Empty if there's no log, as badges come from its visits.
    @State private var achievements: Achievements?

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
        _achievements = State(initialValue: visitLog.map {
            Achievements(userData: userData, log: $0, defaults: Self.usesTemporaryVisitLog ? nil : .standard)
        })

        // After the log, which can change what's marked as visited.
        widgetUpdater = WidgetUpdater(userData: userData) { visitLog?.memories(in: userData.stadiums) ?? [] }

        // Also here because the system opens the app in the background when a button on an alert is pressed.
        let checkIn = CheckIn(userData: userData, log: visitLog)
        // For `LogVisitIntent`, which the system creates itself.
        AppDependencyManager.shared.add(dependency: userData)
        AppDependencyManager.shared.add(dependency: checkIn)
        let alertTaps = AlertTaps()
        _alertTaps = State(initialValue: alertTaps)
        let scheduler = SystemAlertScheduler()
        scheduler.onAction = { action in
            if case .open(let stadiumID) = action { alertTaps.stadiumID = stadiumID }
            return checkIn.answer(action)
        }
        _stadiumAlerts = State(initialValue: StadiumAlerts(stadiums: repository.stadiums, scheduler: scheduler))
    }

    var body: some Scene {
        WindowGroup {
            MainTabs()
                .environment(userData)
                .environment(stadiumAlerts)
                .environment(visitLog)
                .environment(cloudLog)
                .environment(alertTaps)
                .environment(achievements)
                .tint(.pitch)
                .onAppear {
                    startAlerts()
                    updateStadiums()
                    // Tells Siri the stadium names it can listen for.
                    StadiumsShortcuts.updateAppShortcutParameters()
                }
                .onChange(of: userData.wantToVisitIDs) {
                    stadiumAlerts.setWantToVisit(userData.wantToVisit)
                }
                .onChange(of: userData.profile.notificationPreference) { _, isOn in
                    stadiumAlerts.setEnabled(isOn)
                }
                // The user may have travelled, or changed permissions in Settings, since the app was last open.
                .modifier(Refresher(staysOpen: ProcessInfo.isOnMac) {
                    stadiumAlerts.refresh()
                    updateStadiums()
                    Task { await cloudLog?.start() }
                })
        }
    }

    /// The UI tests replace the saved visits for one run, so they mustn't touch the real log or badges.
    private static var usesTemporaryVisitLog: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "usesTemporaryVisitLog")
        #else
        false
        #endif
    }

    private static func makeVisitLog(userData: UserData) -> VisitLog? {
        if usesTemporaryVisitLog {
            return try? VisitLog(userData: userData,
                                 configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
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
                StadiumsShortcuts.updateAppShortcutParameters()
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

/// Refreshes each time the app is opened again.
///
/// A window on a Mac can stay open for days, so there it also refreshes when someone comes back to it, and every so often.
struct Refresher: ViewModifier {
    let staysOpen: Bool
    var interval = Duration.seconds(15 * 60)
    let refresh: () -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                if staysOpen { refresh() }
            }
            // Ends when the window closes. Time asleep counts, so a Mac catches up soon after it wakes.
            .task {
                while staysOpen, (try? await Task.sleep(for: interval)) != nil { refresh() }
            }
    }
}

extension ProcessInfo {
    /// Whether this is the iPad app running on a Mac.
    static var isOnMac: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "pretendMac") { return true }
        #endif
        return processInfo.isiOSAppOnMac
    }
}
