import SwiftUI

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
}

/// 播放页歌词字号三档（FR-LYR-011：跟随系统 / 大 / 特大，不覆盖系统动态字体）。
public enum LyricType {
    public static let standard = Font.system(size: 16)
    public static let large = Font.system(size: 20)
    public static let extraLarge = Font.system(size: 24)
}

public enum Palette {
    public static let background = Color(red: 0.98, green: 0.97, blue: 0.95)
    public static let surface = Color.white
    public static let primaryText = Color(red: 0.12, green: 0.12, blue: 0.13)
    public static let secondaryText = Color(red: 0.45, green: 0.45, blue: 0.48)
    public static let accent = Color(red: 0.20, green: 0.55, blue: 0.48)
}
