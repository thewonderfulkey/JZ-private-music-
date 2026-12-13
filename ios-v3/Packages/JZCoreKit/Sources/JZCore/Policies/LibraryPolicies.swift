import Foundation

/// 收藏 / 最近 / 识曲历史的上限（NFR-ARCH-007：阈值只在这里出现一次）。
/// 搜索历史上限既有的 `SearchPagingPolicy.historyLimit` 不重复定义。
public enum LibraryLimits {
    public static let favorites = 2_000
    public static let recentPlays = 50
    public static let recognizeHistory = 50
}
