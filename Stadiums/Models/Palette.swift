import SwiftUI

/// The app's own colours. Each has a light and a dark version, and a stronger pair for Increase Contrast.
///
/// `ContrastTests` checks them, so add a pair there whenever one goes on a new background.
extension Color {
    /// Links, buttons without a filled background, and ticks.
    static let pitch = Color(light: 0x0D6B36, dark: 0x5CD187, strongLight: 0x00461F, strongDark: 0x8FF0B0)
    /// Behind white words, such as the main button. Dark in both modes, so white stands out.
    static let pitchFill = Color(light: 0x0D6B36, dark: 0x0D6B36, strongLight: 0x00461F, strongDark: 0x0A5C2D)
    /// Dates, counts and other quieter words. Use it instead of `.secondary`, which is too faint for small text.
    static let quiet = Color(light: 0x58585E, dark: 0xA9A9B0, strongLight: 0x3A3A3E, strongDark: 0xD6D6DA)
    /// "Want to visit".
    static let wanted = Color(light: 0x0A5BC4, dark: 0x6CB0FF, strongLight: 0x003F94, strongDark: 0xA5D0FF)
    /// Deleting something that can't be recovered.
    static let danger = Color(light: 0xB3261E, dark: 0xFF8A80, strongLight: 0x8C1D18, strongDark: 0xFFB4AB)
    /// Warnings, and League Two's progress. The system's orange is too pale on white.
    static let amber = Color(light: 0xB85300, dark: 0xFF9F0A, strongLight: 0x8A3E00, strongDark: 0xFFB340)

    private init(light: UInt32, dark: UInt32, strongLight: UInt32, strongDark: UInt32) {
        #if os(watchOS)
        // A watch is always dark, and can't change a colour by itself.
        self.init(uiColor: UIColor(hex: dark))
        #else
        // The system asks for the colour again whenever someone changes these settings.
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            return UIColor(hex: traits.accessibilityContrast == .high ? (isDark ? strongDark : strongLight) : (isDark ? dark : light))
        })
        #endif
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Section where Parent == Text, Content: View, Footer == EmptyView {
    /// A section whose heading is dark enough to read. The system's own grey is too faint.
    init(titled title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { Text(title).foregroundStyle(Color.quiet) }
    }
}
