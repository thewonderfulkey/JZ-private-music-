import Foundation

// MARK: - 点击反馈时序（旧版实际值：§6.1 / PressTiming / TapFlashBand / RowTap）
//
// 旧版实际（v2.4.234）：按钮 .press scale 0.95 / dim 0.78、最短可见 0.16s；
// 行亮带：松手后 18% 主文字色（旧版实际 `Color.primary`；非朱砂）从 52% 宽铺到 100%（0.16s），再 0.17s 淡出；点歌/开页延后 0.30s。
// 旧设计稿的「长按慢铺 0.55s / 22% 亮色 / 0.22s 延迟」已于 v2.4.19x 下线，不恢复。
public enum PressTiming {
    public static let minVisible: Double = 0.16
    public static let washStartWidth: Double = 0.52
    public static let washExpand: Double = 0.16
    public static let washAlphaIn: Double = 0.10
    public static let washAlphaTap: Double = 0.18
    public static let tapFade: Double = 0.17
    public static let rowActionDelay: Double = 0.30
    public static let pageCoversRow: Double = 0.12
    /// 旧版 `TapFlashBand` 在 0.16s 铺满后再停 0.04s（合计 0.20s）才开始淡出。
    public static var washSettled: Double { washExpand + 0.04 }
    public static let pressScale: Double = 0.95
    public static let pressDim: Double = 0.78
    public static let tabPressScale: Double = 0.93
    public static let tabPressDim: Double = 0.70

    public static func holdAfterRelease(elapsed: Double, minVisible: Double = PressTiming.minVisible) -> Double {
        guard elapsed.isFinite, minVisible.isFinite, minVisible > 0 else { return 0 }
        return max(0, minVisible - max(0, elapsed))
    }
}

// MARK: - 列表行布局契约（M8-6 T1；旧版 v2.4.234 实测）
//
// 旧版 `SongRow`：内容最小高 72（`frame(minHeight:)`）+ 上下各 4（`padding(.vertical, 4)`）= 行总高 80；
// 页面边距 16 + 行内水平 4 = 内容起点/终点 inset 20；rank 26 右对齐 `%02d`；时长列 minWidth 36；
// 平台短名；心形列表/迷你 16（字重 regular/medium）、播放页 20，命中区 44。
// 行总高由 `ChromeVisualTuning.rowMinHeight`（内容最小高，默认 72）+ `verticalInset`×2 派生 = 80；
// 不再让 List 的默认行 inset 叠加（行自己 `.listRowInsets(EdgeInsets())`）。
public enum RowLayoutPolicy {
    public static let pageHorizontalInset: Double = 16
    public static let innerHorizontalInset: Double = 4
    public static let contentHorizontalInset: Double = 20
    public static let verticalInset: Double = 4
    public static let rankWidth: Double = 26
    public static let metaColumnMinWidth: Double = 36
    public static let trailingSpacing: Double = 4
    public static let heartGlyphList: Double = 16
    public static let heartGlyphMini: Double = 16
    public static let heartGlyphPlayer: Double = 20
    public static let heartHitSide: Double = 44
    public static let moduleArtworkSide: Double = 46
    public static let moduleArtworkRadius: Double = 8
    public static let moduleRowHeight: Double = 60
    public static let moduleRankWidth: Double = 26
}

// MARK: - 动效参数（旧版实际 Tokens.Motion / LocateGlide / LyricUXRules / PlayerDismissRules）
public enum MotionPolicies {
    public static let coverToggleResponse: Double = 0.42
    public static let coverToggleDamping: Double = 0.86
    /// 识曲结果卡入场（旧版 `Tokens.Motion.resultIn` 0.42/0.86）。
    public static let recognizeResultInResponse: Double = 0.42
    public static let recognizeResultInDamping: Double = 0.86
    /// 识曲舞台图标切换（旧版 `Tokens.Motion.stagePop` 0.34/0.62）。
    public static let recognizeStagePopResponse: Double = 0.34
    public static let recognizeStagePopDamping: Double = 0.62
    /// 搜索联想浮层弹出（U16；旧版 `Tokens.Motion` 0.34/0.90）。
    public static let suggestionPopResponse: Double = 0.34
    public static let suggestionPopDamping: Double = 0.90
    /// 歌手胶囊选中切换（U55；旧版 DownloadsTabView.artistChip 的 spring(0.28, 0.86)）。
    public static let chipSelectResponse: Double = 0.28
    public static let chipSelectDamping: Double = 0.86
    public static let panelSwapResponse: Double = 0.34
    public static let panelSwapDamping: Double = 0.90
    public static let lyricAdvanceResponse: Double = 0.28
    public static let lyricAdvanceDamping: Double = 1.0
    public static let favoriteBounceDuration: Double = 0.26
    /// Reduce Motion 下的统一降级时长（旧版多处 0.15s 淡出）。
    public static let reduceMotionFade: Double = 0.15
    public static let stateChangeDuration: Double = 0.26
    public static let locateDuration: Double = 0.38
    public static let locateSettleRows: Int = 7
    public static let locatePrepMilliseconds: Int = 24
    public static let locateFlashHold: Double = 1.6
    public static let locateFlashFade: Double = 0.45
    public static let tabSwitchResponse: Double = 0.33
    public static let tabSwitchDamping: Double = 0.88
    public static let tabContentResponse: Double = 0.26
    public static let tabContentDamping: Double = 0.94
    public static let tabPressResponse: Double = 0.14
    public static let tabPressDamping: Double = 0.86
    public static let pressDownResponse: Double = 0.14
    public static let pressDownDamping: Double = 0.86
    public static let pressUpResponse: Double = 0.30
    public static let pressUpDamping: Double = 0.70
    public static let miniPlayerResponse: Double = 0.34
    public static let miniPlayerDamping: Double = 0.86
    public static let firstVisitFade: Double = 0.22
    public static let bannerAdvanceSeconds: Double = 4.0
    public static let bannerAdvanceDuration: Double = 0.45
    public static let lyricAutoReturnSeconds: Double = 4.0
    /// 搜索页自动聚焦等待 push 转场的兜底上限（正常由 UIKit 转场完成回调提前触发）。
    public static let navigationFocusFallbackSeconds: Double = 0.45
    /// 歌词滚动停稳后再取居中行（手动浏览落点预览）。
    public static let lyricFocusSettleSeconds: Double = 0.18
    /// 歌词滚动结束后视为「刹车」的触摸冷却窗口（旧版 `LyricsUXRules.tapCooldownAfterScroll`）。
    public static let lyricTapCooldownAfterScrollSeconds: Double = 0.35
    public static let lyricOffsetStepMs: Int = 200
    public static let lyricOffsetLimitMs: Int = 2_000
    public static let lyricWordMilliseconds: Int = 140
    public static let lyricFrameInterval: Double = 1.0 / 30.0
    public static let lyricFastScrollSeconds: Double = 0.30
    public static let toastFavoriteSeconds: Double = 2.4
    public static let toastLocateSeconds: Double = 1.8
    public static let playerDismissDistance: Double = 56
    public static let playerDismissPredicted: Double = 170
    public static let playerDismissMinDistance: Double = 20
    public static let playerDismissSpringResponse: Double = 0.32
    public static let playerDismissSpringDamping: Double = 0.86
    /// 播放队列当前行音波动画（旧版 `QueuePlayingBars`：0.42s 起、每根 +0.08s、错峰 0.1s）。
    public static let queueBarDurationBase: Double = 0.42
    public static let queueBarDurationStep: Double = 0.08
    public static let queueBarDelayStep: Double = 0.10
    public static let coverFadeSeconds: Double = 0.24
    public static let downloadPanelAutoDismissSeconds: Double = 1.8
    public static let sourceNoteSeconds: Double = 1.4
}

// MARK: - 调参（老板调、我读数落码）：字体 / 重量 / 颜色角色
public enum TuningFontFamily: String, Codable, CaseIterable, Sendable {
    case system
    case songti
    case kaiti
    case yuanti
    case mono

    public var displayName: String {
        switch self {
        case .system: return "系统"
        case .songti: return "宋体"
        case .kaiti: return "楷体"
        case .yuanti: return "圆体"
        case .mono: return "等宽"
        }
    }
}

public enum TuningFontWeight: String, Codable, CaseIterable, Sendable {
    case regular
    case medium
    case semibold
    case bold
    case heavy

    public var displayName: String {
        switch self {
        case .regular: return "常规"
        case .medium: return "中"
        case .semibold: return "半粗"
        case .bold: return "粗"
        case .heavy: return "特粗"
        }
    }
}

public enum TuningColorRole: String, Codable, CaseIterable, Sendable {
    case white
    case accent
    case primary
    case secondary

    public var displayName: String {
        switch self {
        case .white: return "白"
        case .accent: return "朱砂"
        case .primary: return "主文字"
        case .secondary: return "次文字"
        }
    }
}

// MARK: - 调参值（生产默认 = 旧版实际参数；测试包可被 UI 调参覆盖）
public struct PlayerVisualTuning: Codable, Equatable, Sendable {
    /// 封面边长上限（pt）。旧版实际封面约 272pt（旧截图实测；旧代码在 393×852 安全区高度下算得 ~273）；
    /// v3 同屏实测 287pt；取 290 为上限（再大也会被高度公式压回 ~287；调参滑块 220–290 全程有效）。
    public var coverMaxSide: Double = 290
    public var coverCornerRadius: Double = 22
    public var coverTopGap: Double = 8
    public var coverToTitleGap: Double = 14
    public var titleFontFamily: TuningFontFamily = .system
    public var titleFontSize: Double = 28
    public var titleFontWeight: TuningFontWeight = .bold
    public var titleTracking: Double = 0
    public var titleOffsetY: Double = 0
    public var titleToArtistGap: Double = 4
    public var artistFontFamily: TuningFontFamily = .system
    /// 旧版实际：`FontRole.playerArtist = .title3.weight(.medium)` = 20pt（P9/U40）。
    public var artistFontSize: Double = 20
    public var artistFontWeight: TuningFontWeight = .medium
    public var artistOffsetY: Double = 0
    /// 旧版实际：播放页快捷心形 `.title3` = 20pt（列表/迷你另为 16pt；见 `RowLayoutPolicy`）。
    public var favoriteSize: Double = 20
    public var hintFontSize: Double = 11
    public var hintTopGap: Double = 6
    public var quickTopGap: Double = 16
    public var quickIconSize: Double = 20
    public var quickLabelSize: Double = 11
    public var quickLabelTopGap: Double = 4
    public var quickHeight: Double = 52
    public var progressTopGap: Double = 16
    /// 旧版实际进度轨高 4pt（`NowPlayingView.progressBar` height: 4；旧设计稿写 2pt 是旧稿值；圆点 12pt）。
    public var progressThickness: Double = 4
    public var progressThumbSize: Double = 12
    public var timeFontSize: Double = 12
    public var controlTopGap: Double = 10
    public var playDiameter: Double = 64
    public var playIconSize: Double = 24
    public var transportIconSize: Double = 22
    public var transportLabelSize: Double = 11
    public var controlSpacing: Double = 24
    public var bottomPadding: Double = 8
    public var topBarTitleSize: Double = 15
    public var topBarIconSize: Double = 18
    public var backdropBlur: Double = 46
    public var backdropDimTop: Double = 0.30
    public var backdropDimBottom: Double = 0.82

    public init() {}
}

public struct LyricVisualTuning: Codable, Equatable, Sendable {
    public var fontSize: Double = 22
    public var largeFontSize: Double = 28
    public var extraLargeFontSize: Double = 34
    public var otherFontSize: Double = 17
    public var lineSpacing: Double = 3
    public var horizontalPadding: Double = 24
    public var currentWeight: TuningFontWeight = .bold
    public var currentColor: TuningColorRole = .white
    public var currentOpacity: Double = 1.0
    public var otherOpacity: Double = 0.55
    public var centerOffset: Double = 0
    public var metaFontSize: Double = 13
    public var offsetButtonHeight: Double = 34
    public var topBarTitleSize: Double = 15
    public var autoReturnSeconds: Double = 4.0

    public init() {}
}

public struct ChromeVisualTuning: Codable, Equatable, Sendable {
    public var tabBarHeight: Double = 58
    public var tabIconSize: Double = 19
    public var tabLabelSize: Double = 10
    public var tabPillHeight: Double = 34
    public var tabPillOpacity: Double = 0.10
    public var miniHeight: Double = 56
    public var miniCoverSide: Double = 40
    public var miniCornerRadius: Double = 12
    public var miniHorizontalInset: Double = 8
    public var miniTitleSize: Double = 15
    public var miniSubtitleSize: Double = 12
    public var miniProgressHeight: Double = 2
    public var miniButtonSide: Double = 44
    public var rowMinHeight: Double = 72
    public var rowArtworkSide: Double = 52
    public var rowArtworkRadius: Double = 8
    public var rowTitleSize: Double = 17
    public var rowSubtitleSize: Double = 15
    public var rowMetaSize: Double = 13

    public init() {}
}

public extension ChromeVisualTuning {
    /// 列表行总高 = 内容最小高（`rowMinHeight`，默认 72）+ 上下 4×2（旧版 80）。
    var rowTotalHeight: Double { rowMinHeight + RowLayoutPolicy.verticalInset * 2 }
}

public struct VisualTuningValues: Codable, Equatable, Sendable {
    public var player: PlayerVisualTuning
    public var lyrics: LyricVisualTuning
    public var chrome: ChromeVisualTuning

    public init(player: PlayerVisualTuning = PlayerVisualTuning(),
                lyrics: LyricVisualTuning = LyricVisualTuning(),
                chrome: ChromeVisualTuning = ChromeVisualTuning()) {
        self.player = player
        self.lyrics = lyrics
        self.chrome = chrome
    }

    public static let `default` = VisualTuningValues()
}

/// `Documents/ui-tuning.json` 的文档结构：记录来源版本与保存时间，数值在 `values`。
public struct VisualTuningDocument: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let appVersion: String
    public let build: String
    public let savedAt: String
    public let values: VisualTuningValues

    public init(schemaVersion: Int = 1,
                appVersion: String,
                build: String,
                savedAt: String,
                values: VisualTuningValues) {
        self.schemaVersion = schemaVersion
        self.appVersion = appVersion
        self.build = build
        self.savedAt = savedAt
        self.values = values
    }
}

/// 调参值的 JSON 编解码（纯逻辑，供 App 的 `UITuningStore` 与测试共用）。
public enum VisualTuningCodec {
    public static func encode(_ values: VisualTuningValues,
                              appVersion: String,
                              build: String,
                              savedAt: Date,
                              timeZone: TimeZone = .current) -> Data? {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        let document = VisualTuningDocument(appVersion: appVersion,
                                            build: build,
                                            savedAt: formatter.string(from: savedAt),
                                            values: values)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            return try encoder.encode(document)
        } catch {
            return nil
        }
    }

    public static func decode(_ data: Data) -> VisualTuningValues? {
        let document: VisualTuningDocument
        do {
            document = try JSONDecoder().decode(VisualTuningDocument.self, from: data)
        } catch {
            return nil
        }
        guard document.schemaVersion == 1 else { return nil }
        return document.values
    }
}
