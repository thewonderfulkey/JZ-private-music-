import Foundation

/// 分享策略（T106）：卡片尺寸、取图尺寸、临时目录名只在这里出现一次。
/// 临时歌曲下载的超时/重试沿用 `TimeBudget` 与 `DownloadPolicies`（复用同一 DownloadEngine）。
public enum SharePolicies {
    /// 分享卡片逻辑画布（pt）：3:4 竖版；ImageRenderer 以 `cardRenderScale` 输出 1080×1440。
    public static let cardPointWidth: Double = 360
    public static let cardPointHeight: Double = 480
    public static let cardRenderScale: Double = 3
    /// 卡片/歌曲界面取封面的解码边长上限（与自动回填同口径，走唯一 RemoteImageLoading）。
    public static let coverMaxPixel: Int = 1024
    /// 系统临时目录下的分享文件根目录名（临时歌曲下载 = JZShare/<requestID>/<fileName>）。
    public static let temporaryDirectoryName = "JZShare"
    /// 系统分享卡片 PNG 的临时目录名（presenter 分享结束后自行清理）。
    public static let cardImageDirectoryName = "JZShareImage"
    // T108 分享歌曲口径（规则在引擎里，这里不复制第二份）：
    // ①已下载（任意档）→ 直接用用户文件分享，不删；
    // ②未下载 → 跟播放同一条取流口径（本地文件/播放缓存优先，本平台/跨平台先到先用，
    //   `StreamServing.resolve(_:intent:before:)`，不召回全部源按音质排序），
    //   取到什么音质就分享什么音质（不弹低档确认）；
    // ③播放缓存命中 → 复制到 `JZShare` 临时目录后内嵌信息再分享，不重新取流、不动缓存原件。
    /// 卡片 PNG 建议文件名（不含歌曲数据，避免文件名泄漏）。
    public static let cardFileName = "JZ-Share-Card.png"
}

/// 别名：分享歌曲/卡片共用同一份策略表（数字只在这里出现一次，G01）。
public typealias ShareSongPolicies = SharePolicies
