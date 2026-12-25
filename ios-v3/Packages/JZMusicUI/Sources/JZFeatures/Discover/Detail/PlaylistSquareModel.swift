import Foundation
import Observation
import JZCore
import JZDomain

/// 歌单广场来源（S2）：酷我（热门/最新两排序、30/页、到底「没有更多了」）/ 网易（M8-10 起 100/页、
/// 服务端 total 分页、无排序参数、到底「已显示全部」）。标识符 `discover.square.source.<rawValue>`。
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

/// 歌单广场三条独立数据 lane：酷我热门 / 酷我最新 / 网易。
/// 顺序即切源、切排序时的转场方向顺序；请求目的地与已呈现目的地都只在这个类型里映射。
enum PlaylistSquareLane: String, Sendable, Equatable {
    case kuwoHot = "kuwo-hot"
    case kuwoNew = "kuwo-new"
    case netease

    /// lane 顺序 = 滑动方向顺序（热门 → 最新 → 网易）。
    var order: Int {
        switch self {
        case .kuwoHot: return 0
        case .kuwoNew: return 1
        case .netease: return 2
        }
    }

    /// 排序 pill 只在请求目的地仍属于酷我时出现。
    var isKuwo: Bool { self != .netease }

    /// 请求来源 + 排序 → lane；网易没有排序 lane。
    static func requested(source: PlaylistSquareSource, sort: PlaylistSquareSort) -> PlaylistSquareLane {
        switch source {
        case .kuwo: return sort == .hot ? .kuwoHot : .kuwoNew
        case .netease: return .netease
        }
    }
}

/// 歌单广场酷我 lane（S1-9）：单一排序（热门/最新各持有一个实例）、3 列、30/页、滚动到底自动加载、
/// 到底「没有更多了」。
///
/// - 排序在构造时固定：切排序由页面切到另一条 lane，不经过本模型的清空逻辑；
/// - 分页规则唯一走 `DiscoverSquarePaging`（去重合并 / 是否还有更多 / 同页不重发）；
/// - 下拉刷新当前排序：`force = true`；刷新失败且已有内容 → 保留旧内容 + 提示 + 重试；
/// - 服务端返回空页/全是重复条目（`added == 0`）→ 收敛 `total`，停止继续翻页（不让 spinner 无限转）。
@MainActor
@Observable
public final class PlaylistSquareModel {
    public let sort: PlaylistSquareSort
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

    public init(repository: any DiscoverRepositoryProtocol, sort: PlaylistSquareSort = .hot) {
        self.repository = repository
        self.sort = sort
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
