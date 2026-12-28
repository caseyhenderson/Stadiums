import AppIntents

/// Lets Siri, Shortcuts, Spotlight and the Action button log a visit without opening the app.
///
/// App Intents describes an action once, in Swift, and the system offers it in all those places.
struct LogVisitIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Visit"
    static let description = IntentDescription("Adds a visit to a stadium to your journal, with today's date.")

    @Parameter(title: "Stadium") var stadium: StadiumEntity
    /// The app's own objects, handed over by `StadiumsApp`, so there's only ever one copy of the visit log.
    @Dependency private var checkIn: CheckIn

    static var parameterSummary: some ParameterSummary {
        Summary("Log a visit to \(\.$stadium)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome = checkIn.logVisit(stadiumID: stadium.id)
        if outcome == .failed { throw LogVisitError.notSaved }
        return .result(dialog: "\(Self.answer(outcome, name: stadium.name))")
    }

    static func answer(_ outcome: CheckIn.Outcome, name: String) -> String {
        outcome == .alreadyLogged ? "You've already logged a visit to \(name) today." : "Logged your visit to \(name)."
    }
}

enum LogVisitError: Error, CustomLocalizedStringResourceConvertible {
    case notSaved

    var localizedStringResource: LocalizedStringResource { "Your visit couldn't be logged. Open Stadiums to log it." }
}

/// A stadium as Siri and Shortcuts see it.
struct StadiumEntity: AppEntity, Equatable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Stadium"
    static let defaultQuery = StadiumEntityQuery()

    let id: Int
    let name: String
    let club: String

    init(_ stadium: Stadium) {
        id = stadium.id
        name = stadium.name
        club = stadium.club
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(club)")
    }
}

struct StadiumEntityQuery: EntityStringQuery {
    @Dependency private var userData: UserData

    @MainActor private var query: StadiumQuery {
        StadiumQuery(stadiums: userData.stadiums, wantToVisit: userData.wantToVisitIDs)
    }

    @MainActor func entities(for ids: [Int]) async throws -> [StadiumEntity] { query.with(ids: ids) }
    @MainActor func entities(matching text: String) async throws -> [StadiumEntity] { query.matching(text) }
    @MainActor func suggestedEntities() async throws -> [StadiumEntity] { query.all }
}

/// Finds stadiums for the query above, kept apart from the system so it can be tested.
struct StadiumQuery {
    let stadiums: [Stadium]
    let wantToVisit: Set<Int>

    /// The ones they want to visit come first, as they're the most likely.
    var all: [StadiumEntity] {
        (stadiums.filter { wantToVisit.contains($0.id) } + stadiums.filter { !wantToVisit.contains($0.id) }).map(StadiumEntity.init)
    }

    func with(ids: [Int]) -> [StadiumEntity] {
        ids.compactMap { id in stadiums.first { $0.id == id }.map(StadiumEntity.init) }
    }

    func matching(_ text: String) -> [StadiumEntity] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        return all.filter { $0.name.localizedStandardContains(text) || $0.club.localizedStandardContains(text) }
    }
}

/// Makes the action available as soon as the app is installed, with nothing to set up. Each phrase must include the app's name.
struct StadiumsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogVisitIntent(),
                    phrases: ["Log a visit to \(\.$stadium) in \(.applicationName)",
                              "Log \(\.$stadium) in \(.applicationName)",
                              "Log a visit in \(.applicationName)"],
                    shortTitle: "Log a Visit",
                    systemImageName: "checkmark.circle")
    }
}
