import SwiftUI

// Define sorting options
enum SortOption: String, CaseIterable {
    case name = "Name A-Z"
    case club = "Club A-Z"
    case county = "County"
}

/// Opening a stadium needs a `navigationDestination(for: Stadium.self)` on the first screen.
struct StadiumList: View {
    /// What to show first.
    enum Start: Hashable {
        case all, wantToVisit, search
        case league(Stadium.Category)
    }

    @Environment(UserData.self) var userData
    @State private var viewIndex: Int
    @State private var sortOption = SortOption.name
    @State private var searchText = ""
    /// Whether the keyboard is up, ready to search.
    @State private var isSearching: Bool
    /// Low on an iPhone on its side, where the keyboard leaves little room.
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var height
    #endif
    /// Only this league, if someone opened one.
    private let league: Stadium.Category?

    init(start: Start = .all) {
        _viewIndex = State(initialValue: start == .wantToVisit ? 2 : 0)
        _isSearching = State(initialValue: start == .search)
        if case .league(let league) = start { self.league = league } else { league = nil }
    }

    private var chosenStadiums: [Stadium] { stadiums(in: viewIndex) }

    private func stadiums(in list: Int) -> [Stadium] {
        let stadiums = switch list {
        case 1: userData.favourites
        case 2: userData.wantToVisit
        default: userData.stadiums
        }
        return league == nil ? stadiums : stadiums.filter { $0.category == league }
    }

    // Computed property to get sorted and sectioned stadiums
    private var sectionedStadiums: [(Stadium.Category, [Stadium])] {
        // Sort stadiums based on selected option
        let sortedStadiums = chosenStadiums.filter { $0.matches(searchText) }.sorted { stadium1, stadium2 in
            #if os(iOS)
            // Their own club comes first in its league.
            if userData.isTheirClub(stadium1) != userData.isTheirClub(stadium2) { return userData.isTheirClub(stadium1) }
            #endif
            switch sortOption {
            case .name:
                return stadium1.name < stadium2.name
            case .club:
                return stadium1.club < stadium2.club
            case .county:
                return stadium1.county < stadium2.county
            }
        }
        
        // Group by category
        let grouped = Dictionary(grouping: sortedStadiums) { $0.category }
        
        // Convert to array of tuples and sort by category
        return Stadium.Category.allCases.compactMap { category in
            guard let stadiums = grouped[category] else { return nil }
            return (category, stadiums)
        }
    }
    
    var body: some View {
        Group {
            #if os(watchOS)
            // The pickers scroll with the list, as they'd fill half the screen.
            List {
                Section {
                    showPicker
                    sortPicker
                }
                .pickerStyle(.navigationLink)

                if chosenStadiums.isEmpty {
                    emptyMessage
                        .listRowBackground(Color.clear)
                } else {
                    sections
                }
            }
            #else
            VStack {
                // Results matter more than the choice of list when there's little room.
                if searchText.isEmpty || height == .regular {
                    showPicker
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                }
                if chosenStadiums.isEmpty {
                    emptyMessage
                } else if sectionedStadiums.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List { sections }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar {
                Menu {
                    sortPicker
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .accessibilityValue(sortOption.rawValue)
            }
            #endif
        }
        #if os(iOS)
        .navigationTitle(league?.rawValue ?? "All grounds")
        // Always shown, as an iPad hides it when there are tabs.
        .searchable(text: $searchText, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ground, club or town")
        #else
        .navigationTitle("Stadiums")
        #endif
        // On iPad and watch, a large title slides over the first picker, which then misses taps.
        .navigationBarTitleDisplayMode(.inline)
    }

    private var showPicker: some View {
        Picker("Show", selection: $viewIndex) {
            #if os(watchOS)
            Text("Stadiums").tag(0)
            Text("Visited").tag(1)
            Text("Want to visit").tag(2)
            #else
            Text("All \(stadiums(in: 0).count)").tag(0)
            Text("Visited \(stadiums(in: 1).count)").tag(1)
            Text("Want \(stadiums(in: 2).count)").tag(2)
            #endif
        }
    }

    private var sortPicker: some View {
        Picker("Sort by", selection: $sortOption) {
            ForEach(SortOption.allCases, id: \.self) { option in
                Text(option.rawValue).tag(option)
            }
        }
    }

    private var sections: some View {
        ForEach(sectionedStadiums, id: \.0) { section in
            Section {
                ForEach(section.1, id: \.id) { stadium in
                    NavigationLink(value: stadium) {
                        // Without the county, sorting by it looks random.
                        SlimStadium(stadium: stadium, showsCounty: sortOption == .county)
                    }
                }
            } header: {
                heading(section.0)
            }
        }
    }

    private func heading(_ league: Stadium.Category) -> some View {
        #if os(watchOS)
        Text(league.rawValue)
        #else
        let grounds = userData.stadiums.filter { $0.category == league }
        let name = Text(league.rawValue)
        let count = Text("\(grounds.filter(userData.isFavourite).count) of \(grounds.count)").monospacedDigit()
        // Side by side if there's room.
        return ViewThatFits(in: .horizontal) {
            HStack { name; Spacer(); count }
            VStack(alignment: .leading) { name; count }
        }
        .foregroundStyle(Color.quiet)
        .accessibilityElement(children: .combine)
        #endif
    }

    @ViewBuilder private var emptyMessage: some View {
        if viewIndex == 1 {
            ContentUnavailableView("No visits yet", systemImage: "checkmark.circle",
                                   description: Text("Open a ground and log a visit to see it here.").foregroundStyle(Color.quiet))
        } else {
            ContentUnavailableView("Nothing on your list yet", systemImage: "bookmark",
                                   description: Text("Open a ground and add it to Want to visit to see it here.").foregroundStyle(Color.quiet))
        }
    }
}

struct StadiumList_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { StadiumList() }
            .environment(UserData())
    }
}
