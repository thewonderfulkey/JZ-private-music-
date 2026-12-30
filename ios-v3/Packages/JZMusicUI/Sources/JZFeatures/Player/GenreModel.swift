import Foundation
import JZCore
import JZDomain
import Observation

/// 播放页曲风视图状态（T81/T82）：唯一真值仍是 `GenreStore`（JZDomain）；本类型只负责
/// 当前曲目的异步读取（含按需外部补全的录音种子）与手改/解锁后的刷新，不另存一份持久化数据。
@MainActor
@Observable
public final class GenreModel {
    public private(set) var trackID: TrackID?
    public private(set) var tags: [String] = []
    public private(set) var source: GenreSource?
    public private(set) var externalSource: GenreSource?
    public private(set) var externalSources: [GenreSource] = []
    public private(set) var isLocked = false

    private let store: GenreStore
    /// 切歌竞态闸：旧曲目的异步结果不得覆盖当前曲目。
    @ObservationIgnored private var generation = 0

    public init(store: GenreStore) {
        self.store = store
    }

    /// 展示用受控标签；未知/无可靠来源返回「未分类」。
    public var displayTags: [String] { GenreVocabulary.display(tags) }

    public var summary: String { displayTags.joined(separator: "，") }

    public var sourceLabel: String {
        if isLocked || source == .user { return "手动锁定" }
        let labels = (externalSources.isEmpty ? externalSource.map { [$0] } ?? [] : externalSources)
            .map(Self.sourceName)
        let complement = labels.isEmpty ? "" : labels.joined(separator: "、") + " 补全"
        switch source {
        case .localFile: return complement.isEmpty ? "本地标签" : "本地标签 + \(complement)"
        case .itunes, .lastFM, .qq, .kugou, .netease:
            return complement.isEmpty ? "自动补全" : complement
        case .user: return "手动锁定"
        case nil: return tags.isEmpty ? GenreVocabulary.unknown : complement
        }
    }

    private static func sourceName(_ source: GenreSource) -> String {
        switch source {
        case .itunes: return "iTunes"
        case .lastFM: return "Last.fm"
        case .qq: return "QQ音乐"
        case .kugou: return "酷狗"
        case .netease: return "网易云"
        case .localFile: return "本地标签"
        case .user: return "手动"
        }
    }

    /// 读取当前曲目：先走 `GenreStore`（用户锁定/缓存 → 本地标签），可靠标签不足目标线时
    /// 用当前曲目的录音元数据按需补全（外部来源只在 Store 内按 TTL/会话去重调用）。
    /// - `allowExternal == false`：只读本地/缓存（T87：播放解析期间不与取流抢网络，
    ///   等播放进入 playing/paused 再由 PlayerScreen 触发外部补全）。
    public func load(for track: DisplayedTrack?, allowExternal: Bool = true) async {
        generation &+= 1
        let token = generation
        guard let track else {
            trackID = nil
            tags = []
            source = nil
            externalSource = nil
            externalSources = []
            isLocked = false
            return
        }
        let id = track.id
        if trackID != id {
            trackID = id
            tags = []
            source = nil
            externalSource = nil
            externalSources = []
            isLocked = false
        }
        let seed = allowExternal
            ? GenreLookupSeed(title: track.title, artists: track.artists,
                              album: track.album, duration: track.duration)
            : nil
        _ = await store.genres(for: id, seed: seed)
        let record = await store.record(for: id)
        guard token == generation, trackID == id else { return }
        apply(record)
    }

    /// 用户手改并锁定（归一化与配额只在 `GenreStore`/`GenreVocabulary`）。
    public func setUserGenres(_ raw: [String]) async {
        guard let id = trackID else { return }
        _ = await store.setUserGenres(raw, for: id)
        let record = await store.record(for: id)
        guard trackID == id else { return }
        apply(record)
    }

    /// 恢复自动：解除锁定并回到本地标签/未分类（下次加载可重新外部补全）。
    public func clearUserLock() async {
        guard let id = trackID else { return }
        await store.clearUserLock(for: id)
        _ = await store.genres(for: id)
        let record = await store.record(for: id)
        guard trackID == id else { return }
        apply(record)
    }

    private func apply(_ record: GenreRecord?) {
        tags = record?.tags ?? []
        source = record?.source
        externalSource = record?.externalSource
        externalSources = record?.externalSources ?? record?.externalSource.map { [$0] } ?? []
        isLocked = record?.locked ?? false
    }
}
