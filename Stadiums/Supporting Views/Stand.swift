import SwiftUI

/// Every ground is a seat, and every league is a row. A seat fills when its ground is visited.
///
/// Each ground always has the same seat, so people can learn where theirs are. Visited seats are solid, and grounds on
/// Want to visit are outlined, so the picture never depends on colour alone.
struct Stand: View {
    @Environment(UserData.self) private var userData
    @Environment(\.colorSchemeContrast) private var contrast
    /// The ground just added, which gets a ring around its seat.
    var newestID: Int?
    /// Visited grounds to show, instead of all of them. For filling the stand bit by bit.
    var visitedIDs: Set<Int>?

    var body: some View {
        let visited = visitedIDs ?? userData.favouriteIDs
        let rows = Self.rows(of: userData.stadiums)
        // A `Canvas` draws all the seats at once, which is lighter than a view for each.
        Canvas { context, size in
            for seat in Self.seats(in: rows, size: size) {
                let shape = Path(roundedRect: seat.frame, cornerRadii: RectangleCornerRadii(
                    topLeading: seat.frame.width * 0.4, bottomLeading: 2, bottomTrailing: 2, topTrailing: seat.frame.width * 0.4))
                if visited.contains(seat.id) {
                    context.fill(shape, with: .color(.pitch))
                    if seat.id == newestID {
                        // A ring as well as orange, so it doesn't depend on colour.
                        context.fill(shape, with: .color(.amber))
                        context.stroke(Path(roundedRect: seat.frame.insetBy(dx: -3, dy: -3), cornerRadius: 5), with: .color(.primary), lineWidth: 2)
                    }
                } else if userData.wantToVisitIDs.contains(seat.id) {
                    context.stroke(shape, with: .color(.wanted), lineWidth: 2)
                } else if contrast == .increased {
                    context.stroke(shape, with: .color(.quiet), lineWidth: 1.5)
                } else {
                    context.fill(shape, with: .color(Color(uiColor: .systemGray4)))
                }
            }
        }
        .aspectRatio(CGFloat(Self.width(of: rows)) / (CGFloat(rows.count) * 1.3), contentMode: .fit)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(label(visited: visited))
    }

    private func label(visited: Set<Int>) -> String {
        let filled = userData.stadiums.filter { visited.contains($0.id) }.count
        return "Your stand: \(filled) of \(userData.stadiums.count) seats filled, \(userData.wantToVisit.count) on your list"
    }

    struct Seat {
        let id: Int
        let frame: CGRect
    }

    /// The grounds in each league, in alphabetical order so that nobody's seat moves when they visit somewhere.
    nonisolated static func rows(of stadiums: [Stadium]) -> [[Int]] {
        Stadium.Category.allCases.compactMap { league in
            let row = stadiums.filter { $0.category == league }.sorted { $0.name < $1.name }.map(\.id)
            return row.isEmpty ? nil : row
        }
    }

    nonisolated private static func width(of rows: [[Int]]) -> Int { rows.map(\.count).max() ?? 1 }

    /// Each row is centred.
    nonisolated static func seats(in rows: [[Int]], size: CGSize) -> [Seat] {
        let across = size.width / CGFloat(width(of: rows)), down = size.height / CGFloat(max(rows.count, 1))
        return rows.enumerated().flatMap { line, row in
            let start = (size.width - CGFloat(row.count) * across) / 2
            return row.enumerated().map { place, id in
                Seat(id: id, frame: CGRect(x: start + (CGFloat(place) + 0.12) * across, y: (CGFloat(line) + 0.14) * down,
                                           width: across * 0.76, height: down * 0.72))
            }
        }
    }
}

#Preview { Stand().padding().environment(UserData()) }
