import Foundation
import JZCore
import JZDomain
import Observation

/// 播放页曲风视图状态（T81/T82/T89/T90）：唯一真值仍是 `GenreStore`（JZDomain）；本类型只负责
/// 当前曲目的只读展示（本地/缓存立即显示）与把补齐请求交给唯一后台预取队列，不另存持久化数据。
@MainActor
@Observable
public final class GenreModel {
    public private(set) var trackID: TrackID?
    public private(set) var tags: [String] = []
    public private(set) var source: GenreSource?
    public private(set) var externalSource: GenreSource?
    public private(set) var externalSources: [GenreSource] = []

    private let store: GenreStore
    /// T90/T91：后台唯一补全队列；nil（demo/测试）时退回本地只读。
    private let prefetcher: (any GenrePrefetchEnqueuing)?
    /// 切歌竞态闸：旧曲目的异步结果不得覆盖当前曲目。
    @ObservationIgnored private var generation = 0
    /// 当前曲的后台补齐刷新任务（切歌/换态时取消旧任务；不阻塞视图加载）。
    @ObservationIgnored private var prefetchTask: Task<Void, Never>?

    public init(store: GenreStore, prefetcher: (any GenrePrefetchEnqueuing)? = nil) {
        self.store = store
        self.prefetcher = prefetcher
    }

    /// 展示用受控标签；未知/无可靠来源返回「未分类」。
    public var displayTags: [String] { GenreVocabulary.display(tags) }

    public var summary: String { displayTags.joined(separator: "，") }

    public var sourceLabel: String {
        let labels = (externalSources.isEmpty ? externalSource.map { [$0] } ?? [] : externalSources)
            .map(Self.sourceName)
        let complement = labels.isEmpty ? "" : labels.joined(separator: "、") + " 补全"
        switch source {
        case .localFile: return complement.isEmpty ? "本地标签" : "本地标签 + \(complement)"
        case .itunes, .lastFM, .qq, .kugou, .netease:
            return complement.isEmpty ? "自动补全" : complement
        case .auto: return tags.isEmpty ? "自动检查" : complement
        case .user: return "自动补全"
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
        case .user: return "自动"
        case .auto: return "自动"
        }
    }

    /// 读取当前曲目（T90/T91）：先只读本地/缓存并**立即显示**；进入 playing/paused 后
    /// 通过唯一后台预取队列静默补齐（不显示等待；不自己并发打外部接口）。
    public func load(for track: DisplayedTrack?, allowExternal: Bool = true) async {
        generation &+= 1
        let token = generation
        prefetchTask?.cancel()
        prefetchTask = nil
        guard let track else {
            trackID = nil
            tags = []
            source = nil
            externalSource = nil
            externalSources = []
            return
        }
        let id = track.id
        if trackID != id {
            trackID = id
            tags = []
            source = nil
            externalSource = nil
            externalSources = []
        }
        _ = await store.cachedGenres(for: id)
        let cached = await store.record(for: id)
        guard token == generation, trackID == id else { return }
        apply(cached)
        guard allowExternal else { return }
        let seed = GenreLookupSeed(title: track.title, artists: track.artists,
                                   album: track.album, duration: track.duration)
        let target = GenrePrefetchTarget(trackID: id, seed: seed)
        guard let prefetcher else {
            _ = await store.enrichIfNeeded(for: id, seed: seed)
            let updated = await store.record(for: id)
            guard token == generation, trackID == id else { return }
            apply(updated)
            return
        }
        let store = self.store
        // 后台排队不阻塞播放页加载：排到/处理完后再静默刷新当前曲（旧曲结果被 token 拦掉）。
        prefetchTask = Task { [weak self] in
            await prefetcher.prefetch(target)
            guard !Task.isCancelled else { return }
            let updated = await store.record(for: id)
            guard !Task.isCancelled, let self,
                  self.generation == token, self.trackID == id else { return }
            self.apply(updated)
        }
    }

    private func apply(_ record: GenreRecord?) {
        tags = record?.tags ?? []
        source = record?.source
        externalSource = record?.externalSource
        externalSources = record?.externalSources ?? record?.externalSource.map { [$0] } ?? []
    }
}
