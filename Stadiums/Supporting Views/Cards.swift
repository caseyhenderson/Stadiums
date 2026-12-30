import SwiftUI

extension View {
    /// A rounded panel on a grey page. Increase Contrast adds an edge.
    func card() -> some View { modifier(Card()) }
}

private struct Card: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
            .overlay {
                if contrast == .increased { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.quiet, lineWidth: 1) }
            }
    }
}

/// The one button that matters most on a screen: white on green, across the whole width.
///
/// A `ButtonStyle` keeps the look in one place, instead of repeating it on every button.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(Color.pitchFill, in: .rect(cornerRadius: 25))
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// The buttons beneath the main one.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(Color.primary)
            .background(Color(uiColor: .tertiarySystemFill), in: .rect(cornerRadius: 24))
            .overlay {
                if contrast == .increased { RoundedRectangle(cornerRadius: 24).strokeBorder(Color.quiet, lineWidth: 1) }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// Large scoreboard numbers. Roomier text uses plainer ones.
struct BigNumber: View {
    @Environment(\.hasRoomierText) private var hasRoomierText
    @ScaledMetric(relativeTo: .largeTitle) private var size = 48
    let value: Int

    var body: some View {
        Text(value, format: .number)
            .font(.system(size: size, weight: hasRoomierText ? .bold : .black).width(hasRoomierText ? .standard : .compressed))
    }
}

/// A heading between cards, which can lead to more.
struct CardHeading<More: View>: View {
    let text: String
    @ViewBuilder var more: More

    var body: some View {
        // Side by side if there's room.
        ViewThatFits(in: .horizontal) {
            HStack { title; Spacer(); more }
            VStack(alignment: .leading, spacing: 0) { title; more }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private var title: some View {
        Text(text).font(.title3.bold()).accessibilityAddTraits(.isHeader)
    }
}
