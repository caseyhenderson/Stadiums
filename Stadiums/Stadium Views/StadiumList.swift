import SwiftUI

// Define sorting options
enum SortOption: String, CaseIterable {
    case name = "Name A-Z"
    case club = "Club A-Z"
    case county = "County"
}

struct StadiumList<DetailView: View>: View {
    @EnvironmentObject var userData: UserData
    @State private var viewIndex = 0
    @State private var sortOption = SortOption.name
    /// The stadiums listed when one was opened. Without this, marking a stadium as visited would remove its row
    /// from "Want to visit", and SwiftUI closes a screen when the row that opened it goes.
    @State private var stadiumsWhileOpen: [Stadium]?
    
    var stadiums = [Stadium]()
    let detailViewProducer: (Stadium) -> DetailView
    
    private var chosenStadiums: [Stadium] {
        switch viewIndex {
        case 1: return userData.favourites
        case 2: return userData.wantToVisit
        default: return userData.stadiums
        }
    }

    // Computed property to get sorted and sectioned stadiums
    private var sectionedStadiums: [(Stadium.Category, [Stadium])] {
        let stadiumsToUse = stadiumsWhileOpen ?? chosenStadiums
        
        // Sort stadiums based on selected option
        let sortedStadiums = stadiumsToUse.sorted { stadium1, stadium2 in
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

            // Sectioned list
            List {
                ForEach(sectionedStadiums, id: \.0) { section in
                    Section(header: Text(section.0.rawValue)) {
                        ForEach(section.1, id: \.id) { stadium in
                            NavigationLink(
                                // watchOS doesn't pass shared data on to a new screen, so do it here.
                                destination: detailViewProducer(stadium).environmentObject(userData)
                            ) {
                                SlimStadium(stadium: stadium)
                            }
                        }
                    }
                }
            }
        }
        .onDisappear { stadiumsWhileOpen = chosenStadiums }
        .onAppear { stadiumsWhileOpen = nil }
    }
}

#if os(watchOS)
typealias PreviewDetailView = WatchStadiumDetail
#else
typealias PreviewDetailView = StadiumDetail
#endif

struct StadiumList_Previews: PreviewProvider {
    static var previews: some View {
        StadiumList { PreviewDetailView(stadium: $0) }
            .environmentObject(UserData())
    }
}
