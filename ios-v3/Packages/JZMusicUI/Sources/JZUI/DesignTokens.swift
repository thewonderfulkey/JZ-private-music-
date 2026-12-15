import SwiftUI
import UIKit // gate-g02-ok 仅供动态颜色令牌（UIColor(dynamicProvider:)），不做业务/网络/文件
import JZCore

public enum Spacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
}

public enum Radius {
    public static let row: CGFloat = 12
    public static let card: CGFloat = 16
}

public enum Typography {
    public static let title = Font.system(size: 22, weight: .semibold)
    public static let body = Font.system(size: 15)
    public static let caption = Font.system(size: 12)
    public static let tabIcon = Font.system(size: 20, weight: .regular)
    public static let heroSymbol = Font.system(size: 40, weight: .light)
    public static let largeSymbol = Font.system(size: 34, weight: .light)
    public static let tabSymbol = Font.system(size: 44, weight: .light)
    public static let playerTitle = Font.system(size: 20, weight: .semibold)
    public static let playerArtist = Font.system(size: 13)
    public static let sectionTitle = Font.system(size: 18, weight: .semibold)
    public static let cardTitle = Font.system(size: 13, weight: .medium)
    public static let subtitle = Font.system(size: 13)
    public static let micro = Font.system(size: 11)
    public static let badge = Font.system(size: 11, weight: .semibold)
}

/// 播放页歌词字号三档（FR-LYR-011：跟随系统 / 大 / 特大，不覆盖系统动态字体）。
public enum LyricType {
    public static let standard = Font.system(size: 16)
    public static let large = Font.system(size: 20)
    public static let extraLarge = Font.system(size: 24)
}

public enum Palette {
    public static let background = dynamicColor(\.background)
    public static let surface = dynamicColor(\.surface)
    public static let primaryText = dynamicColor(\.primaryText)
    public static let secondaryText = dynamicColor(\.secondaryText)
    public static let accent = dynamicColor(\.accent)
    public static let accentFill = dynamicColor(\.accentFill)
    public static let onAccent = dynamicColor(\.onAccent)
}

public extension AppearanceMode {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

private func dynamicColor(_ keyPath: KeyPath<AppearancePalette, AppearanceColor>) -> Color {
    Color(uiColor: UIColor { traits in
        let palette = AppearanceTheme.palette(for: .system,
                                              systemIsDark: traits.userInterfaceStyle == .dark)
        let rgb = palette[keyPath: keyPath]
        return UIColor(red: CGFloat(rgb.red), green: CGFloat(rgb.green),
                       blue: CGFloat(rgb.blue), alpha: 1)
    })
}
