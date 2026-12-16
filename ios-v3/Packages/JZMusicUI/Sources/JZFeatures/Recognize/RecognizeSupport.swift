import Foundation
import JZCore

/// 识曲页行尾时长展示（与播放页/收藏页 `mm:ss` 口径一致；未知时长显示 `--:--`）。
enum RecognizeFormatting {
    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "--:--" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

/// 识曲页徽标样式（只读小胶囊；颜色一律走 `Palette`）。
enum RecognizeRowStyle {
    static let badgeBorderOpacity: Double = 0.5
    static let badgeLineWidth: CGFloat = 1
}
