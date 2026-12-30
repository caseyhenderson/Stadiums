import PhotosUI
import SwiftUI

/// Suggests past visits from the photo library, and adds the ones the person chooses.
struct PastVisitsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(UserData.self) private var userData
    let visitLog: VisitLog
    @State private var search = PastVisitsView.makeSearch()
    /// Goes up to search again.
    @State private var searches = 0
    @State private var chosen: Set<String> = []
    @State private var isShowingError = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Past visits")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    if !search.suggestions.isEmpty {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Add visits", action: add).disabled(chosen.isEmpty)
                        }
                    }
                }
        }
        // Closing the screen cancels the search.
        .task(id: searches) { await search.start(stadiums: userData.stadiums, logged: visitLog.loggedDays) }
        .alert("Your visits couldn't be added", isPresented: $isShowingError) {} message: {
            Text("Nothing was changed. Please try again.")
        }
    }

    @ViewBuilder private var content: some View {
        switch search.state {
        case .notStarted:
            ProgressView()
        case .searching(let share):
            ProgressView(value: share) { Text("Looking through your photos…") }
                .padding()
        case .refused:
            ContentUnavailableView {
                Label("Stadiums can't see your photos", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("To find past visits, allow access to your photos in Settings. You can still log visits yourself, and add photos to them, without it.").foregroundStyle(Color.quiet)
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        case .finished where search.suggestions.isEmpty:
            ContentUnavailableView {
                Label("No past visits found", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text(search.isLimited ? "Only the photos you've chosen to share were searched."
                     : "Visits you've already logged, and photos without a location, aren't shown.").foregroundStyle(Color.quiet)
            } actions: {
                if search.isLimited { choosePhotosButton }
            }
        case .finished:
            list
        }
    }

    private var list: some View {
        let names = Dictionary(uniqueKeysWithValues: userData.stadiums.map { ($0.id, $0.name) })
        let likely = search.suggestions.filter { !$0.isOftenNearby }
        let nearby = search.suggestions.filter(\.isOftenNearby)
        return List {
            if search.isLimited {
                Section {
                    Text("Only the photos you've chosen to share were searched.")
                    choosePhotosButton
                }
            }
            if !likely.isEmpty {
                Section {
                    rows(likely, names: names)
                } header: {
                    Text("Photos near a ground").foregroundStyle(Color.quiet)
                } footer: {
                    Text("Choose the days you visited. \(ProcessInfo.isOnMac ? "Right-click" : "Swipe left on") any that weren't visits to hide them.").foregroundStyle(Color.quiet)
                }
            }
            if !nearby.isEmpty {
                Section {
                    rows(nearby, names: names)
                } header: {
                    Text("You're often near here").foregroundStyle(Color.quiet)
                } footer: {
                    Text("You've taken photos near these grounds on many days, so some may not be visits.").foregroundStyle(Color.quiet)
                }
            }
        }
    }

    private func rows(_ visits: [PastVisit], names: [Int: String]) -> some View {
        ForEach(visits) { visit in
            let isChosen = chosen.contains(visit.id)
            Button {
                if isChosen { chosen.remove(visit.id) } else { chosen.insert(visit.id) }
            } label: {
                PastVisitRow(visit: visit, name: names[visit.stadiumID] ?? Visit.formerStadium, isChosen: isChosen, source: search.source)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .swipeActions {
                // Not a delete, as nothing is lost, but red shows it goes away.
                Button("Not a visit") { hide(visit) }.tint(.red)
            }
            // For a mouse, which can't easily swipe.
            .contextMenu {
                Button("Not a visit", systemImage: "eye.slash") { hide(visit) }
            }
        }
    }

    private func hide(_ visit: PastVisit) {
        chosen.remove(visit.id)
        withAnimation { search.hide(visit) }
    }

    private var choosePhotosButton: some View {
        Button("Choose more photos") {
            guard let screen = Self.topScreen else { return }
            Task {
                _ = await PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: screen)
                searches += 1
            }
        }
    }

    /// The system's photo chooser is still a UIKit screen, so it needs one to open from.
    private static var topScreen: UIViewController? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    private func add() {
        do {
            try visitLog.addPastVisits(search.suggestions.filter { chosen.contains($0.id) })
            dismiss()
        } catch {
            isShowingError = true
        }
    }

    private static func makeSearch() -> PastVisitSearch {
        #if DEBUG
        // The UI tests can't rely on what's in a simulator's library.
        if let answer = UserDefaults.standard.string(forKey: "pretendPhotos") {
            return PastVisitSearch(source: PretendPhotos(answer: answer), defaults: PretendPhotos.defaults)
        }
        #endif
        return PastVisitSearch()
    }
}

private struct PastVisitRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let visit: PastVisit
    let name: String
    let isChosen: Bool
    let source: any PhotoSource

    var body: some View {
        HStack {
            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.quiet))
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(name).font(.headline)
                Text("\(visit.date.formatted(date: .long, time: .omitted)) · \(visit.photoIDs.count == 1 ? "1 photo" : "\(visit.photoIDs.count) photos")")
                    .font(.subheadline)
                HStack {
                    // Spread through the day, so they're not all of the same moment.
                    ForEach(Self.examples(from: visit.photoIDs, count: textSize.isAccessibilitySize ? 2 : 4), id: \.self) { id in
                        LibraryThumbnail(id: id, source: source)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func examples(from ids: [String], count: Int) -> [String] {
        guard ids.count > count else { return ids }
        return (0..<count).map { ids[$0 * (ids.count - 1) / (count - 1)] }
    }
}

private struct LibraryThumbnail: View {
    @Environment(\.displayScale) private var scale
    let id: String
    let source: any PhotoSource
    @State private var image: UIImage?
    private let side: CGFloat = 56

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                // The box doesn't grow with the text, so the icon mustn't either.
                Image(systemName: "photo").font(.system(size: 20)).foregroundStyle(Color.quiet)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)
        .task {
            for await better in source.thumbnails(id, side: side * scale) { image = better }
        }
    }
}

#if DEBUG
/// Made-up photos for the UI tests: three at Anfield, one at Dean Court, and eleven days at Wembley.
private struct PretendPhotos: PhotoSource {
    /// "all", "some", "none" for an empty library, or "refused".
    let answer: String

    /// Starts empty each time the app is opened, so tests don't affect each other.
    @MainActor static let defaults: UserDefaults = {
        let name = "PretendPhotos"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()

    func access() -> PhotoAccess { .notAsked }
    func requestAccess() async -> PhotoAccess { answer == "refused" ? .refused : answer == "some" ? .some : .all }
    func thumbnails(_ id: String, side: CGFloat) -> AsyncStream<UIImage> { AsyncStream { $0.finish() } }

    func read(_ receive: ([PhotoPlace], Double) -> Void) throws {
        guard answer != "none" else { return }
        func photos(_ stadiumID: Int, _ times: [String]) -> [PhotoPlace] {
            guard let place = stadiumData.first(where: { $0.id == stadiumID })?.coordinates else { return [] }
            return times.compactMap { time in
                (try? Date(time, strategy: .iso8601)).map {
                    PhotoPlace(id: "\(stadiumID) \(time)", date: $0, latitude: place.latitude, longitude: place.longitude)
                }
            }
        }
        receive(photos(1083, ["2022-03-12T14:00:00Z", "2022-03-12T15:00:00Z", "2022-03-12T16:00:00Z"]), 0.3)
        receive(photos(1074, ["2023-04-01T14:00:00Z"]), 0.6)
        let wembley = stadiumData.first { $0.category == .international }?.id ?? 0
        receive(photos(wembley, (10...20).map { "2021-06-\($0)T14:00:00Z" }), 1)
    }
}
#endif
