import Foundation

/// 文件里此刻真实有什么（FR-LIB-004「文件是真相」，D-18）：
/// 每次导入 / 刷新对齐 / 写回后都重新读一遍，不拿接口自报或内存猜测。
///
/// 放在 JZCore 是因为下载记录的内存投影 `DownloadItem` 要带它（列表与文件真相必须同一次读写），
/// 领域层 `JZDomain/LocalLibrary` 直接复用同一个类型（不另造一份）。
public struct LocalFileFacts: Codable, Equatable, Sendable {
    public var title: String?
    public var artist: String?
    public var album: String?
    public var lyrics: String?
    /// 文件内嵌 GENRE 原文（T81；读取口径，不参与写回对齐）。
    public var genre: String?
    /// 文件内嵌年份（T82；只读，用于推导年代标签，不参与写回对齐）。
    public var year: Int?
    public var duration: TimeInterval?
    public var hasCover: Bool
    public var container: AudioContainer?
    /// 容器坏 / 读不了：记录保留但标不可读（不丢文件、不假装读到）
    public var unreadable: Bool

    public init(title: String? = nil, artist: String? = nil, album: String? = nil,
                lyrics: String? = nil, genre: String? = nil, year: Int? = nil,
                duration: TimeInterval? = nil,
                hasCover: Bool = false, container: AudioContainer? = nil,
                unreadable: Bool = false) {
        self.title = title
        self.artist = artist
        self.album = album
        self.lyrics = lyrics
        self.genre = genre
        self.year = year
        self.duration = duration
        self.hasCover = hasCover
        self.container = container
        self.unreadable = unreadable
    }

    public var isEmpty: Bool {
        [title, artist, album, lyrics].allSatisfy { ($0 ?? "").isEmpty } && !hasCover
    }

    public var missingFields: [LocalLibraryPolicies.Alignment.Field] {
        var missing: [LocalLibraryPolicies.Alignment.Field] = []
        if (title ?? "").isEmpty { missing.append(.title) }
        if (artist ?? "").isEmpty { missing.append(.artist) }
        if (album ?? "").isEmpty { missing.append(.album) }
        if (lyrics ?? "").isEmpty { missing.append(.lyrics) }
        if !hasCover { missing.append(.cover) }
        if (duration ?? 0) <= 0 { missing.append(.duration) }
        return missing
    }

    public func value(for field: LocalLibraryPolicies.Alignment.Field) -> String? {
        switch field {
        case .title: return title
        case .artist: return artist
        case .album: return album
        case .lyrics: return lyrics
        case .cover: return hasCover ? "has" : nil
        case .duration: return duration.map { String(Int($0)) }
        }
    }
}
