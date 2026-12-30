import SwiftUI

struct FanProfileSummary: View {
    @Environment(UserData.self) var userData
    @Environment(StadiumAlerts.self) var stadiumAlerts
    @Environment(Achievements.self) private var achievements: Achievements?
    var profile: Profile
    
    private var leagueProgress: [LeagueProgress] {
        let favorites = userData.favourites
        
        return Stadium.Category.allCases.map { category in
            let stadiumsInLeague = userData.stadiums.filter { $0.category == category }
            let completedInLeague = favorites.filter { $0.category == category }
            
            return LeagueProgress(
                category: category,
                completed: completedInLeague.count,
                total: stadiumsInLeague.count
            )
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Profile Header
                VStack(alignment: .leading, spacing: 8) {
                    Text(profile.fanname)
                        .bold()
                        .font(.title)
                    
                    if stadiumAlerts.isAvailable {
                        Text("Notifications: \(stadiumAlerts.status.rawValue)")
                    }
                    if stadiumAlerts.status == .on && userData.wantToVisit.isEmpty {
                        Text("Add stadiums you want to visit")
                            .foregroundStyle(Color.quiet)
                    }
                    Text("Favourite club: \(userData.favouriteClub.name)")
                }
                .padding(.horizontal)

                CloudSyncSection()

                // Achievements Section
                if let achievements {
                    VStack(alignment: .leading) {
                        Text("Achievements")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal)

                        if achievements.earnedBadges.isEmpty {
                            Text("Mark a ground as visited to earn your first badge.").padding(.horizontal)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 15) {
                                    ForEach(achievements.earnedBadges.prefix(5)) { badge in
                                        NavigationLink(value: AchievementLink.badge(badge.id)) { StadBadge(badge: badge) }
                                            .buttonStyle(.plain)
                                    }
                                }
                                .padding()
                            }
                        }

                        NavigationLink(value: AchievementLink.all) {
                            Label("All badges, \(achievements.earnedBadges.count) of \(achievements.all.count) earned", systemImage: "medal")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .padding(.horizontal)
                    }
                }

                // League Progress Section
                VStack(alignment: .leading, spacing: 5) {
                    Text("League Progress")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal)
                    
                    // League Progress Bars
                    VStack(spacing: 15) {
                        ForEach(leagueProgress, id: \.category) { progress in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(progress.category.rawValue)
                                        .font(.subheadline)
                                    Spacer()
                                    Text(progress.description)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.quiet)
                                }
                                
                                CustomProgressBar(
                                    value: Double(progress.completed),
                                    total: Double(progress.total),
                                    color: getColorForLeague(progress.category)
                                )
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
    }
    
    private func getColorForLeague(_ category: Stadium.Category) -> Color {
        switch category {
        case .premierleague:
            return .purple
        case .championship:
            return .blue
        case .leagueone:
            return .pitch
        case .leaguetwo:
            return .amber
        case .international:
            return .red
        }
    }
}

struct LeagueProgress {
    let category: Stadium.Category
    let completed: Int
    let total: Int
    
    var isComplete: Bool {
        return total > 0 && completed == total
    }
    
    var description: String {
        return "\(completed) of \(total)"
    }
}

struct CustomProgressBar: View {
    let value: Double
    let total: Double
    var color: Color = .pitch
    
    private var percentage: Double {
        total > 0 ? min(max(value / total, 0.0), 1.0) : 0
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle()
                    .frame(width: geometry.size.width, height: 8)
                    .opacity(0.3)
                    .foregroundColor(Color.gray)
                
                Rectangle()
                    .frame(width: CGFloat(percentage) * geometry.size.width, height: 8)
                    .foregroundColor(color)
                    .animation(.linear, value: percentage)
            }
            .cornerRadius(4)
        }
        .frame(height: 8)
    }
}

struct FanProfileSummary_Previews: PreviewProvider {
    static var previews: some View {
        FanProfileSummary(profile: Profile.default)
            .environment(UserData())
            .environment(StadiumAlerts())
    }
}
