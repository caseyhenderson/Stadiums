import SwiftUI

/// Every ground with a tick box, for adding years of visits at once. Dates and scores can wait.
struct GroundTicks: View {
    @Environment(UserData.self) private var userData
    @Binding var ticked: Set<Int>
    @Binding var searchText: String

    var body: some View {
        ForEach(Stadium.Category.allCases, id: \.self) { league in
            let grounds = userData.stadiums.filter { $0.category == league && $0.matches(searchText) }.sorted { $0.name < $1.name }
            if !grounds.isEmpty {
                Section(titled: league.rawValue) { ForEach(grounds) { row($0) } }
            }
        }
    }

    private func row(_ stadium: Stadium) -> some View {
        let isAdded = userData.isFavourite(stadium), isTicked = isAdded || ticked.contains(stadium.id)
        return Button {
            if ticked.remove(stadium.id) == nil { ticked.insert(stadium.id) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stadium.name).font(.headline).foregroundStyle(Color.primary)
                    Text(Club.shortName(stadium.club) + (isAdded ? ", already visited" : "")).font(.subheadline).foregroundStyle(Color.quiet)
                }
                Spacer(minLength: 0)
                Image(systemName: isTicked ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
                    .foregroundStyle(isTicked ? Color.pitch : Color.quiet)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .disabled(isAdded)
        .accessibilityAddTraits(isTicked ? .isSelected : [])
    }
}

/// Adds the grounds someone has been to already, opened from Home, the Journal or Settings.
struct BeenBeforeView: View {
    @Environment(\.dismiss) private var dismiss
    let visitLog: VisitLog
    @State private var ticked: Set<Int> = []
    @State private var searchText = ""
    @State private var isFindingPhotos = false
    @State private var isShowingError = false

    var body: some View {
        NavigationStack {
            List {
                if searchText.isEmpty {
                    Section {
                        Text("Tick every ground you've visited. Dates and scores can wait.")
                        Button("Look through my photos", systemImage: "photo.on.rectangle.angled") { isFindingPhotos = true }
                    }
                }
                GroundTicks(ticked: $ticked, searchText: $searchText)
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ground, club or town")
            .navigationTitle("Where have you been?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button(Self.addTitle(ticked.count), action: add)
                    .buttonStyle(MainButtonStyle())
                    .disabled(ticked.isEmpty)
                    .padding()
                    .background(.bar)
            }
        }
        .sheet(isPresented: $isFindingPhotos) { PastVisitsView(visitLog: visitLog) }
        .alert("Your grounds couldn't be added", isPresented: $isShowingError) {} message: {
            Text("Nothing was changed. Please try again.")
        }
    }

    static func addTitle(_ count: Int) -> String {
        count == 0 ? "Choose some grounds" : count == 1 ? "Add 1 ground" : "Add \(count) grounds"
    }

    private func add() {
        do {
            try visitLog.markVisited(stadiumIDs: ticked)
            dismiss()
        } catch {
            isShowingError = true
        }
    }
}
