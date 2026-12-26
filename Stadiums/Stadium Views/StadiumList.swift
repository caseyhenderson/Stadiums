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
        let sortedStadiums = chosenStadiums.sorted { stadium1, stadium2 in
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
        VStack {
            // Platform-specific picker style
            #if os(watchOS)
            Picker(selection: $viewIndex, label: Text("")) {
                Text("Stadiums").tag(0)
                Text("Visited").tag(1)
            }
            .pickerStyle(DefaultPickerStyle())
            #else
            Picker(selection: $viewIndex, label: Text("")) {
                Text("Stadiums").tag(0)
                Text("Visited").tag(1)
                Text("Want to visit").tag(2)
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal)
            #endif
            
            // Sort option picker
            #if os(watchOS)
            Picker(selection: $sortOption, label: Text("Sort by")) {
                ForEach(SortOption.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(DefaultPickerStyle())
            .padding(.horizontal)
            #else
            Picker(selection: $sortOption, label: Text("Sort by")) {
                ForEach(SortOption.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal)
            #endif

            if sectionedStadiums.isEmpty {
                emptyMessage
            } else {
                List {
                    ForEach(sectionedStadiums, id: \.0) { section in
                        Section(header: Text(section.0.rawValue)) {
                            ForEach(section.1, id: \.id) { stadium in
                                NavigationLink(value: stadium) {
                                    // Without the county, sorting by it looks random.
                                    SlimStadium(stadium: stadium, showsCounty: sortOption == .county)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Stadiums")
        #if os(watchOS)
        // A large title overlaps the first picker, as the pickers don't scroll with the list.
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder private var emptyMessage: some View {
        if viewIndex == 1 {
            ContentUnavailableView("No visits yet", systemImage: "checkmark.circle",
                                   description: Text("Open a stadium and mark it as visited to see it here."))
        } else {
            ContentUnavailableView("Nothing on your list yet", systemImage: "bookmark",
                                   description: Text("Open a stadium and add it to Want to visit to see it here."))
        }
    }
}

struct StadiumList_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { StadiumList() }
            .environment(UserData())
    }
}
