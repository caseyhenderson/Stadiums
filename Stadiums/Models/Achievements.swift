import CoreLocation
import Observation

/// A badge, and how close someone is to it.
struct Achievement: Identifiable, Equatable {
    enum Group: String, CaseIterable {
        case grounds = "Grounds visited"
        case leagues = "Leagues completed"
        case miles = "Miles travelled"
        case matches = "Matches"
    }

    static let mightyRovers = "mighty-rovers"

    /// Never change one, as earned badges are saved under it.
    var id: String
    var name: String
    /// What it's for: "30 grounds".
    var goal: String
    var group: Group
    var target: Int
    var progress: Int
    /// The day of the visit that reached the target. Nil until then.
    var reached: Date?
}

/// What someone has done, worked out from every visit in their log.
struct Journey: Equatable {
    var grounds = 0
    /// There and back in a straight line. Nil without a home town.
    var miles: Int?
    var goals = 0
    var seasons = 0
    var achievements: [Achievement] = []

    /// One visit's part of a total.
    private typealias Step = (date: Date, amount: Double)

    init(visits: [Visit], stadiums: [Stadium], home: HomeTown?) {
        // A visit with no date had happened by the day it was added.
        func day(_ visit: Visit) -> Date { visit.date ?? visit.created }

        // The first visit to each ground, including grounds that have left the data.
        let firstVisits = Dictionary(visits.map { ($0.stadiumID, day($0)) }, uniquingKeysWith: min)
        let groundSteps = firstVisits.values.map { Step($0, 1) }
        grounds = firstVisits.count

        let distances = home.map { home in
            let start = CLLocation(latitude: home.coordinates.latitude, longitude: home.coordinates.longitude)
            return Dictionary(stadiums.map { stadium in
                let end = CLLocation(latitude: stadium.coordinates.latitude, longitude: stadium.coordinates.longitude)
                return (stadium.id, Measurement(value: 2 * start.distance(from: end), unit: UnitLength.meters).converted(to: .miles).value)
            }, uniquingKeysWith: { first, _ in first })
        }
        let mileSteps = visits.compactMap { visit in distances?[visit.stadiumID].map { Step(day(visit), $0) } }
        miles = distances == nil ? nil : Int(mileSteps.reduce(0) { $0 + $1.amount })

        let goalSteps = visits.compactMap { visit in
            visit.homeScore.flatMap { home in visit.awayScore.map { Step(day(visit), Double(home + $0)) } }
        }
        goals = Int(goalSteps.reduce(0) { $0 + $1.amount })

        // Only visits with a date belong to a season.
        let firstInSeason = Dictionary(visits.compactMap { visit in
            visit.season.flatMap { season in visit.date.map { (season, $0) } }
        }, uniquingKeysWith: min)
        let seasonSteps = firstInSeason.values.map { Step($0, 1) }
        seasons = firstInSeason.count

        // The ground they've been to most.
        let returns = Dictionary(grouping: visits, by: \.stadiumID).values.map { $0.map { Step(day($0), 1) } }

        func badges(_ group: Achievement.Group, _ prefix: String, _ unit: String, from steps: [Step], _ names: [(Int, String)]) -> [Achievement] {
            names.map { target, name in
                Achievement(id: "\(prefix)-\(target)", name: name, goal: "\(target.formatted()) \(target == 1 ? String(unit.dropLast()) : unit)",
                            group: group, target: target, progress: Self.total(steps), reached: Self.date(reaching: target, in: steps))
            }
        }

        func collection(_ id: String, _ name: String, _ goal: String, _ group: Achievement.Group, of stadiums: [Stadium]) -> [Achievement] {
            guard !stadiums.isEmpty else { return [] }
            let steps = stadiums.compactMap { stadium in firstVisits[stadium.id].map { Step($0, 1) } }
            return [Achievement(id: id, name: name, goal: goal, group: group, target: stadiums.count, progress: steps.count,
                                reached: Self.date(reaching: stadiums.count, in: steps))]
        }

        achievements = badges(.grounds, "grounds", "grounds", from: groundSteps, [
            (1, "The Journey Begins"), (10, "Home and Away"), (20, "Twenty's Plenty!"), (30, "Groundhopper"), (40, "Seasoned Away Fan"),
            (50, "This is Why We Follow"), (60, "Up and Down the Land"), (70, "Let's All Have a Disco"),
            (80, "By Far The Greatest Team"), (90, "Everywhere We Go!"),
        ])
        achievements += collection("grounds-all", "Champion!", "Every ground in the app", .grounds, of: stadiums)
        // A nod to the app's own club, for anyone who visits.
        let rovers = Self.roversGrounds.compactMap { firstVisits[$0] }.min()
        achievements.append(Achievement(id: Achievement.mightyRovers, name: "The Mighty Rovers", goal: "A visit to Doncaster Rovers",
                                        group: .grounds, target: 1, progress: rovers == nil ? 0 : 1, reached: rovers))
        for league in Stadium.Category.allCases {
            let (id, name) = league.badge
            achievements += collection(id, name, "Every \(league.rawValue) ground", .leagues, of: stadiums.filter { $0.category == league })
        }
        achievements += badges(.miles, "miles", "miles", from: mileSteps, [
            (100, "On the Road"), (500, "Motorway Regular"), (1_000, "Follow You Anywhere"), (2_500, "Miles and Miles"),
            (5_000, "Over Land and Sea"), (10_000, "Long-Distance Fan"), (25_000, "Around the World"),
        ])
        achievements += badges(.matches, "goals", "goals seen", from: goalSteps, [
            (25, "Goal Fest"), (100, "Century of Goals"), (250, "Net Buster"),
        ])
        achievements += badges(.matches, "seasons", "seasons with a visit", from: seasonSteps, [
            (5, "Through Thick and Thin"), (10, "A Decade of Football"),
        ])
        achievements.append(Achievement(
            id: "return-5", name: "Second Home", goal: "5 visits to one ground", group: .matches, target: 5,
            progress: returns.map(\.count).max() ?? 0, reached: returns.compactMap { Self.date(reaching: 5, in: $0) }.min()))
    }

    /// Any one of them earns the badge. Keepmoat Stadium.
    private static let roversGrounds: Set = [1001]

    private static func total(_ steps: [Step]) -> Int {
        Int(steps.reduce(0) { $0 + $1.amount })
    }

    private static func date(reaching target: Int, in steps: [Step]) -> Date? {
        var total = 0.0
        for step in steps.sorted(by: { $0.date < $1.date }) {
            total += step.amount
            if total >= Double(target) { return step.date }
        }
        return nil
    }
}

private extension Stadium.Category {
    /// The ID isn't the league's name, so a league can be renamed without losing anyone's badge.
    var badge: (id: String, name: String) {
        switch self {
        case .premierleague: ("league-premier", "Premier Collector!")
        case .championship: ("league-championship", "Championship Champion!")
        case .leagueone: ("league-one", "League One Legend!")
        case .leaguetwo: ("league-two", "League Two Leader!")
        case .international: ("league-international", "International Icon!")
        }
    }
}

/// The badges someone has earned, and keeps.
///
/// A badge stays when a league, a ground or the home town changes. It goes only when someone removes the visits
/// that earned it, so marking a ground by mistake doesn't leave a badge behind.
@MainActor @Observable
final class Achievements {
    static let key = "earnedBadges"

    private(set) var journey: Journey
    /// When each badge was earned, by its ID.
    private(set) var earned: [String: Date]
    /// Earned since the last message about badges was shown.
    private(set) var toCelebrate: [Achievement] = []

    @ObservationIgnored private let userData: UserData
    @ObservationIgnored private let log: VisitLog
    @ObservationIgnored private let defaults: UserDefaults?
    /// What the badges were last worked out from, apart from the visits.
    @ObservationIgnored private var lastBasis: Basis?

    private struct Basis: Equatable {
        var stadiums: [Stadium]
        var home: HomeTown?
    }

    /// Without `defaults`, nothing is saved.
    init(userData: UserData, log: VisitLog, defaults: UserDefaults? = .standard) {
        self.userData = userData
        self.log = log
        self.defaults = defaults
        journey = Journey(visits: [], stadiums: [], home: nil)
        let saved = defaults?.dictionary(forKey: Self.key) as? [String: Date]
        earned = saved ?? [:]
        // The first time, badges for earlier visits appear without a message for each.
        update(celebrates: saved != nil)
    }

    var all: [Achievement] { journey.achievements }

    /// Newest first.
    var earnedBadges: [Achievement] {
        all.filter { earned[$0.id] != nil }.sorted { (earned[$0.id] ?? .distantPast) > (earned[$1.id] ?? .distantPast) }
    }

    func finishCelebrating() {
        toCelebrate = []
    }

    /// Notices which values were read, and runs again when any of them changes, even with no screen open.
    private func update(celebrates: Bool) {
        let (new, basis) = withObservationTracking {
            let basis = Basis(stadiums: userData.stadiums, home: userData.home)
            return (Journey(visits: log.visits, stadiums: basis.stadiums, home: basis.home), basis)
        } onChange: { [weak self] in
            // This is called just before the change, so wait for it.
            Task { @MainActor in self?.update(celebrates: true) }
        }
        var badges = earned
        if basis == lastBasis {
            // Only the visits can have changed, so anything no longer reached was undone by the person.
            let lost = Set(journey.achievements.filter { $0.reached != nil }.map(\.id))
                .subtracting(new.achievements.filter { $0.reached != nil }.map(\.id))
            for id in lost { badges[id] = nil }
        }
        for achievement in new.achievements {
            if let date = achievement.reached { badges[achievement.id] = date }
        }
        // Badges earned on another device were celebrated there.
        let isFromCloud = basis == lastBasis && log.isFromCloud
        if celebrates, !isFromCloud { toCelebrate += new.achievements.filter { badges[$0.id] != nil && earned[$0.id] == nil } }
        toCelebrate.removeAll { badges[$0.id] == nil }
        journey = new
        lastBasis = basis
        earned = badges
        defaults?.set(badges, forKey: Self.key)
    }
}
