import Foundation
import Observation
import JZCore
import JZDomain

/// 歌手大全整页（S1-11）：7 分类 + 热门/A–Z；切分类/字母真实传 `category` / `prefix` 给仓库（不在本页假筛），并重置分页。
///
/// - 三列头像墙 + 30/页滚动到底自动加载；分页去重/收敛只走 `DiscoverArtistPaging`；
/// - 到底 `DiscoverCopy.artistsEnd`；失败/空态 + 重试；下拉刷新当前分类/字母；
/// - 不做「搜索歌手」（FR-HOME-011 / A.2 未列，登记缺口）。
@MainActor
@Observable
public final class ArtistDirectoryModel {
    public private(set) var categoryID: Int = DiscoverArtistDirectory.allCategoryID
    public private(set) var letter: String = DiscoverArtistDirectory.hotLetter
    public private(set) var items: [ArtistSummary] = []
    public private(set) var total: Int = 0
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var isLoadingMore = false
    public private(set) var loadMoreFailure: AppFailure?
    public private(set) var notice: String?
    public private(set) var hasLoaded = false

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var loadedPage = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isLoadingFirst = false

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
    }

    /// 真实传给仓库的字母前缀：热门 = 空串；A…Z = 对应字母。
    public var prefix: String {
        letter == DiscoverArtistDirectory.hotLetter ? "" : letter
    }

    public var hasMore: Bool {
        phase == .ready && DiscoverArtistPaging.hasMore(loadedCount: items.count, total: total)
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

    /// 切分类：真实改 `categoryID`，清空当前列表与分页，重新取第 1 页（保留当前字母）。
    public func selectCategory(_ id: Int) async {
        guard id != categoryID else { return }
        categoryID = id
        resetForNewFilter()
        await loadFirstPage(force: false)
    }

    /// 切字母：真实改 `letter`（热门 → 空串，A–Z → 字母），清空当前列表与分页，重新取第 1 页。
    public func selectLetter(_ value: String) async {
        guard value != letter else { return }
        letter = value
        resetForNewFilter()
        await loadFirstPage(force: false)
    }

    /// 滚动到底自动加载下一页（以及加载失败后的重试按钮）。
    public func loadMore() async {
        guard canAutoLoadMore else { return }
        let next = loadedPage + 1
        let token = generation
        let targetCategory = categoryID
        let targetPrefix = prefix
        isLoadingMore = true
        let outcome = await repository.loadArtistDirectory(category: targetCategory,
                                                           prefix: targetPrefix,
                                                           page: next,
                                                           force: false)
        guard token == generation, targetCategory == categoryID, targetPrefix == prefix else { return }
        isLoadingMore = false
        switch outcome {
        case .success(let page):
            let appended = DiscoverArtistPaging.appendArtists(existing: items, incoming: page.items)
            items = appended.items
            loadedPage = next
            if appended.added == 0 {
                // 服务端没有新歌手（空页/全重复）：收敛 total，停止继续翻页。
                total = appended.items.count
            } else {
                total = max(page.total, appended.items.count)
            }
            loadMoreFailure = nil
            notice = nil
            phase = appended.items.isEmpty ? .empty : .ready
        case .failure(let failure):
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
        isLoadingMore = false
        loadMoreFailure = nil
        notice = nil
        hasLoaded = false
        phase = .loading
    }

    private func loadFirstPage(force: Bool) async {
        generation += 1
        let token = generation
        let targetCategory = categoryID
        let targetPrefix = prefix
        isLoadingFirst = true
        isLoadingMore = false
        loadMoreFailure = nil
        if items.isEmpty {
            phase = .loading
        }
        defer {
            if token == generation {
                isLoadingFirst = false
            }
        }
        let outcome = await repository.loadArtistDirectory(category: targetCategory,
                                                           prefix: targetPrefix,
                                                           page: 1,
                                                           force: force)
        guard token == generation, targetCategory == categoryID, targetPrefix == prefix else { return }
        switch outcome {
        case .success(let page):
            let appended = DiscoverArtistPaging.appendArtists(existing: [], incoming: page.items)
            items = appended.items
            loadedPage = 1
            total = max(page.total, appended.items.count)
            hasLoaded = true
            loadMoreFailure = nil
            notice = nil
            phase = appended.items.isEmpty ? .empty : .ready
        case .failure(let failure):
            if items.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
