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

/// 识曲页徽标 / 行式卡样式（只读小胶囊；颜色一律走 `Palette`）。
enum RecognizeRowStyle {
    static let badgeBorderOpacity: Double = 0.5
    /// 旧版结果卡 / 其他版本徽标描边 0.5pt（U61）。
    static let badgeLineWidth: CGFloat = 0.5
    /// 其他版本行式卡（旧版 `RecognizeView.versionRow`：44 封面 + 行最小高 72）。
    static let artworkSide: CGFloat = 44
    static let rowMinHeight: CGFloat = 72
    /// 可点控件命中区（U12：44pt；视觉尺寸不变）。
    static let hitTarget: CGFloat = 44
}

/// 识曲页 VoiceOver 提示（U12；只放「提示」，可见文案仍在 `RecognizeCopy` / `FailureCopy`）。
enum RecognizeA11y {
    static let playMainHint = "轻点播放并打开播放页"
    static let playVersionHint = "轻点播放这个版本"
    static let playHistoryHint = "轻点播放这首歌"
    static let durationMenuHint = "选择聆听时长"
    static let retryHint = "重新开始一轮识别"
    static let openSettingsHint = "到系统设置里打开麦克风权限"
}
