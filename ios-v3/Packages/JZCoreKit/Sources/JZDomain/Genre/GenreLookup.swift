import Foundation
import JZCore

/// 曲风外部补全的查询种子（T82）：只用当前曲目的录音元数据，不带用户文件内容。
public struct GenreLookupSeed: Sendable, Equatable {
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval

    public init(title: String, artists: [String], album: String = "", duration: TimeInterval = 0) {
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
    }

    public var recordingRef: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album,
                     duration: duration > 0 ? duration : nil)
    }
}

/// 外部来源的单次查询结果（原始标签由 GenreStore 统一归一化/合并）。
public struct GenreLookupResult: Sendable, Equatable {
    public let tags: [String]
    public let releaseYear: Int?
    public let source: GenreSource

    public init(tags: [String], releaseYear: Int? = nil, source: GenreSource) {
        self.tags = tags
        self.releaseYear = releaseYear
        self.source = source
    }
}

/// 外部查询结果 + 是否遇到 403/429（限流红线：后台批量必须立即停）。
public struct GenreLookupOutcome: Sendable, Equatable {
    public let result: GenreLookupResult?
    public let rateLimited: Bool

    public init(result: GenreLookupResult? = nil, rateLimited: Bool = false) {
        self.result = result
        self.rateLimited = rateLimited
    }
}

/// 曲风外部补全来源（T82/T84）：Last.fm（有 key 时）优先、iTunes/QQ/酷狗/网易依次补缺；未命中/失败返回 nil。
public protocol GenreLookupProviding: Sendable {
    func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult?
    /// 带限流信号的查询；旧/测试替身默认沿用 `lookup` 且不报限流。
    func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome
}

public extension GenreLookupProviding {
    func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        GenreLookupOutcome(result: await lookup(seed))
    }
}
