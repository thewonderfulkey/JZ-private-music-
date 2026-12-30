import CoreGraphics

/// 助眠页 / 音量弹层的布局常量唯一出处（仿 `DiscoverHomeMetrics`）。
///
/// 只放尺寸、动画时长与透明度等视觉常量；业务阈值（定时档位、淡出秒数、缓存上限）
/// 一律来自 `SleepPolicies`，不在这里重复。尺寸对齐旧版 `SleepView`：
/// 预设卡 148×78、瓦片 74 高 / 左 52 色块 / 卡内 11pt 滑杆、分类胶囊 12/7 内边距、
/// 混音条 46 朱砂圆播放 + 40 重置圆（外 44 命中）。
enum SleepMetrics {
    // MARK: - 侧栏（`SidebarOverlay` 共用）

    static let sidebarWidth: CGFloat = 300
    static let scrimOpacity: Double = 0.45
    static let stateAnimation = 0.22
    static let dragStart: CGFloat = 12
    static let dismissDrag: CGFloat = 40

    // MARK: - 通用命中区 / 弹窗

    static let hitSide: CGFloat = 44
    static let dialogWidth: CGFloat = 320
    static let disabledOpacity: Double = 0.45

    // MARK: - 卡片 / 网格（旧版 `SleepTile`）

    static let tileHeight: CGFloat = 74
    static let tileIconSide: CGFloat = 52
    static let tileTextPaddingH: CGFloat = 10
    static let tileTextPaddingV: CGFloat = 8
    static let tileTextSpacing: CGFloat = 2
    static let nameHitHeight: CGFloat = 24
    static let nameMinScale: CGFloat = 0.85
    static let selectedFillOpacity: Double = 0.10
    static let selectedStrokeOpacity: Double = 0.45
    static let captionDimOpacity: Double = 0.86
    static let gridColumns: Int = 2

    // MARK: - 卡内迷你滑杆（旧版 `MiniSlider`：11pt 圆点 / 3pt 轨道 / 16pt 行高）

    static let miniSliderKnobSide: CGFloat = 11
    static let miniSliderTrackHeight: CGFloat = 3
    static let miniSliderTrackOpacity: Double = 0.12
    static let miniSliderRowHeight: CGFloat = 16

    // MARK: - 组合条（旧版 148×78 卡、圆角 12；保存卡虚线 [4,3] 朱砂 0.45）

    static let presetCardWidth: CGFloat = 148
    static let presetCardHeight: CGFloat = 78
    static let presetDeleteReserve: CGFloat = 36
    static let deleteHitSide: CGFloat = 44
    static let customBadgeOpacity: Double = 0.70
    static let saveCardDash: [CGFloat] = [4, 3]

    // MARK: - 分类胶囊（旧版内边距 12/7；外 44 命中区）

    static let categoryCapsuleVerticalPadding: CGFloat = 7

    // MARK: - 混音条（旧版 46 朱砂圆播放 / 40 重置圆 / 纸浮卡圆角 20 + 阴影 0.12/12/y4）

    static let mixBarToggleSide: CGFloat = 46
    static let mixBarResetSide: CGFloat = 40
    static let mixBarResetHitSide: CGFloat = 44
    static let mixBarShadowOpacity: Double = 0.12
    static let mixBarShadowRadius: CGFloat = 12
    static let mixBarShadowY: CGFloat = 4

    // MARK: - 定时 / 音量弹层

    static let timerRefresh = 1.0
    /// 音量弹层高度 = 旧版 220（U63）。v3 内容 4 行（标题 44 + 滑杆 31 + 下载 44 + 开关层 44 + 间距/内边距）
    /// 实测 207pt、且在弹层内容区里居中（`m7-ds02-06-sheet.png` 300 弹层：内容 207、上下各 46.5；
    /// CI 模拟器同款 402×874 实测 206.6）：220 的内容区仍能居中放下 4 行（上下各约 6.5pt），
    /// 滑杆/下载/开关层均可见可点。
    /// 注意：`4432bd56` 曾以「220 在带 Home Indicator 机型上会压到底部开关层」为由调到 300；本批按实测几何
    /// 改回 220。若 CI/真机复验发现开关层被裁，改回 300 只需改这一处。
    static let volumeSheetHeight: CGFloat = 220
    /// 钢琴弹层：标题 + 当前曲 + 滑杆 + 下一首/模式 + 开关（5 行，无下载行）。
    static let pianoSheetHeight: CGFloat = 286
    static let levelReadoutWidth: CGFloat = 68
}
