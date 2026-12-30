import Charts
import SwiftUI
import UniformTypeIdentifiers

/// Opens the recap from the journal.
struct RecapLink: Hashable {}

/// A season in numbers, and a picture of it to share.
struct SeasonRecapView: View {
    @Environment(UserData.self) private var userData
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    /// Empty until someone chooses, which means the latest.
    @State private var chosenSeason = ""
    @State private var photoID: UUID?
    @State private var picture: RecapPicture?

    /// The picture is made again when any of this changes.
    private struct Contents: Equatable {
        var recap: SeasonRecap?
        var photoID: UUID?
    }

    var body: some View {
        let visits = visitLog?.visits ?? []
        let seasons = SeasonRecap.seasons(in: visits)
        let season = seasons.contains(chosenSeason) ? chosenSeason : seasons.first ?? ""
        let recap = SeasonRecap(season: season, in: visits)
        let photos = visits.filter { $0.season == season }.flatMap(\.sortedPhotos)
        List {
            if let recap {
                if seasons.count > 1 {
                    Picker("Season", selection: Binding(get: { season }, set: { chosenSeason = $0; photoID = nil })) {
                        ForEach(seasons, id: \.self) { Text($0).tag($0) }
                    }
                }
                numbers(recap, undated: visits.count { $0.date == nil })
                Section(titled: "Visits by month") { MonthChart(months: recap.months).padding(.vertical, 8) }
                if !photos.isEmpty { choice(of: photos) }
                share(recap)
            }
        }
        .overlay {
            if recap == nil {
                ContentUnavailableView("No visits with a date", systemImage: "calendar",
                                       description: Text("Add a date to a visit to see your season.").foregroundStyle(Color.quiet))
            }
        }
        .navigationTitle("Season recap")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Contents(recap: recap, photoID: photoID)) {
            let photo = photos.first { $0.id == photoID }
            picture = recap.flatMap { recap in
                RecapPicture(recap, photo: photo.flatMap { VisitPhotoStore.image($0.id, data: $0.data, longestSide: 2048) })
            }
        }
    }

    private func numbers(_ recap: SeasonRecap, undated: Int) -> some View {
        Section {
            LabeledContent("Visits", value: recap.visits, format: .number)
            LabeledContent("Grounds", value: recap.grounds, format: .number)
            LabeledContent("New grounds", value: recap.newGrounds, format: .number)
            if recap.matchesWithScores > 0 {
                LabeledContent("Goals seen", value: recap.goals, format: .number)
            }
            if let win = recap.biggestWin { LabeledContent("Biggest win", value: win) }
            if let team = recap.mostSeenText { LabeledContent("Most seen", value: team) }
        } header: {
            Text(recap.season).foregroundStyle(Color.quiet)
        } footer: {
            Group {
                if undated > 0 {
                    Text("\(SeasonRecap.count(undated, "visit has", "visits have")) no date, so \(undated == 1 ? "it isn't" : "they aren't") in any season.")
                }
            }
            .foregroundStyle(Color.quiet)
        }
    }

    private func choice(of photos: [VisitPhoto]) -> some View {
        Section {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        let isChosen = photo.id == photoID
                        Button { photoID = isChosen ? nil : photo.id } label: {
                            VisitThumbnail(id: photo.id, data: photo.data, side: 88)
                                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.pitch, lineWidth: isChosen ? 4 : 0) }
                                .overlay(alignment: .bottomTrailing) {
                                    if isChosen {
                                        Image(systemName: "checkmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, Color.pitchFill)
                                            .padding(6)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
            }
        } header: {
            Text("Photo for your picture").foregroundStyle(Color.quiet)
        } footer: {
            Text("Optional. Tap one to add it, or tap it again to leave it out.").foregroundStyle(Color.quiet)
        }
    }

    private func share(_ recap: SeasonRecap) -> some View {
        Section {
            if let picture {
                picture.image
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 12))
                    .frame(maxWidth: 360)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("The picture you'll share, with the numbers above")
                ShareLink(item: picture, preview: SharePreview("My \(recap.season) season", image: picture.image)) {
                    Label("Share picture", systemImage: "square.and.arrow.up")
                }
            }
        } header: {
            Text("Share").foregroundStyle(Color.quiet)
        } footer: {
            Text("Your notes and the people you went with are never included.").foregroundStyle(Color.quiet)
        }
    }
}

private struct MonthChart: View {
    let months: [Int]

    var body: some View {
        let letters = SeasonRecap.monthNames(\.veryShortStandaloneMonthSymbols)
        let names = SeasonRecap.monthNames(\.standaloneMonthSymbols)
        let step = max(1, Int((Double(months.max() ?? 0) / 4).rounded(.up)))
        // Full names, as the letters repeat: June and July would share a bar.
        Chart(Array(months.enumerated()), id: \.offset) { month, visits in
            BarMark(x: .value("Month", names[month]), y: .value("Visits", visits), width: .ratio(0.7))
                .cornerRadius(3)
                .accessibilityLabel(names[month])
                .accessibilityValue(SeasonRecap.count(visits, "visit", "visits"))
        }
        .chartXScale(domain: names)
        .chartXAxis {
            AxisMarks(values: names) { mark in
                AxisValueLabel { Text(letters[mark.index]) }
            }
        }
        .chartYAxis { AxisMarks(values: .stride(by: Double(step))) }
        .frame(height: 160)
        // Twelve letters have to fit across the screen. VoiceOver reads the full names.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// The finished picture, as a file any app can take.
struct RecapPicture: Transferable {
    let image: Image
    let png: Data

    /// Draws the card at 1080 by 1350, a size that social apps show in full.
    @MainActor init?(_ recap: SeasonRecap, photo: CGImage?) {
        let renderer = ImageRenderer(content: RecapCard(recap: recap, photo: photo))
        renderer.scale = 3
        guard let drawn = renderer.uiImage, let png = drawn.pngData() else { return nil }
        image = Image(uiImage: drawn)
        self.png = png
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("My season.png")
    }
}

/// What's in the picture. It looks the same whatever the person's text size or dark mode setting.
private struct RecapCard: View {
    let recap: SeasonRecap
    let photo: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo {
                Color.clear
                    .overlay { Image(decorative: photo, scale: 1).resizable().scaledToFill() }
                    .frame(height: 160)
                    .clipped()
            }
            VStack(alignment: .leading, spacing: photo == nil ? 14 : 10) {
                if photo == nil {
                    VStack(alignment: .leading) {
                        Text("My season").font(.title3)
                        Text(recap.season).font(.system(size: 54, weight: .bold))
                    }
                } else {
                    Text("My \(recap.season) season").font(.system(size: 30, weight: .bold))
                }
                HStack(alignment: .top) {
                    number(recap.visits, recap.visits == 1 ? "visit" : "visits")
                    number(recap.grounds, recap.grounds == 1 ? "ground" : "grounds")
                    number(recap.newGrounds, "new")
                    if recap.matchesWithScores > 0 { number(recap.goals, recap.goals == 1 ? "goal" : "goals") }
                }
                if let win = recap.biggestWin { line("Biggest win", win, lines: photo == nil ? 2 : 1) }
                if let team = recap.mostSeenText { line("Most seen", team, lines: 2) }
                Spacer(minLength: 0)
                Label("Stadiums", systemImage: "sportscourt.fill").font(.headline)
            }
            .padding(24)
        }
        .frame(width: 360, height: 450)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(red: 0.05, green: 0.42, blue: 0.24), Color(red: 0.02, green: 0.22, blue: 0.16)],
                                   startPoint: .top, endPoint: .bottom))
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
    }

    private func number(_ value: Int, _ name: String) -> some View {
        VStack(alignment: .leading) {
            Text(value, format: .number).font(.system(size: 34, weight: .bold)).minimumScaleFactor(0.5)
            Text(name).font(.subheadline)
        }
        .lineLimit(1)
        // Keeps its height, so only a number too wide for its column is made smaller.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ title: String, _ value: String, lines: Int) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption)
            Text(value).font(.headline).lineLimit(lines).minimumScaleFactor(0.5)
        }
    }
}
