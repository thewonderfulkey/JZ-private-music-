import Foundation

/// M7-S3 助眠的唯一数字源（FR-SLEEP-001~008；G01 只允许 TimeBudget / Policies 写阈值）。
///
/// 口径（老板 2026-12-18 拍板，调研推荐 A）：
/// - 定时 15/30/60/90 分钟或自定义 1–720 分钟；到点先 30 秒线性淡出再停（D5）；
/// - 默认单层音量 0.70，范围 0…1；等响度 trim = 1/√n（`SleepMixRule`）；
/// - 缓存上限 200MB（只约束 cache，不淘汰 downloads）；单文件上限 200MB；
/// - 缓存/下载沿用旧目录名 `SleepSounds`（升级后旧下载仍可用，D2）；
/// - 自定义组合上限：不新增限制（D6）。
public enum SleepPolicies {
    // MARK: - 定时与淡出

    /// 定时菜单四档（分钟；顺序即 UI 顺序）。
    public static let timerChoices: [Int] = [15, 30, 60, 90]
    /// 自定义定时范围（分钟，含端点）。
    public static let customTimerRange: ClosedRange<Int> = 1...720
    /// 到点后的线性淡出总时长（秒，FR-SLEEP-004）。
    public static let fadeOutSeconds: TimeInterval = 30
    /// 引擎节拍：层包络淡入/淡出与 30s 淡出共用（1/30s；仅在有包络运动或淡出时开）。
    public static let tickSeconds: TimeInterval = 1.0 / 30.0
    /// 30Hz 下一拍层包络变化量：约 0.5s 走完 0→1（旧版 1/15）。
    public static let layerFadeStep: Float = 1.0 / 15.0

    // MARK: - 混音

    /// 单层默认音量（旧版 0.7）。
    public static let defaultLayerVolume: Float = 0.7
    /// 单层音量范围（滑杆 0…100%）。
    public static let layerVolumeRange: ClosedRange<Float> = 0...1

    // MARK: - 资产

    /// 播放缓存上限（字节；旧版 200MB，只约束 cache）。
    public static let cacheMaxBytes: Int64 = 200 * 1024 * 1024
    /// 单个环境音文件上限（字节；防异常大文件爆盘，D6）。
    public static let maxAssetBytes: Int64 = 200 * 1024 * 1024
    /// 预热并发上限（12-21 拍板：进页/切分类预热当前分类 + 6 套内置组合层；遵守 NFR-PERF-007 禁止无上限并发）。
    public static let prefetchConcurrency: Int = 2
    /// 计时诊断毫秒换算（只用于 `sleep.prepare:timing`/`sleep.preset:timing`/`sleep.warmup:*` payload，不是业务阈值）。
    public static let millisecondsPerSecond: Double = 1000
    /// 旧版目录名（`Library/Application Support/SleepSounds` / `Library/Caches/SleepSounds`，D2）。
    public static let downloadFolderName = "SleepSounds"
    public static let cacheFolderName = "SleepSounds"

    // MARK: - 组合

    /// 自定义组合落盘路径（唯一源；同时登记在 `MigrationPaths`/`LegacyLayout` 说明里）。
    public static let presetsPath = "Data/SleepPresets.json"

    // MARK: - 资产校验

    /// 允许的音频扩展名：与 `StreamPolicies.playableContainers` 同源（不另写第二份扩展名表）。
    public static var playableExtensions: Set<String> {
        Set(StreamPolicies.playableContainers.map(\.fileExtension))
    }
}
