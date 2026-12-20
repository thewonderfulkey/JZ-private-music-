import SwiftUI
import UIKit // gate-g02-ok 仅用于调参字体（系统字体族 / 动态字号缩放）；JZUI 组件层，不做业务
import JZCore

/// 调参字体：把 `TuningFontFamily` / `TuningFontWeight` / pt 转成可随系统文字大小缩放的 SwiftUI `Font`。
/// - `system`：SF Pro + 苹方（系统默认）；`mono`：等宽；`songti` / `kaiti` / `yuanti`：iOS 自带字体族，
///   运行时在族里挑最接近所选字重的 PostScript 名；族不存在时回落系统字体。
/// - 所有调参字号走 `UIFontMetrics`，保留 Dynamic Type（NFR-UI-002）。
public enum TuningFont {
    public static func font(family: TuningFontFamily,
                            size: Double,
                            weight: TuningFontWeight,
                            textStyle: UIFont.TextStyle = .body) -> Font {
        Font(scaledFont(family: family, size: size, weight: weight, textStyle: textStyle))
    }

    public static func scaledFont(family: TuningFontFamily,
                                  size: Double,
                                  weight: TuningFontWeight,
                                  textStyle: UIFont.TextStyle = .body) -> UIFont {
        let base = baseFont(family: family, size: CGFloat(size), weight: weight)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
    }

    public static func color(_ role: TuningColorRole) -> Color {
        switch role {
        case .white: return Color.white
        case .accent: return Palette.accent
        case .primary: return Palette.primaryText
        case .secondary: return Palette.secondaryText
        }
    }

    private static func baseFont(family: TuningFontFamily,
                                 size: CGFloat,
                                 weight: TuningFontWeight) -> UIFont {
        switch family {
        case .system:
            return UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
        case .mono:
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight.uiWeight)
        case .songti:
            return familyFont("Songti SC", size: size, weight: weight)
        case .kaiti:
            return familyFont("Kaiti SC", size: size, weight: weight)
        case .yuanti:
            return familyFont("Yuanti SC", size: size, weight: weight)
        }
    }

    /// 在系统字体族里按字重挑 PostScript 名；找不到族就回落系统字体（永不崩、不显示空白）。
    private static func familyFont(_ familyName: String,
                                   size: CGFloat,
                                   weight: TuningFontWeight) -> UIFont {
        let names = UIFont.fontNames(forFamilyName: familyName)
        guard !names.isEmpty else {
            return UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
        }
        let preferred = weight.preferredFamilyTokens
        let picked = preferred.lazy.compactMap { token in
            names.first { $0.uppercased().contains(token) }
        }.first ?? names.first!
        return UIFont(name: picked, size: size)
            ?? UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
    }
}

extension TuningFontWeight {
    var uiWeight: UIFont.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }

    /// 字体族里找字重用的候选片段（从最想要到兜底）。
    var preferredFamilyTokens: [String] {
        switch self {
        case .regular: return ["REGULAR", "MEDIUM", "LIGHT", "BOOK"]
        case .medium: return ["MEDIUM", "REGULAR", "SEMIBOLD", "BOLD"]
        case .semibold: return ["SEMIBOLD", "DEMIBOLD", "BOLD", "MEDIUM"]
        case .bold: return ["BOLD", "SEMIBOLD", "BLACK", "HEAVY"]
        case .heavy: return ["BLACK", "HEAVY", "BOLD", "SEMIBOLD"]
        }
    }
}
