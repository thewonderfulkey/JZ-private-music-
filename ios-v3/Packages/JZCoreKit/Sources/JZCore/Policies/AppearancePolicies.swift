import Foundation

public enum AppearanceMode: String, CaseIterable, Codable, Sendable {
    case system
    case light
    case dark
}

public struct AppearanceColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct AppearancePalette: Equatable, Sendable {
    public let background: AppearanceColor
    public let surface: AppearanceColor
    public let primaryText: AppearanceColor
    public let secondaryText: AppearanceColor
    public let accent: AppearanceColor
    public let accentFill: AppearanceColor
    public let onAccent: AppearanceColor

    public init(background: AppearanceColor, surface: AppearanceColor, primaryText: AppearanceColor,
                secondaryText: AppearanceColor, accent: AppearanceColor,
                accentFill: AppearanceColor, onAccent: AppearanceColor) {
        self.background = background
        self.surface = surface
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.accent = accent
        self.accentFill = accentFill
        self.onAccent = onAccent
    }
}

public enum AppearanceTheme {
    public static let minimumBodyContrast = 4.5
    public static let minimumAccentContrast = 3.0
    public static let minimumOnAccentContrast = 4.5

    public static let light = AppearancePalette(
        background: AppearanceColor(red: 0.98, green: 0.97, blue: 0.95),
        surface: AppearanceColor(red: 1, green: 1, blue: 1),
        primaryText: AppearanceColor(red: 0.12, green: 0.12, blue: 0.13),
        secondaryText: AppearanceColor(red: 0.42, green: 0.42, blue: 0.45),
        accent: AppearanceColor(red: 0.20, green: 0.55, blue: 0.48),
        accentFill: AppearanceColor(red: 0.16, green: 0.47, blue: 0.41),
        onAccent: AppearanceColor(red: 1, green: 1, blue: 1)
    )

    /// 纸墨朱砂暗令牌（原型暗色：#0E0D0B / #1B1916 / #F2EEE6 / #B7B0A4 / #FF8A76）。
    public static let dark = AppearancePalette(
        background: AppearanceColor(red: 0.055, green: 0.051, blue: 0.043),
        surface: AppearanceColor(red: 0.106, green: 0.098, blue: 0.086),
        primaryText: AppearanceColor(red: 0.949, green: 0.933, blue: 0.902),
        secondaryText: AppearanceColor(red: 0.718, green: 0.690, blue: 0.643),
        accent: AppearanceColor(red: 1.0, green: 0.541, blue: 0.463),
        accentFill: AppearanceColor(red: 1.0, green: 0.541, blue: 0.463),
        onAccent: AppearanceColor(red: 0.106, green: 0.098, blue: 0.086)
    )

    public static func palette(for mode: AppearanceMode, systemIsDark: Bool) -> AppearancePalette {
        switch mode {
        case .system: return systemIsDark ? dark : light
        case .light: return light
        case .dark: return dark
        }
    }

    public static func relativeLuminance(_ color: AppearanceColor) -> Double {
        let red = linear(color.red)
        let green = linear(color.green)
        let blue = linear(color.blue)
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    public static func contrastRatio(_ first: AppearanceColor, _ second: AppearanceColor) -> Double {
        let firstLuminance = relativeLuminance(first)
        let secondLuminance = relativeLuminance(second)
        let lighter = max(firstLuminance, secondLuminance)
        let darker = min(firstLuminance, secondLuminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func linear(_ channel: Double) -> Double {
        if channel <= 0.03928 { return channel / 12.92 }
        return pow((channel + 0.055) / 1.055, 2.4)
    }
}
