import CoreGraphics

/// 助眠页 / 侧栏 / 音量弹层的布局常量唯一出处（仿 `DiscoverHomeMetrics`）。
///
/// 只放尺寸、动画时长与透明度等视觉常量；业务阈值（定时档位、淡出秒数、缓存上限）
/// 一律来自 `SleepPolicies`，不在这里重复。
enum SleepMetrics {
    // MARK: - 侧栏

    static let sidebarWidth: CGFloat = 300
    static let scrimOpacity: Double = 0.45
    static let stateAnimation = 0.22
    static let dragStart: CGFloat = 12
    static let dismissDrag: CGFloat = 40

    // MARK: - 通用命中区 / 弹窗

    static let hitSide: CGFloat = 44
    static let dialogWidth: CGFloat = 320
    static let disabledOpacity: Double = 0.45

    // MARK: - 卡片 / 网格

    static let tileIconSide: CGFloat = 52
    static let tileMinHeight: CGFloat = 74
    static let nameHitHeight: CGFloat = 24
    static let nameMinScale: CGFloat = 0.85
    static let selectedFillOpacity: Double = 0.10
    static let selectedStrokeOpacity: Double = 0.45
    static let captionDimOpacity: Double = 0.86
    static let gridColumns: Int = 2

    // MARK: - 组合条

    static let presetCardWidth: CGFloat = 148
    static let presetCardHeight: CGFloat = 78
    static let presetDeleteReserve: CGFloat = 36
    static let deleteHitSide: CGFloat = 44
    static let saveCardDash: CGFloat = 5

    // MARK: - 分类胶囊

    static let categoryCapsuleMinHeight: CGFloat = 36

    // MARK: - 混音条

    static let mixBarToggleSide: CGFloat = 44
    static let resetSide: CGFloat = 44

    // MARK: - 定时 / 音量弹层

    static let timerRefresh = 1.0
    /// 音量弹层高度：标题 44 + 滑杆 + 下载行 44 + 开关层 44 + 间距/安全区；300 保证 4 行都可见可点
    /// （220 在带 Home Indicator 的机型上会压到底部开关层；旧调研的 220 仅作视觉参考）。
    static let volumeSheetHeight: CGFloat = 300
    static let levelReadoutWidth: CGFloat = 68
}
