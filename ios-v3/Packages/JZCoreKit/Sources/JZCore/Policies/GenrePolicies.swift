import Foundation

/// 曲风存储口径（T81）：唯一落盘路径与来源优先级。
public enum GenrePolicies {
    /// GenreStore 落盘路径（唯一真源；不复制到下载/收藏记录）。
    public static let storePath = "Data/GenreStore.json"
}
