import Foundation

/// 下载规则（数字只在这里出现一次，G01）。
public enum DownloadPolicies {
    /// 下载落盘目录（与旧版一致：`Documents/Download/Music`，文件 App 可见、本地播放器也认这一处）
    public static let musicDirectory = "Download/Music"
    /// 旁车目录（封面 / 歌词）
    public static let coverDirectory = "Download/Cover"
    public static let lyricsDirectory = "Download/Lyrics"
    /// 下载记录（M1 迁移目标同一路径，唯一一份）
    public static let recordsPath = "Data/Downloads.json"
    /// 单文件前台下载的硬截止
    public static let fileBudget = Duration.seconds(120)
    /// 单文件体积上限：超过就不是一首歌（防把视频/压缩包当歌下）
    public static let maxFileBytes: Int64 = 200 * 1024 * 1024
    /// 文件名分隔符：`歌手 - 歌名`
    public static let fileNameSeparator = " - "
    /// 文件名长度上限（防止超长文件名在文件 App 里打不开）
    public static let fileNameMaxLength = 120
    /// 文件名里不允许出现的字符（跨平台安全）
    public static let forbiddenFileNameCharacters = CharacterSet(charactersIn: "/\\:*?\"<>|")

    // ── 完整性校验（FR-DL-004）──
    /// 实收体积必须达到声明体积的这个比例
    public static let sizeTolerance = 0.95
    /// 校验回读的文件头字节数
    public static let verifyHeadBytes = 4096

    // ── 队列与进度（FR-DL-008 / FR-DL-012）──
    /// 同时进行的传输条数
    public static let maxConcurrentTransfers = 2
    /// 进度事件的最小步进（收到进度小于它就不刷 UI，避免每 KB 重绘）
    public static let progressStep = 0.02

    // ── 后台与通知（FR-DL-005）──
    /// 后台 URLSession 标识（AppDelegate 恢复会话靠它，改了就接不回旧任务）
    public static let backgroundSessionIdentifier = "com.jz.musichelper.downloads"
    /// 完成通知标识前缀（同一条记录只留一条通知）
    public static let notificationIdentifierPrefix = "jz.download.completed."

    // ── 体积文案（ByteText 专用）──
    public static let bytesPerKilobyte: Int64 = 1_024
    public static let bytesPerMegabyte: Int64 = 1_048_576
    public static let bytesPerGigabyte: Int64 = 1_073_741_824
    public static let bytesPerTerabyte: Int64 = 1_099_511_627_776
    /// 当前单位下 ≥10 时不再显示小数（1.0 MB / 15 MB / 25 GB）
    public static let tenMegabytes = 10.0

    // ── 头图时长摘要（U55「我的下载」摘要文案专用）──
    public static let secondsPerMinute = 60
    public static let secondsPerHour = 3600

    // ── 头部歌手胶囊（旧版 `topArtistGroups` = 条数最多的前 12 位）──
    /// 头部只渲染前 N 位歌手胶囊（其余在「全部歌手」菜单；避免大库把数百位歌手全建视图）。
    public static let headerArtistChips = 12

    // ── 头部路径行（旧版 `DownloadPathRules.foldersSummary` 同款）──
    /// 保存位置根目录下的三个子目录摘要（`Music · Lyrics · Cover`）。
    public static var foldersSummary: String {
        [musicDirectory, lyricsDirectory, coverDirectory]
            .compactMap { $0.split(separator: "/").last.map(String.init) }
            .joined(separator: " · ")
    }
}

public extension QualityTier {
    /// 档位高低（用于"只拿到低档必须先问"）。
    var rank: Int {
        switch self {
        case .standard: return 0
        case .high: return 1
        case .lossless: return 2
        }
    }
}
