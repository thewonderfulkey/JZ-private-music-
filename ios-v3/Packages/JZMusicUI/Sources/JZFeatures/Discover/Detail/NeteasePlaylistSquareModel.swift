import Foundation
import Observation
import JZCore
import JZDomain

/// 歌单广场整页 · 网易来源（M8-10 T3）：接口 `playlist/list` 实测有真实 `total` 且支持 `offset`，
/// 单页上限 100；按 `DiscoverSquarePaging` 自动翻页直到显示全部，页尾显示已显示/总数。
///
/// - 与首页「网易歌单子行」共用仓库 `loadNeteasePlaylistSquare(page: 1, force:)` / v2 p1 日缓存；
/// - 无排序参数（网易时 UI 隐藏酷我热门/最新按钮）、无「没有更多了」假文案；
/// - 刷新失败且已有内容：保留旧内容 + `FailureCopy.discoverStaleNotice`；无内容：`.failed`；
/// - 翻页失败：保留已有内容 + `loadMoreFailure` + 重试（不自动重发同一页）；
/// - 列表项是 `PlaylistSummary` 哨兵（`creator == ""`、`playCount == 0`），卡片不显示创建者/播放量。
@MainActor
@Observable
public final class NeteasePlaylistSquareModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var items: [PlaylistSummary] = []
    public private(set) var total: Int = 0
    public private(set) var notice: String?
    public private(set) var isLoadingMore = false
    public private(set) var loadMoreFailure: AppFailure?

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var loadedPage = 0
    @ObservationIgnored private var requestedPages: Set<Int> = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isLoadingFirst = false

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
    }

    public var hasMore: Bool {
        phase == .ready && DiscoverSquarePaging.hasMore(loadedCount: items.count, total: total)
    }

    /// 是否可自动加载下一页（失败后不自动重发，改由重试按钮触发）。
    public var canAutoLoadMore: Bool {
        hasMore && !isLoadingFirst && !isLoadingMore && loadMoreFailure == nil
    }

    public func start() async {
        guard !started else { return }
        started = true
        await loadFirstPage(force: false)
    }

    /// 下拉刷新当前来源：强制重取（绕过当日缓存）。
    public func refresh() async {
        await loadFirstPage(force: true)
    }

    /// 失败态/空态重试：强制重取。
    public func retry() async {
        await loadFirstPage(force: true)
    }

    /// 滚动到底自动加载下一页（以及加载失败后的重试按钮）。
    public func loadMore() async {
        guard canAutoLoadMore else { return }
        let next = loadedPage + 1
        guard DiscoverSquarePaging.shouldRequest(page: next,
                                                 requested: requestedPages,
                                                 loadedCount: items.count,
                                                 total: total) else { return }
        let token = generation
        requestedPages.insert(next)
        isLoadingMore = true
        let outcome = await repository.loadNeteasePlaylistSquare(page: next, force: false)
        guard token == generation else { return }
        isLoadingMore = false
        switch outcome {
        case .success(let page):
            let merged = DiscoverSquarePaging.merge(existing: items, incoming: page.items)
            let added = merged.count - items.count
            items = merged
            loadedPage = next
            if added == 0 {
                total = merged.count
            } else {
                total = max(page.total, merged.count)
            }
            loadMoreFailure = nil
            notice = nil
            phase = merged.isEmpty ? .empty : .ready
        case .failure(let failure):
            requestedPages.remove(next)
            loadMoreFailure = failure
        }
    }

    public func retryLoadMore() async {
        guard loadMoreFailure != nil else { return }
        loadMoreFailure = nil
        await loadMore()
    }

    private func loadFirstPage(force: Bool) async {
        generation += 1
        let token = generation
        isLoadingFirst = true
        isLoadingMore = false
        loadMoreFailure = nil
        requestedPages = requestedPages.filter { $0 <= loadedPage }
        if items.isEmpty {
            phase = .loading
        }
        defer {
            if token == generation {
                isLoadingFirst = false
            }
        }
        let outcome = await repository.loadNeteasePlaylistSquare(page: 1, force: force)
        guard token == generation else { return }
        switch outcome {
        case .success(let page):
            let firstPage = DiscoverSquarePaging.merge(existing: [], incoming: page.items)
            items = firstPage
            loadedPage = 1
            requestedPages = [1]
            total = max(page.total, firstPage.count)
            loadMoreFailure = nil
            notice = nil
            phase = firstPage.isEmpty ? .empty : .ready
        case .failure(let failure):
            if items.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
