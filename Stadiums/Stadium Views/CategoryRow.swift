// 'CategoryRow.swift'
// One league on Home: its name, and how many of its grounds have been visited. Tapping it opens the league's grounds.

import SwiftUI

struct LeagueRow: View {
    @Environment(UserData.self) private var userData
    let league: Stadium.Category

    var body: some View {
        let grounds = userData.stadiums.filter { $0.category == league }
        let visited = grounds.filter(userData.isFavourite).count
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                // Side by side if there's room.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { name; Spacer(); count(visited, of: grounds.count) }
                    VStack(alignment: .leading, spacing: 2) { name; count(visited, of: grounds.count) }
                }
                CustomProgressBar(value: Double(visited), total: Double(grounds.count)).accessibilityHidden(true)
            }
            Image(systemName: "chevron.forward").foregroundStyle(Color.quiet).accessibilityHidden(true)
        }
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var name: some View { Text(league.rawValue).font(.headline) }

    private func count(_ visited: Int, of total: Int) -> some View {
        Text("\(visited) of \(total)").font(.subheadline).monospacedDigit().foregroundStyle(Color.quiet)
    }
}

#Preview { LeagueRow(league: .premierleague).padding().environment(UserData()) }
