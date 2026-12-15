import Foundation
import Observation
import JZCore
import JZDomain

/// 歌单广场来源（S2）：酷我（热门/最新两排序、30/页、到底「没有更多了」）/ 网易（单页 30 张、
/// 无排序参数、无分页、无「没有更多了」）。标识符 `discover.square.source.<rawValue>`。
public enum PlaylistSquareSource: String, CaseIterable, Identifiable, Sendable {
    case kuwo
    case netease

    public var id: String { rawValue }

    public var title: String {
        self == .kuwo ? DiscoverCopy.squareSourceKuwo : DiscoverCopy.squareSourceNetease
    }

    public var chipIdentifier: String {
        "discover.square.source.\(rawValue)"
    }
}

/// 歌单广场整页（S1-9）：酷我热门/最新两排序、3 列、30/页、滚动到底自动加载、到底「没有更多了」。
///
/// - 分页规则唯一走 `DiscoverSquarePaging`（去重合并 / 是否还有更多 / 同页不重发）；
/// - 切换排序：真实改 `sort` 并重置分页，重取当前排序第 1 页（当日缓存由仓库命中）；无曲风筛选；
/// - 下拉刷新当前排序：`force = true`；刷新失败且已有内容 → 保留旧内容 + 提示 + 重试；
/// - 服务端返回空页/全是重复条目（`added == 0`）→ 收敛 `total`，停止继续翻页（不让 spinner 无限转）。
@MainActor
@Observable
public final class PlaylistSquareModel {
    public private(set) var sort: PlaylistSquareSort = .hot
    public private(set) var items: [PlaylistSummary] = []
    public private(set) var total: Int = 0
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var isLoadingMore = false
    public private(set) var loadMoreFailure: AppFailure?
    public private(set) var notice: String?
    public private(set) var hasLoaded = false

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

    /// 是否显示页尾自动加载 spinner（失败后不自动重发，改由重试按钮触发）。
    public var canAutoLoadMore: Bool {
        hasMore && !isLoadingFirst && !isLoadingMore && loadMoreFailure == nil
    }

    public func start() async {
        guard !started else { return }
        started = true
        await loadFirstPage(force: false)
    }

    public func refresh() async {
        await loadFirstPage(force: true)
    }

    public func retry() async {
        await loadFirstPage(force: true)
    }

    public func selectSort(_ newSort: PlaylistSquareSort) async {
        guard newSort != sort else { return }
        sort = newSort
        resetForNewFilter()
        await loadFirstPage(force: false)
    }

    /// 滚动到底自动加载下一页（也由加载失败后的重试按钮经 `retryLoadMore` 调用）。
    public func loadMore() async {
        guard canAutoLoadMore else { return }
        let next = loadedPage + 1
        guard DiscoverSquarePaging.shouldRequest(page: next,
                                                 requested: requestedPages,
                                                 loadedCount: items.count,
                                                 total: total) else { return }
        let token = generation
        let targetSort = sort
        requestedPages.insert(next)
        isLoadingMore = true
        let outcome = await repository.loadSquarePage(sort: targetSort, page: next, force: false)
        guard token == generation, targetSort == sort else { return }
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

    private func resetForNewFilter() {
        generation += 1
        items = []
        total = 0
        loadedPage = 0
        requestedPages = []
        isLoadingMore = false
        loadMoreFailure = nil
        notice = nil
        hasLoaded = false
        phase = .loading
    }

    private func loadFirstPage(force: Bool) async {
        generation += 1
        let token = generation
        let targetSort = sort
        isLoadingFirst = true
        isLoadingMore = false
        loadMoreFailure = nil
        // 丢掉未完成翻页的登记（失败/被刷新取消的页允许重试），保留已成功加载的页。
        requestedPages = requestedPages.filter { $0 <= loadedPage }
        if items.isEmpty {
            phase = .loading
        }
        defer {
            if token == generation {
                isLoadingFirst = false
            }
        }
        let outcome = await repository.loadSquarePage(sort: targetSort, page: 1, force: force)
        guard token == generation, targetSort == sort else { return }
        switch outcome {
        case .success(let page):
            let firstPage = DiscoverSquarePaging.merge(existing: [], incoming: page.items)
            items = firstPage
            loadedPage = 1
            requestedPages = [1]
            total = max(page.total, firstPage.count)
            hasLoaded = true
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
