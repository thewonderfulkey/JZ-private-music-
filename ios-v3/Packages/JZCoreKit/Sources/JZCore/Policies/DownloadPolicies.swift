import Foundation

/// 下载规则（数字只在这里出现一次，G01）。
public enum DownloadPolicies {
    /// 下载目录（Documents/Downloads，与旧线一致，文件 App 可见）
    public static let directoryName = "Downloads"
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
