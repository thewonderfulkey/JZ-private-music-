import Foundation
import JZCore

/// 一条词源适配器：只负责"拿到候选"，不判身份、不选词、不缓存。
public protocol LyricsAdapting: Sendable {
    var source: LyricsSourceID { get }
    var role: LyricsSourceRole { get }
    func candidates(for song: DisplayedTrack,
                    before deadline: Deadline) async -> LyricsFetchResult
}

/// 取词唯一入口（FR-LYR-001）：Feature 层只能调它。
public protocol LyricsServing: Sendable {
    func lyrics(for song: DisplayedTrack, audioDuration: TimeInterval) async -> LyricsOutcome
}

/// 本地旁车歌词来源：只按 TrackID 精确返回文本，不搜歌、不猜歌。
public protocol LocalLyricsProviding: Sendable {
    func lyricsText(for track: TrackID) async -> String?
}

/// 歌词缓存（4h TTL、带身份、可配条数）。
public protocol LyricsCachePort: Sendable {
    func entry(for track: TrackID) async -> LyricsCacheEntry?
    func store(_ entry: LyricsCacheEntry, for track: TrackID) async
    func count() async -> Int
    func clear() async
    func limit() async -> Int
}

/// 单曲偏移（FR-LYR-005）。
public protocol LyricsOffsetStoring: Sendable {
    func offset(for track: TrackID) async -> LyricsOffset
    func setOffset(_ offset: LyricsOffset, for track: TrackID) async
    func clearAll() async
}
