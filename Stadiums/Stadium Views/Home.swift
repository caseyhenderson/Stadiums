/* Home.swift, CH 2020*/

import SwiftUI

/// The first screen: your stand, what you want to visit, your last visit, and every league.
struct CategoryHome: View {
    /// The screens opened from here, as values so that every link in the stack works the same way.
    private enum Screen: Hashable {
        case list(StadiumList.Start)
    }

    @Environment(UserData.self) private var userData
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    @Environment(AlertTaps.self) private var alertTaps: AlertTaps?
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var textSize
    /// The screens open now.
    @State private var path = NavigationPath()
    @State private var isAddingPastVisits = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    stand
                    wantToVisit
                    lastVisit
                    leagues
                }
                .padding(16)
                // Lines of text get hard to follow when they're too long.
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Stadiums")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Screen.list(.search)) { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Search grounds")
                }
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .list(let start): StadiumList(start: start)
                }
            }
            .opensStadiumsAndVisits()
            .sheet(isPresented: $isAddingPastVisits) {
                if let visitLog { BeenBeforeView(visitLog: visitLog) }
            }
        }
        // `initial` covers an alert that opened the app, as it's tapped before this appears.
        .onChange(of: alertTaps?.stadiumID, initial: true) { _, id in
            guard let id else { return }
            alertTaps?.stadiumID = nil
            guard let stadium = userData.stadiums.first(where: { $0.id == id }) else { return }
            path = NavigationPath([stadium])
        }
    }

    private var stand: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BigNumber(value: userData.favourites.count)
                Text("of \(userData.stadiums.count) grounds").font(.title3)
            }
            .accessibilityElement(children: .combine)
            Stand().frame(maxWidth: 640).frame(maxWidth: .infinity)
            Text(userData.wantToVisit.isEmpty ? "Nothing on your list yet" : "\(userData.wantToVisit.count) more on your list")
                .font(.subheadline)
                .foregroundStyle(Color.quiet)
        }
        .card()
    }

    @ViewBuilder private var wantToVisit: some View {
        if !userData.wantToVisit.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                CardHeading(text: "Want to visit") { seeAll(.wantToVisit, spoken: "See all you want to visit") }
                ScrollView(.horizontal, showsIndicators: false) {
                    // "Lazy" makes only the photos that are on the screen.
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(userData.wantToVisit) { stadium in
                            NavigationLink(value: stadium) { WantedCard(stadium: stadium) }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var lastVisit: some View {
        if let visit = visitLog?.visits.first(where: { $0.date != nil }) {
            VStack(alignment: .leading, spacing: 4) {
                CardHeading(text: "Last visit") {}
                NavigationLink(value: VisitLink(id: visit.id)) {
                    LastVisit(visit: visit, stadium: userData.stadiums.first { $0.id == visit.stadiumID })
                }
                .buttonStyle(.plain)
            }
        } else if let visitLog, visitLog.visits.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Been somewhere already?").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("Tick off the grounds you know. Dates and scores can wait.")
                Button("Add past visits") { isAddingPastVisits = true }.buttonStyle(MainButtonStyle())
            }
            .card()
        }
    }

    private var leagues: some View {
        VStack(alignment: .leading, spacing: 4) {
            CardHeading(text: "By league") { seeAll(.all, spoken: "See all grounds") }
            // One column on an iPhone, two on an iPad unless the text is very large.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: width == .regular && !textSize.isAccessibilitySize ? 2 : 1), spacing: 12) {
                // In the same order as the full list and the profile.
                ForEach(Stadium.Category.allCases, id: \.self) { league in
                    NavigationLink(value: Screen.list(.league(league))) { LeagueRow(league: league) }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func seeAll(_ start: StadiumList.Start, spoken: String) -> some View {
        NavigationLink(value: Screen.list(start)) { Text("See all").fontWeight(.semibold).frame(minHeight: 44).contentShape(Rectangle()) }
            .accessibilityLabel(spoken)
            // What someone using Voice Control can say. They see "See all".
            .accessibilityInputLabels([spoken, "See all"])
    }
}

private struct WantedCard: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let stadium: Stadium

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .frame(height: 124)
                .overlay { stadium.image(.medium).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: 14))
                // The name says the same thing.
                .accessibilityHidden(true)
            Text(stadium.name).font(.headline)
            Text(Club.shortName(stadium.club)).font(.subheadline).foregroundStyle(Color.quiet)
        }
        .frame(width: textSize.isAccessibilitySize ? 300 : 220, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct LastVisit: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let visit: Visit
    let stadium: Stadium?

    var body: some View {
        // The largest text needs the whole width.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if let stadium { GroundPhoto(stadium: stadium, side: 64) }
            VStack(alignment: .leading, spacing: 2) {
                Text(stadium?.name ?? Visit.formerStadium).font(.headline)
                if !visit.summary.isEmpty { Text(visit.summary) }
                Text(visit.dateText).font(.subheadline).foregroundStyle(Color.quiet)
            }
        }
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct CategoryHome_Previews: PreviewProvider {
    static var previews: some View {
        CategoryHome()
            .environment(UserData())
    }
}
