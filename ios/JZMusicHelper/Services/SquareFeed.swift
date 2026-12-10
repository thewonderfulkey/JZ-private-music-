import Foundation
import Observation












@MainActor
@Observable
final class SquareFeed {

    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var hot: [KuwoPlaylist.Summary] = []
    private(set) var latest: [KuwoPlaylist.Summary] = []
    private(set) var hotTotal = 0
    private(set) var latestTotal = 0
    private(set) var hotState: LoadState = .idle
    private(set) var latestState: LoadState = .idle
    private(set) var loadingMoreHot = false
    private(set) var loadingMoreLatest = false

    private var hotPage = 1
    private var latestPage = 1
    private var hotDay = -1
    private var latestDay = -1



    private var hotRequestedPages: Set<Int> = [1]
    private var latestRequestedPages: Set<Int> = [1]

    private var lastProbeAt: Date?

    var hotHasMore: Bool { hot.count < hotTotal }
    var latestHasMore: Bool { latest.count < latestTotal }

    init() {

        if let page = KuwoPlaylist.cachedSquareAnyDay(.hot) {
            hot = page.items
            hotTotal = page.total
            hotState = .loaded
        }
        if let page = KuwoPlaylist.cachedSquareAnyDay(.new) {
            latest = page.items
            latestTotal = page.total
            latestState = .loaded
        }
    }



    func loadIfNeeded() async {
        if hotState == .loading { return }
        if hotDay == DiscoverRules.today, !hot.isEmpty { return }
        if let page = KuwoPlaylist.cachedSquare(.hot) {
            adopt(page, sort: .hot)
            hotDay = DiscoverRules.today
            return
        }
        await refresh(.hot)
    }



    func loadLatestIfNeeded() async {
        if latestState == .loading { return }
        if latestDay == DiscoverRules.today, !latest.isEmpty { return }
        if let page = KuwoPlaylist.cachedSquare(.new) {
            adopt(page, sort: .new)
            latestDay = DiscoverRules.today
            return
        }
        await refresh(.new)
    }

    func refreshAll() async {
        async let hotTask: Void = refresh(.hot)
        async let newTask: Void = refresh(.new)
        _ = await (hotTask, newTask)
    }

    func refresh(_ sort: KuwoPlaylist.Sort) async {
        switch sort {
        case .hot:
            if hot.isEmpty { hotState = .loading }
            do {
                let page = try await KuwoPlaylist.fetchSquare(sort: .hot)
                adopt(page, sort: .hot)
                hotDay = DiscoverRules.today
            } catch {
                hotState = hot.isEmpty ? .failed : .loaded
            }
        case .new:
            if latest.isEmpty { latestState = .loading }
            do {
                let page = try await KuwoPlaylist.fetchSquare(sort: .new)
                adopt(page, sort: .new)
                latestDay = DiscoverRules.today
            } catch {
                latestState = latest.isEmpty ? .failed : .loaded
            }
        }
    }

    func loadMore(_ sort: KuwoPlaylist.Sort) async {
        switch sort {
        case .hot:
            let next = hotPage + 1

            guard KuwoPlaylist.SquareMerge.shouldRequest(page: next,
                                                          requested: hotRequestedPages,
                                                          hasMore: hotHasMore,
                                                          loading: loadingMoreHot) else { return }
            hotRequestedPages.insert(next)
            loadingMoreHot = true
            let started = Date()
            LaunchBreadcrumbs.event("翻页", "广场 热门 p\(next) 开始 \(hot.count)/\(hotTotal)")
            defer {
                loadingMoreHot = false
                reportFacts(sort: .hot)
            }
            do {
                let page = try await KuwoPlaylist.fetchSquare(sort: .hot, page: next)
                let before = hot.count
                hot = KuwoPlaylist.SquareMerge.merge(hot, page.items)
                hotTotal = page.total
                hotPage = next
                LaunchBreadcrumbs.event("翻页",
                    "广场 热门 p\(next) 结束 \(before)→\(hot.count)/\(hotTotal) \(elapsedMs(since: started))ms")
            } catch {

                hotRequestedPages.remove(next)
                LaunchBreadcrumbs.event("翻页",
                    "广场 热门 p\(next) 失败 \(elapsedMs(since: started))ms")
            }
        case .new:
            let next = latestPage + 1
            guard KuwoPlaylist.SquareMerge.shouldRequest(page: next,
                                                          requested: latestRequestedPages,
                                                          hasMore: latestHasMore,
                                                          loading: loadingMoreLatest) else { return }
            latestRequestedPages.insert(next)
            loadingMoreLatest = true
            let started = Date()
            LaunchBreadcrumbs.event("翻页", "广场 最新 p\(next) 开始 \(latest.count)/\(latestTotal)")
            defer {
                loadingMoreLatest = false
                reportFacts(sort: .new)
            }
            do {
                let page = try await KuwoPlaylist.fetchSquare(sort: .new, page: next)
                let before = latest.count
                latest = KuwoPlaylist.SquareMerge.merge(latest, page.items)
                latestTotal = page.total
                latestPage = next
                LaunchBreadcrumbs.event("翻页",
                    "广场 最新 p\(next) 结束 \(before)→\(latest.count)/\(latestTotal) \(elapsedMs(since: started))ms")
            } catch {
                latestRequestedPages.remove(next)
                LaunchBreadcrumbs.event("翻页",
                    "广场 最新 p\(next) 失败 \(elapsedMs(since: started))ms")
            }
        }
    }

    private func elapsedMs(since start: Date) -> Int {
        Int(Date().timeIntervalSince(start) * 1000)
    }


    private func reportFacts(sort: KuwoPlaylist.Sort) {
        switch sort {
        case .hot:
            LaunchBreadcrumbs.setFact("列表", "热门 \(hot.count)/\(hotTotal)")
        case .new:
            LaunchBreadcrumbs.setFact("列表", "最新 \(latest.count)/\(latestTotal)")
        }
    }







    func probeNewestIfNeeded() async {
        if let last = lastProbeAt, Date().timeIntervalSince(last) < 1800 { return }
        lastProbeAt = Date()

        guard let newest = await KuwoPlaylist.latestNewPlaylistID() else { return }
        let stored = KuwoPlaylist.storedNewestID()
        KuwoPlaylist.storeNewestID(newest)

        guard let stored, stored != newest else { return }
        await refreshAll()
    }



    private func adopt(_ page: KuwoPlaylist.SquarePage, sort: KuwoPlaylist.Sort) {


        let items = KuwoPlaylist.SquareMerge.dedup(page.items)
        switch sort {
        case .hot:
            hot = items
            hotTotal = page.total
            hotPage = 1
            hotRequestedPages = [1]
            hotState = .loaded
        case .new:
            latest = items
            latestTotal = page.total
            latestPage = 1
            latestRequestedPages = [1]
            latestState = .loaded
        }
        reportFacts(sort: sort)
    }
}
