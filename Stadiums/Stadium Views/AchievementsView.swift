import SwiftUI
import UniformTypeIdentifiers

/// Opens the badges, or one of them, from the profile.
enum AchievementLink: Hashable {
    case all
    case badge(String)
}

/// Every badge, with what someone has done so far.
struct AchievementsView: View {
    @Environment(UserData.self) private var userData
    @Environment(Achievements.self) private var achievements: Achievements?
    /// Fewer columns for larger text, but never wider than a phone.
    @ScaledMetric(relativeTo: .subheadline) private var column = 145

    var body: some View {
        ScrollView {
            if let achievements {
                VStack(alignment: .leading, spacing: 24) {
                    totals(achievements.journey)
                    ForEach(Achievement.Group.allCases, id: \.self) { group in
                        section(group, badges: achievements.all.filter { $0.group == group }, earned: achievements.earned)
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func totals(_ journey: Journey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your journey").font(.headline).accessibilityAddTraits(.isHeader)
            total("Grounds", journey.grounds)
            if let miles = journey.miles {
                let unit = userData.profile.distanceUnit
                total("\(unit.name), estimated", Int(unit.value(of: Measurement(value: Double(miles), unit: .miles))))
            }
            if journey.goals > 0 { total("Goals seen", journey.goals) }
            if journey.seasons > 0 { total("Seasons", journey.seasons) }
            Group {
                if let home = userData.home {
                    Text("Distances are there and back in a straight line from \(home.name). You can change your home town in Settings.")
                } else {
                    Text("To count your miles, choose a home town or club in Settings.")
                }
            }
            .font(.footnote)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
    }

    /// The usual grey for a value is too faint on this background.
    private func total(_ name: String, _ value: Int) -> some View {
        LabeledContent(name) { Text(value, format: .number).foregroundStyle(Color.primary) }
    }

    private func section(_ group: Achievement.Group, badges: [Achievement], earned: [String: Date]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(group.rawValue).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(column, 300)), spacing: 16, alignment: .top)], spacing: 20) {
                ForEach(badges) { badge in
                    NavigationLink(value: AchievementLink.badge(badge.id)) { BadgeCell(badge: badge, earned: earned[badge.id]) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// A badge in the grid. One that isn't earned yet is grey and shows how far there is to go.
private struct BadgeCell: View {
    let badge: Achievement
    let earned: Date?

    var body: some View {
        VStack(spacing: 6) {
            BadgePictureView(badge: badge, isEarned: earned != nil).frame(width: 88, height: 88)
            Text(badge.name).font(.subheadline.bold())
            Text(badge.goal).font(.caption)
            if let earned {
                Text(earned, format: .dateTime.day().month(.abbreviated).year()).font(.caption)
            } else {
                ProgressView(value: Double(min(badge.progress, badge.target)), total: Double(badge.target)).frame(maxWidth: 100)
                Text(badge.progressText).font(.caption)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.name), \(badge.goal)")
        .accessibilityValue(earned.map { "Earned \($0.formatted(date: .long, time: .omitted))" } ?? "Not earned yet, \(badge.progressText)")
    }
}

extension Achievement {
    /// "31 of 50".
    var progressText: String { "\(min(progress, target).formatted()) of \(target.formatted())" }
}

private extension Achievement.Group {
    var symbol: String {
        switch self {
        case .grounds: "sportscourt.fill"
        case .leagues: "trophy.fill"
        case .miles: "car.fill"
        case .matches: "soccerball"
        }
    }
}

/// The app's badge, with a symbol for its group. The Mighty Rovers has a drawing of its own.
struct BadgePictureView: View {
    let badge: Achievement
    var isEarned = true

    var body: some View {
        Group {
            if badge.id == Achievement.mightyRovers { ShieldAndAxes() } else { standard }
        }
        .grayscale(isEarned ? 0 : 1)
        .opacity(isEarned ? 1 : 0.45)
        .accessibilityHidden(true)
    }

    private var standard: some View {
        GeometryReader { space in
            let side = min(space.size.width, space.size.height)
            VisitedBadge()
                .frame(width: 300, height: 300)
                .scaleEffect(side / 300)
                .frame(width: side, height: side)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: badge.group.symbol)
                        .font(.system(size: side * 0.17))
                        .foregroundStyle(.white)
                        .frame(width: side * 0.34, height: side * 0.34)
                        .background(Color(red: 0.05, green: 0.35, blue: 0.22), in: .circle)
                        // Shows it against the green of a shared picture.
                        .overlay { Circle().strokeBorder(.white, lineWidth: side * 0.015) }
                        .accessibilityHidden(true)
                }
        }
    }
}

/// One badge, with a picture to share once it's earned.
struct AchievementDetail: View {
    @Environment(UserData.self) private var userData
    @Environment(Achievements.self) private var achievements: Achievements?
    let id: String
    @State private var picture: BadgePicture?

    var body: some View {
        ScrollView {
            if let achievements, let badge = achievements.all.first(where: { $0.id == id }) {
                let earned = achievements.earned[id]
                VStack(spacing: 16) {
                    BadgePictureView(badge: badge, isEarned: earned != nil).frame(width: 200, height: 200)
                    Text(badge.name).font(.title.bold())
                    Text(badge.goal).font(.title3)
                    if let earned {
                        Text("Earned \(earned.formatted(date: .long, time: .omitted))")
                        if let picture {
                            ShareLink(item: picture, preview: SharePreview(badge.name, image: picture.image)) {
                                Label("Share badge", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.pitchFill)
                            .controlSize(.large)
                        }
                    } else {
                        ProgressView(value: Double(min(badge.progress, badge.target)), total: Double(badge.target)).frame(maxWidth: 240)
                        Text(badge.progressText)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding()
                .task(id: earned) {
                    picture = earned.flatMap { BadgePicture(badge, earned: $0, journey: achievements.journey, unit: userData.profile.distanceUnit) }
                }
            }
        }
        .navigationTitle("Badge")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The finished picture, as a file any app can take.
struct BadgePicture: Transferable {
    let image: Image
    let png: Data

    /// Draws the card at 1080 by 1350, a size that social apps show in full.
    @MainActor init?(_ badge: Achievement, earned: Date, journey: Journey, unit: DistanceUnit = .miles) {
        let renderer = ImageRenderer(content: BadgeCard(badge: badge, earned: earned, journey: journey, unit: unit))
        renderer.scale = 3
        guard let drawn = renderer.uiImage, let png = drawn.pngData() else { return nil }
        image = Image(uiImage: drawn)
        self.png = png
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("My badge.png")
    }
}

/// What's in the picture. It never shows notes, people or the home town.
private struct BadgeCard: View {
    let badge: Achievement
    let earned: Date
    let journey: Journey
    let unit: DistanceUnit

    var body: some View {
        VStack(spacing: 12) {
            BadgePictureView(badge: badge).frame(width: 170, height: 170)
            Text(badge.name).font(.system(size: 32, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
            Text(badge.goal).font(.title3)
            Text(earned, format: .dateTime.day().month(.wide).year()).font(.subheadline)
            Spacer(minLength: 0)
            Text(totals).font(.headline)
            Label("Stadiums", systemImage: "sportscourt.fill").font(.subheadline)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 360, height: 450)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(red: 0.05, green: 0.42, blue: 0.24), Color(red: 0.02, green: 0.22, blue: 0.16)],
                                   startPoint: .top, endPoint: .bottom))
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
    }

    private var totals: String {
        let grounds = "\(journey.grounds.formatted()) \(journey.grounds == 1 ? "ground" : "grounds")"
        guard let miles = journey.miles, miles > 0 else { return grounds }
        return "\(grounds), about \(unit.text(miles: miles))"
    }
}

/// A short message when someone earns a badge. It goes by itself, and the badge is always in the profile.
struct BadgeBanner: View {
    let badges: [Achievement]
    let open: () -> Void
    let close: () -> Void

    private var title: String { badges.count == 1 ? badges[0].name : "\(badges.count) new badges" }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                BadgePictureView(badge: badges[0]).frame(width: 44, height: 44)
                VStack(alignment: .leading) {
                    Text(badges.count == 1 ? "New badge" : "Well done").font(.caption)
                    Text(title).font(.headline)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(.regularMaterial, in: .rect(cornerRadius: 20))
            .shadow(radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New badge: \(title)")
        .feel(.success, from: .standard, trigger: badges.map(\.id))
        .task(id: badges.map(\.id)) {
            AccessibilityNotification.Announcement("New badge: \(title)").post()
            guard (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            close()
        }
    }
}
