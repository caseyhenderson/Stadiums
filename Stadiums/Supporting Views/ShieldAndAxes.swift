import SwiftUI

/// The Mighty Rovers' badge: a round shield in front of two crossed axes. It's the app's own drawing, not the club's crest.
///
/// A `Canvas` draws straight onto the screen, which is lighter than a stack of `Shape` views. The drawing is planned on a
/// grid 100 points wide, then scaled to fit.
struct ShieldAndAxes: View {
    private static let handle = Color(red: 0.42, green: 0.27, blue: 0.14)
    private static let steel = Color(red: 0.81, green: 0.84, blue: 0.86)
    private static let red = Color(red: 0.75, green: 0.06, blue: 0.17)
    private static let gold = Color(red: 0.91, green: 0.77, blue: 0.41)
    private static let darkGold = Color(red: 0.54, green: 0.42, blue: 0.11)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            for isRight in [false, true] {
                // The right axe is the left one, flipped.
                func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: isRight ? 100 - x : x, y: y) }
                let shaft = Path { path in
                    path.move(to: point(14, 14))
                    path.addLine(to: point(86, 86))
                }
                context.stroke(shaft, with: .color(Self.handle), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                let blade = Path { path in
                    path.move(to: point(4, 22))
                    path.addLine(to: point(20, 4))
                    path.addQuadCurve(to: point(28, 28), control: point(30, 14))
                    path.addQuadCurve(to: point(4, 22), control: point(14, 32))
                    path.closeSubpath()
                }
                context.fill(blade, with: .color(Self.steel))
            }

            let shield = circle(34)
            context.fill(shield, with: .color(Self.red))
            context.stroke(shield, with: .color(Self.gold), lineWidth: 5)
            let cross = Path { path in
                path.move(to: CGPoint(x: 50, y: 20))
                path.addLine(to: CGPoint(x: 50, y: 84))
                path.move(to: CGPoint(x: 18, y: 52))
                path.addLine(to: CGPoint(x: 82, y: 52))
            }
            context.stroke(cross, with: .color(.white), lineWidth: 9)
            context.fill(circle(10), with: .color(Self.gold))
            context.fill(circle(4), with: .color(Self.darkGold))
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func circle(_ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: 50 - radius, y: 52 - radius, width: radius * 2, height: radius * 2))
    }
}

#Preview { ShieldAndAxes().padding() }
