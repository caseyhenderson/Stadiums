import SwiftUI

// Define sorting options
enum SortOption: String, CaseIterable {
    case name = "Name A-Z"
    case club = "Club A-Z"
    case county = "County"
}

/// Opening a stadium needs a `navigationDestination(for: Stadium.self)` on the first screen.
struct StadiumList: View {
    @Environment(UserData.self) var userData
    @State private var viewIndex = 0
    @State private var sortOption = SortOption.name
    @State private var searchText = ""
    
    private var chosenStadiums: [Stadium] {
        switch viewIndex {
        case 1: return userData.favourites
        case 2: return userData.wantToVisit
        default: return userData.stadiums
        }
    }

    // Computed property to get sorted and sectioned stadiums
    private var sectionedStadiums: [(Stadium.Category, [Stadium])] {
        // Sort stadiums based on selected option
        let sortedStadiums = chosenStadiums.filter { $0.matches(searchText) }.sorted { stadium1, stadium2 in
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
                Group {
                    showPicker
                    sortPicker
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if chosenStadiums.isEmpty {
                    emptyMessage
                } else if sectionedStadiums.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List { sections }
                }
            }
            #endif
        }
        .navigationTitle("Stadiums")
        #if os(iOS)
        // Always shown, as an iPad hides it when there are tabs.
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, club or place")
        #endif
        // On iPad and watch, a large title slides over the first picker, which then misses taps.
        .navigationBarTitleDisplayMode(.inline)
    }

    private var showPicker: some View {
        Picker("Show", selection: $viewIndex) {
            Text("Stadiums").tag(0)
            Text("Visited").tag(1)
            Text("Want to visit").tag(2)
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
            Section(titled: section.0.rawValue) {
                ForEach(section.1, id: \.id) { stadium in
                    NavigationLink(value: stadium) {
                        // Without the county, sorting by it looks random.
                        SlimStadium(stadium: stadium, showsCounty: sortOption == .county)
                    }
                }
            }
        }
    }

    @ViewBuilder private var emptyMessage: some View {
        if viewIndex == 1 {
            ContentUnavailableView("No visits yet", systemImage: "checkmark.circle",
                                   description: Text("Open a stadium and mark it as visited to see it here.").foregroundStyle(Color.quiet))
        } else {
            ContentUnavailableView("Nothing on your list yet", systemImage: "bookmark",
                                   description: Text("Open a stadium and add it to Want to visit to see it here.").foregroundStyle(Color.quiet))
        }
    }
}

struct StadiumList_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { StadiumList() }
            .environment(UserData())
    }
}
