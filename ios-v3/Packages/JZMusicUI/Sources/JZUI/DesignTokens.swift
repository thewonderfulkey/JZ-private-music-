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
}

public enum Palette {
    public static let background = Color(red: 0.98, green: 0.97, blue: 0.95)
    public static let surface = Color.white
    public static let primaryText = Color(red: 0.12, green: 0.12, blue: 0.13)
    public static let secondaryText = Color(red: 0.45, green: 0.45, blue: 0.48)
    public static let accent = Color(red: 0.20, green: 0.55, blue: 0.48)
}
