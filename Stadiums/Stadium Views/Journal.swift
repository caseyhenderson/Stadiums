import SwiftUI

/// Every visit, newest first, grouped by season.
struct Journal: View {
    @Environment(UserData.self) private var userData
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    @State private var searchText = ""
    /// The key of the chosen team. Empty shows them all.
    @State private var team = ""
    @State private var isFindingPastVisits = false
    @State private var isAddingPastVisits = false

    var body: some View {
        NavigationStack {
            Group {
                if let visitLog {
                    if visitLog.visits.isEmpty {
                        ContentUnavailableView {
                            Label("No visits yet", systemImage: "book")
                        } description: {
                            Text("Open a ground and log a visit, tick off the grounds you've been to, or look for past visits in your photos.").foregroundStyle(Color.quiet)
                        } actions: {
                            Button("Add past visits") { isAddingPastVisits = true }
                                .buttonStyle(MainButtonStyle())
                            Button("Find past visits") { isFindingPastVisits = true }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                            // Here too, as someone with a new device has nothing in their journal until they turn it on.
                            CloudSyncQuestion()
                        }
                    } else {
                        list(of: visitLog.visits)
                    }
                } else {
                    ContentUnavailableView("Your journal couldn't be opened", systemImage: "exclamationmark.triangle",
                                           description: Text("Your visited stadiums are safe. Close the app and open it again.").foregroundStyle(Color.quiet))
                }
            }
            .navigationTitle("Journal")
            .opensStadiumsAndVisits()
            .sheet(isPresented: $isFindingPastVisits) {
                if let visitLog { PastVisitsView(visitLog: visitLog) }
            }
            .sheet(isPresented: $isAddingPastVisits) {
                if let visitLog { BeenBeforeView(visitLog: visitLog) }
            }
            .navigationDestination(for: RecapLink.self) { _ in SeasonRecapView() }
        }
    }

    private func list(of visits: [Visit]) -> some View {
        let names = Dictionary(uniqueKeysWithValues: userData.stadiums.map { ($0.id, $0.name) })
        let teams = Visit.teams(in: visits)
        // The team disappears from the menu when its last visit is deleted.
        let chosenTeam = teams.contains { $0.key == team } ? team : ""
        let shown = visits.filter {
            (chosenTeam.isEmpty || $0.teams.contains { $0.key == chosenTeam })
                && $0.matches(searchText, stadiumName: names[$0.stadiumID] ?? "")
        }
        return List {
            if searchText.isEmpty { CloudSyncQuestion() }
            // Out of the way while someone is looking for a visit.
            if searchText.isEmpty, chosenTeam.isEmpty, visits.contains(where: { $0.date != nil }) {
                NavigationLink(value: RecapLink()) { Label("Season recap", systemImage: "chart.bar.fill") }
            }
            ForEach(Visit.seasons(in: shown), id: \.name) { season in
                Section(titled: season.name) {
                    ForEach(season.visits) { visit in
                        NavigationLink(value: VisitLink(id: visit.id)) {
                            JournalRow(visit: visit, stadiumName: names[visit.stadiumID])
                        }
                    }
                }
            }
        }
        .overlay {
            if shown.isEmpty { ContentUnavailableView.search(text: searchText) }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Stadium, team, person or note")
        .toolbar {
            Button { isFindingPastVisits = true } label: { Label("Find past visits", systemImage: "photo.on.rectangle.angled") }
            if !teams.isEmpty {
                Menu {
                    Picker("Team", selection: $team) {
                        Text("All teams").tag("")
                        ForEach(teams, id: \.key) { Text($0.name).tag($0.key) }
                    }
                } label: {
                    Image(systemName: chosenTeam.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter by team")
                .accessibilityValue(teams.first { $0.key == chosenTeam }?.name ?? "All teams")
            }
        }
    }
}

private struct JournalRow: View {
    let visit: Visit
    let stadiumName: String?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The largest text needs the whole width, so the photo goes underneath and nothing is cut short.
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            VStack(alignment: .leading) {
                Text(stadiumName ?? Visit.formerStadium).font(.headline)
                if !visit.summary.isEmpty { Text(visit.summary).lineLimit(isLarge ? nil : 2) }
                // The section already says when the date isn't known.
                if visit.date != nil { Text(visit.dateText).font(.subheadline).foregroundStyle(Color.quiet) }
            }
            if let photo = visit.sortedPhotos.first {
                if !isLarge { Spacer() }
                VisitThumbnail(id: photo.id, data: photo.data, side: 56).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Visit {
    static let formerStadium = "A ground no longer in the app"

    struct Team {
        /// The club's ID, or the name in small letters for a team that isn't in the app.
        let key: String
        let name: String
    }

    var teams: [Team] {
        [(homeClubID, homeTeam), (awayClubID, awayTeam)].compactMap { id, name in
            name.isEmpty ? nil : Team(key: id ?? name.lowercased(), name: name)
        }
    }

    /// Each team once, in alphabetical order.
    static func teams(in visits: [Visit]) -> [Team] {
        Dictionary(visits.flatMap(\.teams).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
            .values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Whether every word is somewhere in the visit. Ignores capitals and accents.
    func matches(_ search: String, stadiumName: String) -> Bool {
        let text = [stadiumName, homeTeam, awayTeam, companions, note].joined(separator: " ")
        return search.split(whereSeparator: \.isWhitespace).allSatisfy { text.localizedStandardContains($0) }
    }

    /// "2026–27". A season runs from July to June, so summer friendlies count towards the next one.
    var season: String? {
        guard let date else { return nil }
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        guard let year = parts.year, let month = parts.month else { return nil }
        let start = month >= 7 ? year : year - 1
        return "\(start)–\(String(format: "%02d", (start + 1) % 100))"
    }

    /// Keeps the order the visits are in, so the newest season comes first and "Date unknown" last.
    static func seasons(in visits: [Visit]) -> [(name: String, visits: [Visit])] {
        let groups = Dictionary(grouping: visits) { $0.season ?? "Date unknown" }
        var names: [String] = []
        for visit in visits {
            let name = visit.season ?? "Date unknown"
            if !names.contains(name) { names.append(name) }
        }
        return names.map { ($0, groups[$0] ?? []) }
    }
}
