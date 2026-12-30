import SwiftUI

/// Three steps for someone new: their club, the grounds they've been to, and their stand filling up.
///
/// Every step can be skipped. It asks for no permissions, as nothing here needs one.
struct WelcomeView: View {
    static let seenKey = "hasSeenWelcome"

    private enum Step: Hashable { case grounds, stand }

    @Environment(\.dismiss) private var dismiss
    let visitLog: VisitLog?
    @State private var path: [Step] = []
    @State private var ticked: Set<Int> = []

    /// Only for someone who hasn't used the app before.
    static func isNeeded(for userData: UserData, visits: Int, defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: seenKey) && !userData.hasChosenClub && userData.favouriteIDs.isEmpty
            && userData.wantToVisitIDs.isEmpty && visits == 0
    }

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeClub { path.append(.grounds) }
                .toolbar { skip }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .grounds:
                        WelcomeGrounds(ticked: $ticked) {
                            try visitLog?.markVisited(stadiumIDs: ticked)
                            path.append(.stand)
                        }
                        .toolbar { skip }
                    case .stand:
                        WelcomeStand(added: $ticked) { dismiss() }
                            // The grounds are saved by now.
                            .navigationBarBackButtonHidden()
                    }
                }
        }
        // However it closes, it never comes back.
        .onAppear { UserDefaults.standard.set(true, forKey: Self.seenKey) }
    }

    private var skip: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { Button("Skip") { dismiss() } }
    }
}

private struct WelcomeClub: View {
    @Environment(UserData.self) private var userData
    let next: () -> Void

    var body: some View {
        ClubPicker(title: "Welcome to Stadiums",
                   introduction: "Which club is yours? It comes first in its league, and your miles are counted from its ground.")
            .safeAreaInset(edge: .bottom) {
                Button(userData.hasChosenClub ? "Next" : "I don't have a club", action: next)
                    .buttonStyle(MainButtonStyle())
                    .padding()
                    .background(.bar)
            }
    }
}

private struct WelcomeGrounds: View {
    @Binding var ticked: Set<Int>
    let next: () throws -> Void
    @State private var searchText = ""
    @State private var isShowingError = false

    var body: some View {
        List {
            if searchText.isEmpty {
                Section { Text("Tick every ground you've visited. Dates and scores can wait.") }
            }
            GroundTicks(ticked: $ticked, searchText: $searchText)
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ground, club or town")
        .navigationTitle("Where have you been?")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(ticked.isEmpty ? "None yet" : BeenBeforeView.addTitle(ticked.count)) {
                do { try next() } catch { isShowingError = true }
            }
            .buttonStyle(MainButtonStyle())
            .padding()
            .background(.bar)
        }
        .alert("Your grounds couldn't be added", isPresented: $isShowingError) {} message: {
            Text("Nothing was changed. Please try again.")
        }
    }
}

private struct WelcomeStand: View {
    @Environment(UserData.self) private var userData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A binding, as this screen is made before anything's ticked.
    @Binding var added: Set<Int>
    let finish: () -> Void
    /// The seats filled so far.
    @State private var filled: Set<Int> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("This is your stand").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Every seat is a ground, and every row is a league. Visit a ground and its seat fills.")
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        BigNumber(value: added.count)
                        Text("of \(userData.stadiums.count) grounds").font(.title3)
                    }
                    .accessibilityElement(children: .combine)
                    Stand(visitedIDs: filled).frame(maxWidth: 640)
                }
                .card()
            }
            .padding()
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom) {
            Button("Start exploring", action: finish)
                .buttonStyle(MainButtonStyle())
                .padding()
                .background(.bar)
        }
        .task { await fill() }
    }

    /// Fills the seats a few at a time, in under a second. With Reduce Motion, they're full from the start.
    private func fill() async {
        let seats = Stand.rows(of: userData.stadiums).flatMap { $0 }.filter(added.contains)
        guard !reduceMotion, !seats.isEmpty else { return filled = added }
        let steps = min(seats.count, 20)
        for step in 1...steps {
            guard (try? await Task.sleep(for: .milliseconds(800 / steps))) != nil else { break }
            filled = Set(seats.prefix(seats.count * step / steps))
        }
        filled = added
    }
}
