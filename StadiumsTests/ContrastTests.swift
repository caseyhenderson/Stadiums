import XCTest
import SwiftUI
@testable import Stadiums

/// Checks that the app's colours are easy to tell apart, using the sums and limits in WCAG 2.2 AA.
///
/// Every colour is tried in light and dark mode, each with and without Increase Contrast. Add a pair here whenever a screen
/// puts a new colour on a new background.
@MainActor
class ContrastTests: XCTestCase {
    private struct Pair {
        let name: String
        let front: UIColor
        let back: UIColor
        var minimum = words
        /// Why it fails today. The test also fails once it's fixed, so this can't be left behind.
        var knownProblem: String?
    }

    /// Words need 4.5:1, or 3:1 when they're large.
    nonisolated private static let words = 4.5
    /// Symbols, and the edges of things that can be tapped.
    nonisolated private static let symbols = 3.0

    private let pairs: [Pair] = {
        let link = UIColor(Color.accentColor)
        let page = UIColor.systemBackground, grouped = UIColor.systemGroupedBackground
        let card = UIColor.secondarySystemGroupedBackground, panel = UIColor.secondarySystemBackground
        let green = "Pitch green replaces it", grey = "A darker grey replaces it"
        return [
            Pair(name: "Words on the page", front: .label, back: page),
            Pair(name: "Words on a card", front: .label, back: card),
            Pair(name: "Words on a panel", front: .label, back: panel),
            Pair(name: "Links on the page", front: link, back: page, knownProblem: green),
            Pair(name: "Links on a card", front: link, back: card, knownProblem: green),
            Pair(name: "Links on a grouped page", front: link, back: grouped, knownProblem: green),
            Pair(name: "Faint words on the page", front: .secondaryLabel, back: page, knownProblem: grey),
            Pair(name: "Faint words on a card", front: .secondaryLabel, back: card, knownProblem: grey),
            Pair(name: "Faint words on a grouped page", front: .secondaryLabel, back: grouped, knownProblem: grey),
            Pair(name: "Faint words on a panel", front: .secondaryLabel, back: panel, knownProblem: grey),
            Pair(name: "Map pin, visited", front: .white, back: VisitStatus.visited.color, minimum: symbols),
            Pair(name: "Map pin, want to visit", front: .white, back: VisitStatus.wantToVisit.color, minimum: symbols),
            Pair(name: "Map pin, not visited", front: .white, back: VisitStatus.notVisited.color, minimum: symbols)
        ]
    }()

    func testColoursAreEasyToTellApart() {
        for pair in pairs {
            var tooFaint: [String] = []
            for style in [UIUserInterfaceStyle.light, .dark] {
                for contrast in [UIAccessibilityContrast.normal, .high] {
                    let traits = UITraitCollection { $0.userInterfaceStyle = style; $0.accessibilityContrast = contrast }
                    let ratio = Self.contrast(of: pair.front, on: pair.back, in: traits)
                    if ratio < pair.minimum {
                        tooFaint.append(String(format: "%.1f:1 in %@ mode%@", ratio, style == .dark ? "dark" : "light",
                                               contrast == .high ? " with Increase Contrast" : ""))
                    }
                }
            }
            if let reason = pair.knownProblem {
                XCTAssertFalse(tooFaint.isEmpty, "\(pair.name) is fixed, so delete its known problem: \(reason)")
            } else {
                XCTAssertEqual(tooFaint, [], "\(pair.name) needs at least \(pair.minimum):1")
            }
        }
    }

    /// Checks the sums themselves, against the highest and lowest possible and a known grey.
    func testContrastSums() {
        let traits = UITraitCollection.current
        XCTAssertEqual(Self.contrast(of: .black, on: .white, in: traits), 21, accuracy: 0.01)
        XCTAssertEqual(Self.contrast(of: .white, on: .white, in: traits), 1, accuracy: 0.01)
        XCTAssertEqual(Self.contrast(of: UIColor(white: 118 / 255, alpha: 1), on: .white, in: traits), 4.54, accuracy: 0.01)
        // See-through colours count as they look: half black on white is a mid grey.
        XCTAssertEqual(Self.contrast(of: .black.withAlphaComponent(0.5), on: .white, in: traits), 3.95, accuracy: 0.05)
    }

    private static func contrast(of front: UIColor, on back: UIColor, in traits: UITraitCollection) -> Double {
        let back = channels(of: back.resolvedColor(with: traits))
        let front = channels(of: front.resolvedColor(with: traits))
        let mixed = zip(front.rgb, back.rgb).map { $0 * front.alpha + $1 * (1 - front.alpha) }
        let lights = [brightness(of: mixed), brightness(of: back.rgb)].sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }

    private static func channels(of color: UIColor) -> (rgb: [Double], alpha: Double) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return ([red, green, blue].map { min(max(Double($0), 0), 1) }, Double(alpha))
    }

    /// WCAG's "relative luminance".
    private static func brightness(of rgb: [Double]) -> Double {
        let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
