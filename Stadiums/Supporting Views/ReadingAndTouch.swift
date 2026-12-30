import SwiftUI

extension EnvironmentValues {
    /// Whether someone chose Roomier text in Settings. Screens with bold, narrow numbers use plainer ones when it's on.
    @Entry var hasRoomierText = false
}

extension View {
    /// Spreads out the letters, words and lines on every screen inside this one.
    func roomierText(_ isOn: Bool) -> some View {
        modifier(RoomierText(isOn: isOn))
    }

    /// Taps the iPhone when `trigger` changes, if the person chose at least this much touch in Settings.
    ///
    /// `sensoryFeedback` is SwiftUI's way to do this. It replaces UIKit's feedback generators.
    func feel<Value: Equatable>(_ feedback: SensoryFeedback, from level: Touch, trigger: Value,
                                when condition: @escaping (_ old: Value, _ new: Value) -> Bool = { _, _ in true }) -> some View {
        modifier(Feel(feedback: feedback, level: level, trigger: trigger, condition: condition))
    }
}

private struct RoomierText: ViewModifier {
    let isOn: Bool
    /// They grow with the text size.
    @ScaledMetric private var letters = 1.2
    @ScaledMetric private var lines = 6.0

    func body(content: Content) -> some View {
        content
            .tracking(isOn ? letters : 0)
            .lineSpacing(isOn ? lines : 0)
            .environment(\.hasRoomierText, isOn)
    }
}

private struct Feel<Value: Equatable>: ViewModifier {
    @Environment(UserData.self) private var userData
    let feedback: SensoryFeedback
    let level: Touch
    let trigger: Value
    let condition: (Value, Value) -> Bool

    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { old, new in
            userData.profile.touch >= level && condition(old, new)
        }
    }
}
