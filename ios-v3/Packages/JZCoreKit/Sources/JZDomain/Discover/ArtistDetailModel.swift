import Foundation
import Observation
import JZCore

/// 歌手页（S1-12）：`loadArtistSongs(artistID:page:force:)` 保持接口顺序，50/页手动「显示更多」。
///
/// - 去重/进度只走 `DiscoverArtistPaging.appendTracks`；`added == 0` 时把 `total` 收敛为已载入条数并停止翻页；
/// - 进度「已显示 X / Y」= 已载入 / `progressTotal`；到头显示 `DiscoverCopy.artistAllLoaded`；
/// - 加载更多：请求由唯一 `RetryRunner` 在适配器层处理瞬态重试，酷我连点由 `RequestPacingGate` 节流防 429；
///   **失败立即置 `moreFailure`**（页面显示 `DiscoverCopy.artistMoreFailed` + 重试），不再用“延迟显示失败”掩盖
///   加载不出来；已载入内容保留；
/// - 下拉刷新失败且已有内容 → 保留旧内容 + 提示；无内容 → `.failed`。
@MainActor
@Observable
public final class ArtistDetailModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var total: Int = 0
    public private(set) var notice: String?
    public private(set) var isLoadingMore = false
    public private(set) var moreFailure: AppFailure?

    public let artist: ArtistSummary

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var loadedPage = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isLoadingFirst = false

    public init(artist: ArtistSummary, repository: any DiscoverRepositoryProtocol) {
        self.artist = artist
        self.repository = repository
    }

    /// 进度 / 到头用的总数：接口 total 与已载入条数取大（`added == 0` 时 total 已收敛为已载入条数）。
    public var progressTotal: Int {
        max(total, tracks.count)
    }

    public var hasMore: Bool {
        phase == .ready
            && DiscoverArtistPaging.hasMore(loadedCount: tracks.count, total: progressTotal)
    }

    /// 是否可点「显示更多」（失败态改由重试按钮承接，不重复发请求）。
    public var canShowMore: Bool {
        hasMore && !isLoadingFirst && !isLoadingMore && moreFailure == nil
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

    /// 手动「显示更多」：请求下一页并去重追加；失败时**立即**记 `moreFailure`（保留已载入内容）。
    /// 加载不出来不再靠“延迟 10s 显示失败”掩盖（T40）；429/403 只在适配器尝试一次即失败。
    public func loadMore() async {
        guard canShowMore else { return }
        let next = loadedPage + 1
        let token = generation
        isLoadingMore = true
        let outcome = await repository.loadArtistSongs(artistID: artist.id, page: next, force: false)
        guard token == generation else { return }
        switch outcome {
        case .success(let page):
            isLoadingMore = false
            let appended = DiscoverArtistPaging.appendTracks(existing: tracks, incoming: page.items)
            tracks = appended.items
            loadedPage = next
            if appended.added == 0 {
                // 没有新条目（空页/全重复）：收敛 total，停止继续请求（added == 0 停止）。
                total = appended.items.count
            } else {
                total = max(page.total, appended.items.count)
            }
            moreFailure = nil
            notice = nil
            phase = appended.items.isEmpty ? .empty : .ready
        case .failure(let failure):
            isLoadingMore = false
            moreFailure = failure
        }
    }

    /// 加载更多失败后的重试：清掉失败标记再请求同一页（`loadedPage` 未推进）。
    public func retryMore() async {
        guard moreFailure != nil else { return }
        moreFailure = nil
        await loadMore()
    }

    private func loadFirstPage(force: Bool) async {
        generation += 1
        let token = generation
        isLoadingFirst = true
        isLoadingMore = false
        moreFailure = nil
        if tracks.isEmpty {
            phase = .loading
        }
        defer {
            if token == generation {
                isLoadingFirst = false
            }
        }
        let outcome = await repository.loadArtistSongs(artistID: artist.id, page: 1, force: force)
        guard token == generation else { return }
        switch outcome {
        case .success(let page):
            let appended = DiscoverArtistPaging.appendTracks(existing: [], incoming: page.items)
            tracks = appended.items
            loadedPage = 1
            total = max(page.total, appended.items.count)
            moreFailure = nil
            notice = nil
            phase = appended.items.isEmpty ? .empty : .ready
        case .failure(let failure):
            if tracks.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
