import Foundation
import SwiftData

/// One visit to a stadium. A stadium can have several.
///
/// Every property is optional or has a default, and none is marked unique, because syncing through iCloud needs both.
@Model
final class Visit {
    /// Made on the device, so copies of the same visit can be recognised.
    var id = UUID()
    var stadiumID = 0
    /// Empty when the date isn't known, as with visits saved before the log existed.
    var date: Date?
    /// Names, so any team can be entered. The club IDs are filled in when it's a club in the app.
    var homeTeam = ""
    var awayTeam = ""
    var homeClubID: String?
    var awayClubID: String?
    var homeScore: Int?
    var awayScore: Int?
    var companions = ""
    var note = ""
    /// Marked with one tap and never edited, so there's nothing to lose by unmarking it.
    var isQuick = false
    // `VisitExtras` explains these. The app reads and changes them through `extras`.
    private var kickOff: Int?
    private var competition = ""
    private var division = ""
    private var seat = ""
    private var weather = ""
    private var weatherSource = ""
    private var attendance: Int?
    private var transport = ""
    /// Lists are saved as JSON, the same as in iCloud.
    private var events: Data?
    private var playerOfTheMatch = ""
    private var rating: Int?
    private var ratedBy: Int?
    private var votes: Data?
    private var atmosphere: Int?
    private var journey: Int?
    private var food: Int?
    private var facilities: Int?
    private var tripID: UUID?
    var created = Date.now
    var changed = Date.now
    /// Deleting a visit deletes its photos.
    @Relationship(deleteRule: .cascade, inverse: \VisitPhoto.visit) var photos: [VisitPhoto]?

    init(stadiumID: Int, date: Date? = nil, isQuick: Bool = false, created: Date = .now) {
        self.stadiumID = stadiumID
        self.date = date
        self.isQuick = isQuick
        self.created = created
        changed = created
    }

    convenience init(_ copy: VisitCopy) {
        self.init(stadiumID: copy.stadiumID, created: copy.created)
        id = copy.id
        apply(copy)
    }

    var copy: VisitCopy {
        VisitCopy(id: id, stadiumID: stadiumID, date: date, homeTeam: homeTeam, awayTeam: awayTeam, homeClubID: homeClubID,
                  awayClubID: awayClubID, homeScore: homeScore, awayScore: awayScore, companions: companions, note: note,
                  isQuick: isQuick, extras: extras, created: created, changed: changed)
    }

    /// Takes on another device's version, except for its photos, which are sent separately.
    func apply(_ copy: VisitCopy) {
        stadiumID = copy.stadiumID
        date = copy.date
        homeTeam = copy.homeTeam
        awayTeam = copy.awayTeam
        homeClubID = copy.homeClubID
        awayClubID = copy.awayClubID
        homeScore = copy.homeScore
        awayScore = copy.awayScore
        companions = copy.companions
        note = copy.note
        isQuick = copy.isQuick
        extras = copy.extras
        created = copy.created
        changed = copy.changed
    }

    var extras: VisitExtras {
        get {
            VisitExtras(kickOff: kickOff, competition: competition, division: division, seat: seat, weather: weather,
                        weatherSource: weatherSource, attendance: attendance, transport: transport, events: .init(json: events),
                        playerOfTheMatch: playerOfTheMatch, rating: rating, ratedBy: ratedBy, votes: .init(json: votes),
                        atmosphere: atmosphere, journey: journey, food: food, facilities: facilities, tripID: tripID)
        }
        set {
            kickOff = newValue.kickOff
            competition = newValue.competition
            division = newValue.division
            seat = newValue.seat
            weather = newValue.weather
            weatherSource = newValue.weatherSource
            attendance = newValue.attendance
            transport = newValue.transport
            events = newValue.events.json
            playerOfTheMatch = newValue.playerOfTheMatch
            rating = newValue.rating
            ratedBy = newValue.ratedBy
            votes = newValue.votes.json
            atmosphere = newValue.atmosphere
            journey = newValue.journey
            food = newValue.food
            facilities = newValue.facilities
            tripID = newValue.tripID
        }
    }
}

/// What someone can change about a visit, kept apart from the saved record until they tap Save.
struct VisitDetails: Equatable {
    var date: Date?
    var homeTeam = ""
    var awayTeam = ""
    var homeScore: Int?
    var awayScore: Int?
    var companions = ""
    var note = ""
    var extras = VisitExtras()
    var photos: [DraftPhoto] = []

    init(newVisitTo stadium: Stadium, on date: Date? = .now) {
        self.date = date
        homeTeam = stadium.homeTeam
    }

    init(_ visit: Visit, at stadium: Stadium?) {
        date = visit.date
        homeTeam = visit.homeTeam.isEmpty ? stadium?.homeTeam ?? "" : visit.homeTeam
        awayTeam = visit.awayTeam
        homeScore = visit.homeScore
        awayScore = visit.awayScore
        companions = visit.companions
        note = visit.note
        extras = visit.extras
        photos = visit.sortedPhotos.compactMap { photo in photo.data.map { DraftPhoto(id: photo.id, data: $0) } }
    }

    /// Puts back whatever was filled in and hasn't been edited since.
    func undoing(from before: VisitDetails, to after: VisitDetails) -> VisitDetails {
        var details = self
        if date == after.date { details.date = before.date }
        if homeTeam == after.homeTeam { details.homeTeam = before.homeTeam }
        if awayTeam == after.awayTeam { details.awayTeam = before.awayTeam }
        // A score is only useful whole.
        if (homeScore, awayScore) == (after.homeScore, after.awayScore) {
            (details.homeScore, details.awayScore) = (before.homeScore, before.awayScore)
        }
        if companions == after.companions { details.companions = before.companions }
        if note == after.note { details.note = before.note }
        if extras == after.extras { details.extras = before.extras }
        return details
    }
}

extension Stadium {
    /// The team that usually plays here, as a short name: "Everton", or "England" for Wembley.
    var homeTeam: String {
        category == .international ? club.replacingOccurrences(of: " National Football Team", with: "") : Club.shortName(club)
    }
}

extension Visit {
    /// Always later than the version being replaced, or an edit would lose to it on the user's other devices.
    var nextChange: Date { max(.now, changed + 0.001) }

    var dateText: String {
        date?.formatted(date: .long, time: .omitted) ?? "Date unknown"
    }

    /// The most useful thing to show under the date.
    var summary: String {
        matchText ?? (note.isEmpty ? companions : note)
    }

    /// "Everton 2–1 Fulham", or "Everton v Fulham" without a score. Nil if no match was recorded.
    var matchText: String? {
        guard !homeTeam.isEmpty || !awayTeam.isEmpty else { return nil }
        let (home, away) = (homeTeam.isEmpty ? "Unknown team" : homeTeam, awayTeam.isEmpty ? "Unknown team" : awayTeam)
        guard let homeScore, let awayScore else { return "\(home) v \(away)" }
        return "\(home) \(homeScore)–\(awayScore) \(away)"
    }
}

/// The user's visits, saved on this device.
///
/// `UserData` keeps the simple list of visited stadiums that the watch, syncing and progress use. Changes made here
/// are passed on to it, and changes from the watch are copied from it.
@MainActor @Observable
final class VisitLog {
    /// The app uses CloudKit for stadium data, so SwiftData would also start syncing visits unless told not to.
    static let standard = ModelConfiguration("Visits", cloudKitDatabase: .none)

    /// Newest first, then those with no date.
    private(set) var visits: [Visit] = []
    /// Called after the user or their watch changes the log, with anything that was deleted. Not called for changes from
    /// iCloud, or they'd be sent straight back.
    @ObservationIgnored var onSaved: (Deletions) -> Void = { _ in }

    /// Whether the latest change came from iCloud, so was already made on another device.
    @ObservationIgnored private(set) var isFromCloud = false

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let userData: UserData
    @ObservationIgnored private var deletions = Deletions()
    var context: ModelContext { container.mainContext }

    struct Deletions {
        struct Photo { let id, visitID: UUID }
        /// Each visit with the IDs of its photos.
        var visits: [(visit: VisitCopy, photoIDs: [UUID])] = []
        /// Photos taken out of a visit that's still there.
        var photos: [Photo] = []
    }

    init(userData: UserData, configuration: ModelConfiguration = VisitLog.standard) throws {
        self.userData = userData
        container = try ModelContainer(for: Visit.self, configurations: configuration)
        try reload()
        matchAtLaunch()
        userData.onVisitsReceived = { [weak self] in self?.copyChangesFromWatch() }
    }

    func visits(to stadiumID: Int) -> [Visit] {
        visits.filter { $0.stadiumID == stadiumID }
    }

    /// Whether unmarking a stadium would lose more than a single tap.
    func hasDetails(stadiumID: Int) -> Bool {
        let visits = visits(to: stadiumID)
        return visits.count > 1 || visits.contains { !$0.isQuick }
    }

    /// Marks a stadium as visited with one tap. There's no date, as it's often a visit from years ago.
    func markVisited(stadiumID: Int) {
        context.insert(Visit(stadiumID: stadiumID, isQuick: true))
        // If this fails the stadium is still marked, and the visit is added at the next launch.
        try? save()
        userData.setVisited(true, stadiumID: stadiumID)
    }

    /// Marks several stadiums as visited at once. Any already visited are left alone.
    func markVisited(stadiumIDs: Set<Int>) throws {
        let new = stadiumIDs.subtracting(userData.favouriteIDs).sorted()
        for id in new { context.insert(Visit(stadiumID: id, isQuick: true)) }
        try save()
        for id in new { userData.setVisited(true, stadiumID: id) }
    }

    /// Adds a visit to fill in later. Returns nil if there's already one for that day.
    func addQuickVisit(stadiumID: Int, on date: Date) throws -> Visit? {
        let isLogged = visits(to: stadiumID).contains { visit in
            visit.date.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false
        }
        guard !isLogged else { return nil }
        let visit = Visit(stadiumID: stadiumID, date: date, isQuick: true)
        context.insert(visit)
        try save()
        userData.setVisited(true, stadiumID: stadiumID)
        return visit
    }

    /// Every ground and day in the log, to compare with `PastVisit.id`.
    var loggedDays: Set<String> {
        Set(visits.compactMap { visit in
            visit.date.map { PastVisit.id(stadiumID: visit.stadiumID, day: PastVisitFinder.day(of: $0, in: .current)) }
        })
    }

    /// Adds visits found in the photo library, to fill in later.
    ///
    /// A stadium marked as visited with no date gets the earliest one, instead of a second visit.
    func addPastVisits(_ found: [PastVisit]) throws {
        let logged = loggedDays
        for (stadiumID, days) in Dictionary(grouping: found.filter { !logged.contains($0.id) }, by: \.stadiumID) {
            var days = days.sorted { $0.day < $1.day }
            if let undated = visits(to: stadiumID).first(where: { $0.isQuick && $0.date == nil }) {
                undated.date = days.removeFirst().date
                undated.changed = undated.nextChange
            }
            for day in days { context.insert(Visit(stadiumID: stadiumID, date: day.date, isQuick: true)) }
        }
        try save()
        // Marking a stadium takes it off Want to visit. If it's already visited, it's there for a return trip, so it stays.
        for id in Set(found.map(\.stadiumID)).subtracting(userData.favouriteIDs) { userData.setVisited(true, stadiumID: id) }
    }

    /// Deletes every visit to a stadium, so it no longer counts as visited.
    func deleteAll(stadiumID: Int) {
        for visit in visits(to: stadiumID) { remove(visit) }
        guard (try? save()) != nil else { return }
        userData.setVisited(false, stadiumID: stadiumID)
    }

    func add(_ details: VisitDetails, to stadium: Stadium) throws {
        let visit = Visit(stadiumID: stadium.id)
        context.insert(visit)
        apply(details, to: visit, at: stadium, photosBefore: [])
        try save()
        userData.setVisited(true, stadiumID: stadium.id)
    }

    /// The stadium is nil if it has left the data.
    func update(_ visit: Visit, with details: VisitDetails, at stadium: Stadium?) throws {
        try update(visit.copy, from: VisitDetails(visit, at: stadium), to: details, at: stadium)
    }

    /// `copy` and `original` are from when editing began. Another device may have changed or deleted the visit since.
    func update(_ copy: VisitCopy, from original: VisitDetails, to details: VisitDetails, at stadium: Stadium?) throws {
        // Saving an untouched form doesn't turn a one-tap visit into a detailed one.
        guard details != original else { return }
        let existing = visits.first { $0.id == copy.id }
        let visit = existing ?? Visit(copy)
        if existing == nil { context.insert(visit) }
        apply(details, to: visit, at: stadium, photosBefore: existing == nil ? [] : original.photos)
        visit.isQuick = false
        visit.changed = visit.nextChange
        try save()
        if existing == nil { userData.setVisited(true, stadiumID: visit.stadiumID) }
    }

    func delete(_ visit: Visit) throws {
        let stadiumID = visit.stadiumID
        remove(visit)
        try save()
        if visits(to: stadiumID).isEmpty { userData.setVisited(false, stadiumID: stadiumID) }
    }

    /// Every deletion goes through here, so it can be passed on to the user's other devices.
    func remove(_ visit: Visit) {
        deletions.visits.append((visit.copy, (visit.photos ?? []).map(\.id)))
        context.delete(visit)
    }

    private func apply(_ details: VisitDetails, to visit: Visit, at stadium: Stadium?, photosBefore: [DraftPhoto]) {
        func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var home = trimmed(details.homeTeam)
        let away = trimmed(details.awayTeam)
        // The form fills in the home team, which alone doesn't mean there was a match.
        if away.isEmpty, details.homeScore == nil, details.awayScore == nil, home == stadium?.homeTeam { home = "" }
        visit.date = details.date
        visit.homeTeam = home
        visit.awayTeam = away
        visit.homeClubID = clubID(named: home)
        visit.awayClubID = clubID(named: away)
        visit.homeScore = details.homeScore
        visit.awayScore = details.awayScore
        visit.companions = trimmed(details.companions)
        visit.note = trimmed(details.note)
        var extras = details.extras
        extras.seat = trimmed(extras.seat)
        extras.playerOfTheMatch = trimmed(extras.playerOfTheMatch)
        visit.extras = extras
        setPhotos(details.photos, of: visit, before: photosBefore)
    }

    /// Only touches photos that were added or removed here, so one that couldn't be read isn't lost, nor is one that
    /// arrived from another device in the meantime.
    private func setPhotos(_ photos: [DraftPhoto], of visit: Visit, before: [DraftPhoto]) {
        let kept = Set(photos.map(\.id)), old = Set(before.map(\.id))
        for photo in visit.photos ?? [] where old.contains(photo.id) && !kept.contains(photo.id) {
            deletions.photos.append(.init(id: photo.id, visitID: visit.id))
            context.delete(photo)
        }
        let now = Date.now
        for (index, draft) in photos.enumerated() where !old.contains(draft.id) {
            let photo = VisitPhoto(id: draft.id, created: now + Double(index) / 1000, data: draft.data)
            context.insert(photo)
            photo.visit = visit
        }
    }

    private func clubID(named name: String) -> String? {
        Club.all(in: userData.stadiums).first { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }?.id
    }

    // MARK: - Matching the list of visited stadiums

    /// Anything in either place ends up in both, so a problem with one never loses a visit.
    private func matchAtLaunch() {
        let logged = Set(visits.map(\.stadiumID))
        let visited = userData.favouriteIDs
        for id in visited.subtracting(logged).sorted() {
            context.insert(Visit(stadiumID: id, isQuick: true, created: userData.changed[id] ?? .now))
        }
        // If this fails, it's tried again next time.
        try? save()
        for id in logged.subtracting(visited) { userData.restoreVisited(stadiumID: id) }
    }

    private func copyChangesFromWatch() {
        let visited = userData.favouriteIDs
        let logged = Set(visits.map(\.stadiumID))
        for id in visited.subtracting(logged).sorted() {
            // Marked on the watch, most likely at the ground, so the day it was marked is the date.
            context.insert(Visit(stadiumID: id, date: userData.changed[id], isQuick: true, created: userData.changed[id] ?? .now))
        }
        for visit in visits where !visited.contains(visit.stadiumID) && visit.isQuick { remove(visit) }
        try? save()
        // The watch can't delete a visit with details, so put the mark back.
        for id in Set(visits.map(\.stadiumID)).subtracting(visited) { userData.restoreVisited(stadiumID: id) }
    }

    // MARK: - Saving

    private func save() throws {
        let deleted = deletions
        isFromCloud = false
        try commit()
        onSaved(deleted)
    }

    /// Doesn't call `onSaved`.
    func saveFromCloud() throws {
        isFromCloud = true
        try commit()
    }

    private func commit() throws {
        defer {
            deletions = Deletions()
            try? reload()
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func reload() throws {
        visits = try context.fetch(FetchDescriptor<Visit>()).sorted {
            ($0.date ?? .distantPast, $0.created) > ($1.date ?? .distantPast, $1.created)
        }
        userData.setDetailedIDs(Set(visits.filter { !$0.isQuick }.map(\.stadiumID)))
    }
}
