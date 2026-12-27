import SwiftUI

struct FanProfileSummary: View {
    @Environment(UserData.self) var userData
    @Environment(StadiumAlerts.self) var stadiumAlerts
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
                    
                    Text("Notifications: \(stadiumAlerts.status.rawValue)")
                    if stadiumAlerts.status == .on && userData.wantToVisit.isEmpty {
                        Text("Add stadiums you want to visit")
                            .foregroundColor(.secondary)
                    }
                    Text("Favourite club: \(userData.favouriteClub.name)")
                }
                .padding(.horizontal)

                CloudSyncSection()

                // Overall Progress Section
                VStack(alignment: .leading) {
                    Text("Overall Progress")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 15) {
                            viewEvaluator(numberOfFavs: userData.favourites.count, total: userData.stadiums.count)
                        }
                        .padding()
                    }
                }
                
                // League Progress Section
                VStack(alignment: .leading, spacing: 5) {
                    Text("League Progress")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal)
                    
                    // League Completion Badges
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 15) {
                            ForEach(leagueProgress, id: \.category) { progress in
                                if progress.isComplete {
                                    StadBadge(name: getLeagueCompletionBadge(for: progress.category))
                                }
                            }
                        }
                        .padding()
                    }
                    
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
                                        .foregroundColor(.secondary)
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
            return .green
        case .leaguetwo:
            return .orange
        case .international:
            return .red
        }
    }
    
    private func getLeagueCompletionBadge(for category: Stadium.Category) -> String {
        switch category {
        case .premierleague:
            return "Premier Collector! (All Premier League Stadiums) 🏆"
        case .championship:
            return "Championship Champion! (All Championship Stadiums) 🏆"
        case .leagueone:
            return "League One Legend! (All League One Stadiums) 🏆"
        case .leaguetwo:
            return "League Two Leader! (All League Two Stadiums) 🏆"
        case .international:
            return "International Icon! (All International Venues) 🏆"
        }
    }
    
    func viewEvaluator(numberOfFavs: Int, total: Int) -> AnyView {
        if total > 0 && numberOfFavs == total { return AnyView(StadBadge(name: "Champion! All Stadiums complete!")) }
        switch numberOfFavs {
        case 0: return AnyView(StadBadge(name: "Getting started!"))
        case 1...9: return AnyView(StadBadge(name: "The Journey Begins (1+ Stadiums)"))
        case 10...19: return AnyView(StadBadge(name: "Home and Away (10+ Stadiums)"))
        case 20...29: return AnyView(StadBadge(name: "Twenty's Plenty! (20+ Stadiums)"))
        case 30...39: return AnyView(StadBadge(name: "Groundhopper (30+ Stadiums)!"))
        case 40...49: return AnyView(StadBadge(name: "Seasoned Away Fan (40+ Stadiums)"))
        case 50...59: return AnyView(StadBadge(name: "This is Why We Follow (50+ Stadiums)"))
        case 60...69: return AnyView(StadBadge(name: "Up and Down the Land (60+ Stadiums)"))
        case 70...79: return AnyView(StadBadge(name: "Let's All Have a Disco (70+ Stadiums)"))
        case 80...89: return AnyView(StadBadge(name: "By Far The Greatest Team (The Stadiums App has Ever Seen?) (80+ Stadiums!)"))
        case 90...: return AnyView(StadBadge(name: "Everywhere We Go! (90+ Stadiums!)"))
        default: return AnyView(StadBadge(name: "Achievement in progress."))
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
    var color: Color = .blue
    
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
