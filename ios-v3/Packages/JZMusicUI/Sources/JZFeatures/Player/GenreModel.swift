import Foundation
import JZCore
import JZDomain
import Observation

/// 播放页曲风视图状态（T81）：唯一真值仍是 `GenreStore`（JZDomain）；本类型只负责
/// 当前曲目的异步读取与手改/解锁后的刷新，不另存一份持久化数据。
@MainActor
@Observable
public final class GenreModel {
    public private(set) var trackID: TrackID?
    public private(set) var tags: [String] = []
    public private(set) var source: GenreSource?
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
        switch source {
        case .user: return "手动锁定"
        case .localFile: return "本地标签"
        case .itunes: return "iTunes 补全"
        case .lastFM: return "Last.fm 补全"
        case nil: return GenreVocabulary.unknown
        }
    }

    /// 读取当前曲目：先走 `GenreStore`（用户锁定/缓存 → 本地文件 GENRE），取不到即未分类。
    public func load(for id: TrackID?) async {
        generation &+= 1
        let token = generation
        guard let id else {
            trackID = nil
            tags = []
            source = nil
            isLocked = false
            return
        }
        if trackID != id {
            trackID = id
            tags = []
            source = nil
            isLocked = false
        }
        _ = await store.genres(for: id)
        let record = await store.record(for: id)
        guard token == generation, trackID == id else { return }
        apply(record)
    }

    /// 用户手改并锁定（归一化与上限 3 只在 `GenreStore`/`GenreVocabulary`）。
    public func setUserGenres(_ raw: [String]) async {
        guard let id = trackID else { return }
        _ = await store.setUserGenres(raw, for: id)
        let record = await store.record(for: id)
        guard trackID == id else { return }
        apply(record)
    }

    /// 恢复自动：解除锁定并回到本地 GENRE/未分类。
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
        isLocked = record?.locked ?? false
    }
}
