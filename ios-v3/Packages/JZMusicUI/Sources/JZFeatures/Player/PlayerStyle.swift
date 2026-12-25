import SwiftUI
import JZCore
import JZUI

/// 播放页/歌词的非调参常量（可调视觉值一律来自 `PlayerVisualTuning` / `LyricVisualTuning`）。
/// 固定深色沉浸页：文字/图标只用白与黑（按透明度分层），主色沿用 `Palette.accent`（暗色朱砂）。
enum PlayerLayout {
    // 命中区与边距
    static let tapSide: CGFloat = 44
    static let topBarTopPadding: CGFloat = 4
    static let sideMargin: CGFloat = 16
    static let quickMargin: CGFloat = 12

    // 封面边长：min(上限, max(140, min(宽-64, (高-360)*0.72)))（旧版公式；小屏自动缩小不挤）
    static let coverMinSide: CGFloat = 140
    static let coverWidthInset: CGFloat = 64
    static let coverHeightReserve: CGFloat = 360
    static let coverHeightFactor: CGFloat = 0.72
    // 失败重试行 / 心动理由条出现时，从可用高度里预留，避免小屏或长标题时封面态内容顶到进度行
    static let failureReserve: CGFloat = 76
    static let heartbeatReserve: CGFloat = 48

    // 背景：封面放大 1.2 + 模糊 + 0.85 + 三停压暗（顶 0.30 / 中 0.10 / 底 0.82）
    static let backdropScale: CGFloat = 1.2
    static let backdropCoverOpacity: Double = 0.85
    static let backdropMidDim: Double = 0.10

    // 封面舞台：22 圆角（调参）/ white 0.12 0.5pt 描边 / black 0.45 r26 y12 阴影
    static let coverStrokeOpacity: Double = 0.12
    static let coverStrokeWidth: CGFloat = 0.5
    static let coverShadowOpacity: Double = 0.45
    static let coverShadowRadius: CGFloat = 26
    static let coverShadowY: CGFloat = 12

    // 固定暗色页文字/图标透明度
    static let artistOpacity: Double = 0.72
    static let hintOpacity: Double = 0.42
    static let chipTextOpacity: Double = 0.78
    static let chipFillOpacity: Double = 0.10
    static let chipStrokeOpacity: Double = 0.18
    static let quickIconOpacity: Double = 0.82
    static let quickLabelOpacity: Double = 0.58
    static let transportIconOpacity: Double = 0.85
    static let transportLabelOpacity: Double = 0.58
    static let timeOpacity: Double = 0.62
    static let topBarTitleOpacity: Double = 0.65
    static let topBarCoverOpacity: Double = 0.80
    static let lyricMetaOpacity: Double = 0.45
    static let lyricOffsetOpacity: Double = 0.55
    static let lyricPillTextOpacity: Double = 0.82
    static let lyricPillFillOpacity: Double = 0.10
    /// 当前/焦点歌词行的常显白底（滚动跟随时也保持可见，参考网易云白色焦点条）。
    static let lyricHighlightFillOpacity: Double = 0.14
    static let lyricPillStrokeOpacity: Double = 0.16

    // 进度条 / 拖动
    static let progressTrackOpacity: Double = 0.20
    static let accessibilitySeekStep: Double = 5
    static let dragFadeDistance: CGFloat = 700
    static let dragMinOpacity: Double = 0.35

    // 歌词：行距 16、中线向上下渐隐（邻行按距离变淡）、拖动阈值 10pt、未唱词 0.45
    static let lyricRowSpacing: CGFloat = 16
    static let lyricDragDistance: CGFloat = 10
    static let lyricUnsungOpacity: Double = 0.45
    static let lyricFadeStart: CGFloat = 0.50
    static let lyricFadeEnd: CGFloat = 0.50
    /// 非当前行视觉缩排比例（基准行高槽位按当前行字号预留）。
    static let lyricOtherScale: CGFloat = 0.94
    /// 手动浏览时离中心最近的非当前行的视觉放大上限（当前播放行保持 1.0）。
    static let lyricFocusScale: CGFloat = 1.04
    /// 邻行视觉焦点距离上限：达到后统一按最远档，避免远处行继续变小/变淡。
    static let lyricFocusDistanceCap: Int = 3
    /// 非当前行透明度下限占比：`otherOpacity × (floor + (1-floor) × proximity)`，防止远处行过黑。
    static let lyricOtherOpacityFloor: Double = 0.45
    /// 行高槽位 = 当前行字号 × 该系数（覆盖字体行高，避免换行时行高跳动）。
    static let lyricLineHeightFactor: CGFloat = 1.25
    static let lyricMinVerticalPad: CGFloat = 80
    static let lyricCenterRatio: CGFloat = 0.42
    static let lyricBackBottomPadding: CGFloat = 8
    /// 歌词滚动区坐标空间名（行中心点 → 手动浏览选居中行）。
    static let lyricViewportCoordinateSpace = "player.lyrics.viewport"
    /// 初次进入歌词 / 歌词载入后，等布局落定再居中当前行的一小段让帧（约 50ms）。
    static let initialScrollSettleNanos: UInt64 = 50_000_000

    // 事实胶囊：实测码率 ≥ 296 kbps 记「320k 档」（与旧版口径一致）
    static let highBitrateKbps: Int64 = 296

    /// 歌词行距视觉焦点的档位可见度：0=焦点 / 1=相邻 / 2=隔行 / ≥3=更远。
    static func lyricProximity(distance: Int) -> Double {
        switch distance {
        case 0: return 1.0
        case 1: return 0.65
        case 2: return 0.35
        default: return 0.10
        }
    }

    static func coverSide(width: CGFloat, height: CGFloat, maxSide: Double) -> CGFloat {
        let byWidth = width - coverWidthInset
        let byHeight = (height - coverHeightReserve) * coverHeightFactor
        return min(CGFloat(maxSide), max(coverMinSide, min(byWidth, byHeight)))
    }
}

/// 播放页非错误类状态文案（失败/空态/重试一律来自 `FailureCopy`，不在这里）。
enum PlayerCopy {
    /// 已过解析、正在起播（`PlaybackPhase.loading`）的等待提示；解析中复用 `FailureCopy.downloadPreparing`。
    static let loadingSource = "正在加载音源…"
}
