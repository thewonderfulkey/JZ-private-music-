import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork

#if DEBUG
/// UI 用例专用：离线搜索，只从演示队列里过滤（不发任何网络请求）。
struct DemoSearch: SearchServing {
    private let tracks: [DisplayedTrack]

    init(tracks: [DisplayedTrack] = DemoMode.tracks) {
        self.tracks = tracks
    }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        let keyword = request.trimmedText
        let matched = tracks.filter {
            SearchScopeFilter.matches(title: $0.title, artists: $0.artists, album: $0.album,
                                      scope: request.scope, keyword: keyword)
        }
        return SearchOutcome(request: request, songs: matched, platformStatus: [],
                             mergedCount: matched.count, dedupedCount: 0, hasMore: false)
    }

    func suggest(_ prefix: String) async -> [Suggestion] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return tracks
            .filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
            .map { Suggestion(text: $0.title, platform: $0.platform, artistLine: $0.artistLine) }
    }
}
#endif

/// `AppContainer` 的 M6 发现页装配（拆文件满足 G06 类型 ≤400 行；组合根仍唯一在 App 层）。
extension AppContainer {
    /// M8-6：D-09 全部数据 section（含 `.myPlaylists`：最近播放后 / 最新单曲前；本地 section 每次重读、
    /// 不写日缓存；无导入/失败由策略表隐藏 → 不出现、不占位）。
    static let discoverLoaderIDs: [DiscoverSectionID] = [
        .banner, .artists, .recentPlays, .myPlaylists, .newReleases, .kuwoHot,
        .neteaseHot, .bilibiliChart, .playlistSquare,
    ]

    static func makeSearch(demo: Bool, fallback: any SearchServing) -> any SearchServing {
        #if DEBUG
        if demo { return DemoSearch() }
        #endif
        return fallback
    }

    /// S2 子行加载器：网易歌单子行与广场网易来源共用同一仓库方法/缓存（`square-netease-v2-p1`）。
    static func makeDiscoverSubRowLoaders(repository: DiscoverRepository) -> [DiscoverSubRowLoader] {
        [
            DiscoverSubRowLoader(id: .neteasePlaylists) { force in
                switch await repository.loadNeteasePlaylistSquare(page: 1, force: force) {
                case .success(let page):
                    return .success(page.items)
                case .failure(let failure):
                    return .failure(failure)
                }
            },
        ]
    }

    static func makeDiscoverSource(demo: Bool,
                                   network: any HTTPTransport) -> any DiscoverRemoteSourcing {
        #if DEBUG
        if demo { return DemoDiscoverSource() }
        #endif
        return DiscoverAdapterRegistry(transport: network).source
    }

    static func makeDiscoverLoaders(loaderIDs: [DiscoverSectionID],
                                    repository: DiscoverRepository,
                                    recent: any RecentPlayRecording,
                                    playlists: any PlaylistImportServing) -> [DiscoverSectionLoader] {
        loaderIDs.map { id in
            if id == .recentPlays {
                return DiscoverSectionLoader(id: id) { _ in
                    let tracks = await recent.recentPlays()
                    return .success(.recentPlays(tracks))
                }
            }
            if id == .myPlaylists {
                // M8-6 IMP：本地 section，只读引擎投影（不联网、不写日缓存）；`start()` 幂等（读盘+一次性旧歌单
                // 迁移），保证首帧读在迁移之后。引擎存储不可读时返回空 → 策略表隐藏（不造标题/占位）。
                return DiscoverSectionLoader(id: id) { _ in
                    await playlists.start()
                    let summaries = await playlists.summaries()
                    return .success(.myPlaylists(summaries))
                }
            }
            return DiscoverSectionLoader(id: id) { force in
                await repository.loadSection(id, force: force)
            }
        }
    }

    /// cached 首帧场景（仅 DEBUG + JZ_DISCOVER_CACHED=1）：挂起 loader，只靠 prime 内容渲染。
    static func holdDiscoverLoad() async -> Result<DiscoverSectionContent, AppFailure> {
        do {
            try await Task.sleep(for: .seconds(3600)) // gate-g01-ok 仅 DEBUG cached UI 用例挂起 loader：页面由 prime 缓存渲染，不参与产品时序
        } catch {
            return .failure(.cancelled)
        }
        return .failure(.timeout)
    }

    /// cached 首帧场景（仅 DEBUG + JZ_DISCOVER_CACHED=1）：挂起子行 loader，只靠 prime 内容渲染。
    static func holdDiscoverSubRowLoad() async -> Result<[PlaylistSummary], AppFailure> {
        do {
            try await Task.sleep(for: .seconds(3600)) // gate-g01-ok 仅 DEBUG cached UI 用例挂起子行 loader：子行由 prime 缓存渲染，不参与产品时序
        } catch {
            return .failure(.cancelled)
        }
        return .failure(.timeout)
    }
}
