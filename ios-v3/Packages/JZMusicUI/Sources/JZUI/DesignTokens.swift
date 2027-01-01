import SwiftUI
import UIKit // gate-g02-ok 仅供动态颜色令牌（UIColor(dynamicProvider:)），不做业务/网络/文件
import JZCore

// MARK: - 间距（旧版 4pt 基数：4/8/12/16/24/28/32）

public enum Spacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 28
    public static let xxxl: CGFloat = 32
}

// MARK: - 圆角（旧版：封面 8 / 卡片 12 / 大面板 16 / 弹层 20 / 播放封面 22）

public enum Radius {
    public static let artwork: CGFloat = 8
    public static let row: CGFloat = 12
    public static let card: CGFloat = 12
    public static let panel: CGFloat = 16
    public static let sheet: CGFloat = 20
    public static let playerArtwork: CGFloat = 22
}

// MARK: - 字体（旧版语义角色 + 系统动态字体；页面标题 34 / 区块 20 / 歌名 17 / 副行 15 / 元信息 13）
//
// 注意：JZFeatures 视图层不得再写 `.font(.system(size:))`（G12）；需要调参的播放页/歌词/底栏/迷你条/列表行
// 走 `TuningFont`（`JZCore.PlayerVisualTuning` 等），其余一律用这里的语义角色。

public enum Typography {
    /// 页面大标题（旧版 34pt 粗体：发现/收藏/下载/识曲/设置/关于）。
    public static let pageTitle = Font.largeTitle.weight(.bold)
    /// 发现页主标题（M8-10 T11：衬线宋体感 38pt，替代系统 sans 大字；墨色 + 朱砂短线）。
    public static let discoverTitle = Font.system(size: 38, weight: .bold, design: .serif)
    /// 发现页标题下的英文眉题（小号等宽 + 宽字距）。
    public static let discoverEyebrow = Font.system(size: 10, weight: .semibold, design: .monospaced)
    /// 弹层/卡片标题（22pt 半粗；保留旧语义名给既有点位）。
    public static let title = Font.title2.weight(.semibold)
    /// 区块标题（旧版 20pt 半粗）。
    public static let sectionTitle = Font.title3.weight(.semibold)
    /// 列表歌名 / 正文（旧版 17pt）。
    public static let body = Font.body
    /// 歌名（与 body 同源，语义别名）。
    public static let songTitle = Font.body
    /// 副行（旧版 15pt）。
    public static let subtitle = Font.subheadline
    /// 说明/元信息（旧版 13pt）。
    public static let caption = Font.footnote
    public static let metadata = Font.footnote
    /// 最小字（旧版 11pt）。
    public static let micro = Font.caption2
    public static let badge = Font.caption2.weight(.semibold)
    public static let cardTitle = Font.footnote.weight(.medium)
    // 图标字号（固定尺寸；G12 允许图标）
    public static let tabIcon = Font.system(size: 19, weight: .regular)
    public static let heroSymbol = Font.system(size: 40, weight: .light)
    public static let largeSymbol = Font.system(size: 34, weight: .light)
    /// 识曲结果卡的行内播放圆键（U61；旧版 `RecognizeView` play.circle.fill 32pt regular）。
    public static let cardPlaySymbol = Font.system(size: 32, weight: .regular)
    public static let tabSymbol = Font.system(size: 44, weight: .light)
    // 播放页/歌词旧令牌（调参模式用 `TuningFont` 读 `PlayerVisualTuning` / `LyricVisualTuning`；保留给未迁移点位）
    // 注意：播放页当前走 `PlayerVisualTuning`（歌名 28 / 歌手 20）；这两个常量当前无调用点，数值按旧版实际保留（20 不是 18）。
    public static let playerTitle = Font.system(size: 28, weight: .bold)
    public static let playerArtist = Font.system(size: 20, weight: .medium)

    // T114 分享卡片（霞鹜文楷 Medium，随 App 内置：App/Resources/Fonts/LXGWWenKai-Medium.ttf + UIAppFonts；
    // 字体缺失时系统自动兜底。卡片按 360×480pt 逻辑画布设计，3x 渲染 1080×1440。）
    public static let shareCardTitle = Font.custom("LXGWWenKai-Medium", size: 29.3)
    public static let shareCardArtist = Font.custom("LXGWWenKai-Medium", size: 14)
    public static let shareCardAlbum = Font.custom("LXGWWenKai-Medium", size: 10)
    public static let shareCardSource = Font.custom("LXGWWenKai-Medium", size: 8)
    public static let shareCardMark = Font.custom("LXGWWenKai-Medium", size: 9.7)
    public static let shareCardVinylLabel = Font.custom("LXGWWenKai-Medium", size: 8.7)
    /// 卡片来源徽标（系统字，对应 App 内「最新单曲 / 我的歌单」卡的小胶囊）。
    public static let shareCardBadge = Font.system(size: 8.3, weight: .semibold)
    /// 卡片无封面占位的音符符号。
    public static let shareCardNoteSymbol = Font.system(size: 44, weight: .light)
}

/// 播放页歌词字号三档（FR-LYR-011：跟随系统 / 大 / 特大，不覆盖系统动态字体）。
/// 实际渲染随调参值（`LyricVisualTuning.fontSize/largeFontSize/extraLargeFontSize`）；这里留默认语义值。
public enum LyricType {
    public static let standard = Font.title2.weight(.bold)
    public static let large = Font.title.weight(.bold)
    public static let extraLarge = Font.largeTitle.weight(.bold)
}

// MARK: - 色板（纸 / 浮纸 / 朱砂，明暗两套；与 AppearanceTheme 同源）

public enum Palette {
    public static let background = dynamicColor(\.background)
    public static let surface = dynamicColor(\.surface)
    public static let primaryText = dynamicColor(\.primaryText)
    public static let secondaryText = dynamicColor(\.secondaryText)
    public static let accent = dynamicColor(\.accent)
    public static let accentFill = dynamicColor(\.accentFill)
    public static let onAccent = dynamicColor(\.onAccent)
    /// 危险动作统一红（U70；旧版 `role: .destructive` 的系统红）。清空/删除/批量删确认都走它，不另写色值。
    public static let danger = Color.red
    /// 播放页多歌手选择卡（深色底卡，不随浅/深外观变化；T41 起**完全不透明**，背后播放控件不可透见）。
    public static let floatingDarkSurface = Color.black
    /// 失败/警告三角（U28；旧版失败行橙三角；不用于可点强调）。
    public static let warning = Color.orange

    // 曲风标签五类配色（T84）：播放页深色底上按类别区分，未分类仍用中性白。
    public static let genreGenre = Color(red: 0.95, green: 0.47, blue: 0.34)
    public static let genreLanguage = Color(red: 0.40, green: 0.66, blue: 0.96)
    public static let genreEra = Color(red: 0.92, green: 0.72, blue: 0.34)
    public static let genreMood = Color(red: 0.78, green: 0.50, blue: 0.90)
    public static let genreInstrument = Color(red: 0.38, green: 0.80, blue: 0.60)

    /// 开屏两色固定浅色（与 LaunchScreen 纸底同色；开屏期间强制浅色）。
    /// 开屏/启动纸底固定浅色：从 `AppearanceTheme.light.background` 派生（不再手抄一份纸色）。
    public static let splashPaper = fixedColor(AppearanceTheme.light.background)
    /// 浅色纸底（M8-10）：比旧版 #FAF8F3 更暖、更沉的米纸色；开屏/浅色页面同源。
    public static let splashInk = Color(uiColor: UIColor(red: 0.110, green: 0.106, blue: 0.098, alpha: 1))
    /// T106 分享卡片/面板用的固定浅色纸面令牌：不跟随深色模式（ImageRenderer 也稳定）。
    public static let splashSurface = fixedColor(AppearanceTheme.light.surface)
    public static let splashAccent = fixedColor(AppearanceTheme.light.accent)
    public static let splashSecondaryText = fixedColor(AppearanceTheme.light.secondaryText)
    /// T114 分享卡片：黑胶/无封面占位的固定深墨底（不随系统外观变化；ImageRenderer 渲染稳定）。
    public static let shareCardBackdrop = Color(red: 0.078, green: 0.071, blue: 0.059)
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

/// 固定浅色（不随系统/外观变化；开屏纸底用）。
private func fixedColor(_ color: AppearanceColor) -> Color {
    Color(uiColor: UIColor(red: CGFloat(color.red), green: CGFloat(color.green),
                           blue: CGFloat(color.blue), alpha: 1))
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
