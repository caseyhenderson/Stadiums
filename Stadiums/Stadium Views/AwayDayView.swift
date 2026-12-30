import SwiftUI

/// Opens the planner from any screen in a `NavigationStack` that uses `opensStadiumsAndVisits`.
enum AwayDayLink: Hashable {
    case choosePlace
    case near(StartingPlace)
}

/// Chooses where the away day starts.
struct ChoosePlaceView: View {
    var body: some View {
        PlaceList(question: "Where are you starting?") { place in
            NavigationLink(value: AwayDayLink.near(place)) { PlaceLabel(place: place) }
        }
        .navigationTitle("Plan an away day")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Chooses a home town, as a sheet.
struct HomeTownPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var homeTown: HomeTown?

    var body: some View {
        NavigationStack {
            PlaceList(question: "Where do you live?") { place in
                Button {
                    homeTown = HomeTown(name: place.name, coordinates: place.coordinates)
                    dismiss()
                } label: {
                    PlaceLabel(place: place).foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Home town")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

private struct PlaceLabel: View {
    let place: StartingPlace

    var body: some View {
        VStack(alignment: .leading) {
            Text(place.name)
            if !place.detail.isEmpty { Text(place.detail).font(.subheadline).foregroundStyle(Color.quiet) }
        }
    }
}

/// Searches for a place in the app, or with Apple Maps. `row` shows each one and says what a tap does.
private struct PlaceList<Row: View>: View {
    private enum Lookup: Equatable {
        case none, searching, failed
        case found([StartingPlace])
    }

    @Environment(UserData.self) private var userData
    @State private var text = ""
    @State private var lookup = Lookup.none
    let question: String
    @ViewBuilder let row: (StartingPlace) -> Row

    var body: some View {
        let known = StartingPlace.matching(text, in: userData.stadiums)
        List {
            if !known.isEmpty {
                Section(titled: "In the app") { places(known) }
            }
            if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                Section {
                    switch lookup {
                    case .none:
                        Button("Search Apple Maps for “\(text)”", systemImage: "magnifyingglass", action: search)
                    case .searching:
                        ProgressView("Searching")
                    case .failed:
                        Text("The search didn't work. Check your connection.")
                        Button("Try again", action: search)
                    case .found(let found):
                        if found.isEmpty { Text("No places found") }
                        places(found)
                    }
                } header: {
                    Text("Other places").foregroundStyle(Color.quiet)
                } footer: {
                    Text("What you type is sent to Apple Maps only when you search.").foregroundStyle(Color.quiet)
                }
            }
        }
        .overlay {
            if text.isEmpty {
                ContentUnavailableView(question, systemImage: "mappin.and.ellipse",
                                       description: Text("Search for a town, a club or a ground.").foregroundStyle(Color.quiet))
            }
        }
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Town, club or ground")
        .onSubmit(of: .search, search)
        .onChange(of: text) { lookup = .none }
    }

    private func places(_ places: [StartingPlace]) -> some View {
        ForEach(places) { row($0) }
    }

    private func search() {
        let asked = text
        guard !asked.trimmingCharacters(in: .whitespaces).isEmpty, lookup != .searching else { return }
        lookup = .searching
        Task {
            let result: Lookup
            do { result = .found(try await PlaceSearch.places(matching: asked)) } catch { result = .failed }
            // They may have typed something else while waiting.
            if asked == text { lookup = result }
        }
    }
}

/// The grounds near a place that someone still needs.
struct NearbyGroundsView: View {
    @Environment(UserData.self) private var userData
    let start: StartingPlace
    @State private var includesVisited = false

    var body: some View {
        let miles = userData.profile.awayDayMiles
        let day = AwayDay(from: start, stadiums: userData.stadiums, visited: userData.favouriteIDs,
                          includesVisited: includesVisited, miles: miles)
        List {
            Section {
                Toggle("Include grounds you've visited", isOn: $includesVisited)
            }
            Section {
                if day.grounds.isEmpty { Text(start.stadiumID == nil ? "You've visited every ground." : "You've visited every other ground.") }
                ForEach(day.grounds) { NearbyGroundRow(ground: $0) }
            } header: {
                Text(day.isBeyondLimit ? "Nothing within \(miles) miles. The nearest are:" : "Within \(miles) miles of \(start.name)").foregroundStyle(Color.quiet)
            } footer: {
                Text("Distances are in a straight line. You can change the \(miles) miles in your profile. The app doesn't have fixtures, so check there's a match before you travel.").foregroundStyle(Color.quiet)
            }
        }
        .navigationTitle("Grounds nearby")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct NearbyGroundRow: View {
    @Environment(UserData.self) private var userData
    let ground: AwayDay.Ground

    private var stadium: Stadium { ground.stadium }
    private var distance: String {
        let miles = ground.distance.converted(to: .miles)
        // A town with one ground starts from that ground, so this would say "0 miles".
        if miles.value < 1 { return "Less than a mile" }
        // Tenths matter only between grounds that are close together.
        let decimals = miles.value < 10 ? 1 : 0
        return miles.formatted(.measurement(width: .wide, usage: .asProvided,
                                            numberFormatStyle: .number.precision(.fractionLength(0...decimals))))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: stadium) {
                VStack(alignment: .leading) {
                    Text(stadium.name).font(.headline)
                    Text(stadium.club).font(.subheadline)
                    Text(userData.isFavourite(stadium) ? "\(distance), visited" : distance).font(.subheadline).foregroundStyle(Color.quiet)
                }
                // Otherwise a long name can be cut off at the largest text sizes.
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            // Side by side if there's room.
            ViewThatFits(in: .horizontal) {
                HStack { buttons }
                VStack(alignment: .leading) { buttons }
            }
            // Without a style of their own, a tap anywhere on the row would press them all.
            .buttonStyle(.bordered)
            .controlSize(.large)
            .font(.subheadline)
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    @ViewBuilder private var buttons: some View {
        let isWanted = userData.wantsToVisit(stadium)
        Button { userData.toggleWantToVisit(stadium) } label: {
            // Not a `Label`, as a list spreads those out to line up with other rows.
            HStack(spacing: 6) {
                Image(systemName: isWanted ? "bookmark.fill" : "bookmark")
                Text("Want to visit").foregroundStyle(Color.primary)
            }
        }
        .accessibilityLabel(isWanted ? "Remove \(stadium.name) from Want to visit" : "Add \(stadium.name) to Want to visit")
        Button { stadium.openDirections() } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.turn.up.right.diamond")
                Text("Directions").foregroundStyle(Color.primary)
            }
        }
        .accessibilityLabel("Directions to \(stadium.name)")
    }
}
