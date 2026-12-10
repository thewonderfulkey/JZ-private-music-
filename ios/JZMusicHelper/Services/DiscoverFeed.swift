import Foundation
import Observation
















@MainActor
@Observable
final class DiscoverFeed {

    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var hotSongs: [Song] = []
    private(set) var hotState: LoadState = .idle

    private(set) var hotFromChart = false

    private var hotDay: Int = -1

    private var hotChartDate: String?





    private var lastHotRevalidateAt: Date?
    private var lastHotRevalidateDay: Int = -1




    private(set) var newReleases: [KuwoPlaylist.Release] = []
    private(set) var newState: LoadState = .idle
    private var newDay: Int = -1








    private(set) var banners: [NeteaseBannerItem] = []
    private(set) var bannerState: LoadState = .idle

    private var bannerDay: Int = -1
    private static let bannerCacheKey = "discover_banner_cache_v1"


    var showsBanner: Bool { BannerRules.shouldShow(count: banners.count) }





    var hasPrimedContent: Bool {
        !hotSongs.isEmpty || !newReleases.isEmpty || !banners.isEmpty
    }







    private(set) var neteaseHot: [Song] = []
    private(set) var neteaseHotState: LoadState = .idle
    private var neteaseHotDay: Int = -1
    private(set) var neteaseNewSongs: [Song] = []
    private(set) var neteaseNewState: LoadState = .idle
    private var neteaseNewDay: Int = -1
    private static let neteaseHotCacheKey = "discover_netease_hot_chart_v1"
    private static let neteaseNewCacheKey = "discover_netease_new_chart_v1"


    private let defaults = UserDefaults.standard

    private static let hotCacheKey = "discover_hot_cache_v2"



    var day: Int { DiscoverRules.today }

    private struct HotCache: Codable {
        let day: Int
        let songs: [Song]
        let fromChart: Bool

        let chartDate: String?
    }




    init() {



        primeFromCaches()
    }





    private func primeFromCaches() {
        if let cached = cachedHot(), !cached.songs.isEmpty {
            hotSongs = cached.songs
            hotFromChart = cached.fromChart
            hotDay = cached.day
            hotChartDate = cached.chartDate
            hotState = .loaded
        }


        if let cached = KuwoPlaylist.cachedAnyDay(.newSongs) {
            newReleases = cached
            newState = .loaded
        }
        if let cached = KuwoPlaylist.cached(.newSongs, day: day) {
            newReleases = cached
            newDay = day
            newState = .loaded
        }

        if let cached = cachedBanners() {
            banners = BannerRules.usable(cached.items)
            if !banners.isEmpty { bannerState = .loaded }
        }
    }


    func refreshAll(recent: [Song]) async {
        async let hot: Void = refreshHot()
        async let fresh: Void = refreshNewSongs()
        async let banner: Void = refreshBanners()
        async let nHot: Void = refreshNeteaseHot()
        async let nNew: Void = refreshNeteaseNew()
        async let nPl: Void = refreshNeteasePlaylists()
        _ = await (hot, fresh, banner, nHot, nNew, nPl)
    }




    private struct ChartCache: Codable {
        let day: Int
        let songs: [Song]
    }

    func loadNeteaseHotIfNeeded() async {
        if neteaseHotState == .loading { return }
        if neteaseHotDay == day, !neteaseHot.isEmpty { return }
        if let cached = cachedChart(Self.neteaseHotCacheKey), !cached.songs.isEmpty {
            neteaseHot = DiscoverLatestRules.hotRow(cached.songs)
            neteaseHotState = .loaded
            if cached.day == day { neteaseHotDay = day; return }
        }
        await refreshNeteaseHot()
    }

    func refreshNeteaseHot() async {
        if neteaseHot.isEmpty { neteaseHotState = .loading }
        if let page = await NeteaseDiscover.playlistDetail(id: DiscoverSourceIDs.neteaseHotChartID) {
            let songs = DiscoverLatestRules.hotRow(page.songs)
            if !songs.isEmpty {
                neteaseHot = songs
                neteaseHotDay = day
                neteaseHotState = .loaded
                saveChart(Self.neteaseHotCacheKey, songs: songs)
                return
            }
        }

        neteaseHotState = neteaseHot.isEmpty ? .failed : .loaded
    }

    func loadNeteaseNewIfNeeded() async {
        if neteaseNewState == .loading { return }
        if neteaseNewDay == day, !neteaseNewSongs.isEmpty { return }
        if let cached = cachedChart(Self.neteaseNewCacheKey), !cached.songs.isEmpty {
            neteaseNewSongs = cached.songs
            neteaseNewState = .loaded
            if cached.day == day { neteaseNewDay = day; return }
        }
        await refreshNeteaseNew()
    }

    func refreshNeteaseNew() async {
        if neteaseNewSongs.isEmpty { neteaseNewState = .loading }
        if let page = await NeteaseDiscover.playlistDetail(id: DiscoverSourceIDs.neteaseNewChartID) {
            let songs = Array(page.songs.prefix(DiscoverSourceIDs.hotRowLimit))
            if !songs.isEmpty {
                neteaseNewSongs = songs
                neteaseNewDay = day
                neteaseNewState = .loaded
                saveChart(Self.neteaseNewCacheKey, songs: songs)
                return
            }
        }
        neteaseNewState = neteaseNewSongs.isEmpty ? .failed : .loaded
    }


    var latestReleases: [KuwoPlaylist.Release] {
        DiscoverLatestRules.latestRow(kuwo: newReleases, netease: neteaseNewSongs)
    }



    private(set) var neteasePlaylists: [NeteasePlaylistBrief] = []
    private(set) var neteasePlaylistState: LoadState = .idle
    private var neteasePlaylistDay: Int = -1
    private static let neteasePlaylistCacheKey = "discover_netease_playlists_v1"

    private struct PlaylistCache: Codable {
        let day: Int
        let items: [NeteasePlaylistBrief]
    }

    func loadNeteasePlaylistsIfNeeded() async {
        if neteasePlaylistState == .loading { return }
        if neteasePlaylistDay == day, !neteasePlaylists.isEmpty { return }
        if let cached = cachedPlaylists(), !cached.items.isEmpty {
            neteasePlaylists = cached.items
            neteasePlaylistState = .loaded
            if cached.day == day { neteasePlaylistDay = day; return }
        }
        await refreshNeteasePlaylists()
    }

    func refreshNeteasePlaylists() async {
        if neteasePlaylists.isEmpty { neteasePlaylistState = .loading }
        let items = await NeteaseDiscover.playlists(limit: 30)
        guard !items.isEmpty else {


            neteasePlaylistFailure = "接口返回空（/api/playlist/list 200 但解析出 0 条，或超时）"
            neteasePlaylistState = neteasePlaylists.isEmpty ? .failed : .loaded
            PlaybackTrace.shared.log("网易歌单", "取数失败：" + (neteasePlaylistFailure ?? "—"))
            return
        }
        neteasePlaylists = items
        neteasePlaylistFailure = nil
        neteasePlaylistDay = day
        neteasePlaylistState = .loaded
        if let data = try? JSONEncoder().encode(PlaylistCache(day: day, items: items)) {
            defaults.set(data, forKey: Self.neteasePlaylistCacheKey)
        }
    }


    private(set) var neteasePlaylistFailure: String?


    func retryNeteasePlaylists() async {
        neteasePlaylistFailure = nil
        neteasePlaylistDay = -1
        await refreshNeteasePlaylists()
    }

    private func cachedPlaylists() -> PlaylistCache? {
        guard let data = defaults.data(forKey: Self.neteasePlaylistCacheKey) else { return nil }
        return try? JSONDecoder().decode(PlaylistCache.self, from: data)
    }

    private func cachedChart(_ key: String) -> ChartCache? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ChartCache.self, from: data)
    }

    private func saveChart(_ key: String, songs: [Song]) {
        guard let data = try? JSONEncoder().encode(ChartCache(day: day, songs: songs)) else { return }
        defaults.set(data, forKey: key)
    }



    private struct BannerCache: Codable {
        let day: Int
        let items: [NeteaseBannerItem]
    }

    func loadBannersIfNeeded() async {
        if bannerState == .loading { return }
        if bannerDay == day, !banners.isEmpty { return }
        if let cached = cachedBanners() {
            let usable = BannerRules.usable(cached.items)
            if !usable.isEmpty {

                banners = usable
                bannerState = .loaded
                if cached.day == day {
                    bannerDay = day
                    return
                }
            }
        }
        await refreshBanners()
    }

    func refreshBanners() async {
        if banners.isEmpty { bannerState = .loading }
        let items = BannerRules.usable(await NeteaseDiscover.banners())
        guard !items.isEmpty else {

            bannerState = banners.isEmpty ? .failed : .loaded
            return
        }
        banners = items
        bannerDay = day
        bannerState = .loaded
        saveBanners(items)
    }



    func loadNewSongsIfNeeded() async {
        if newState == .loading { return }
        if newDay == day, !newReleases.isEmpty { return }

        if let cached = KuwoPlaylist.cached(.newSongs, day: day), !cached.isEmpty {
            newReleases = cached
            newDay = day
            newState = .loaded
            return
        }
        await refreshNewSongs()
    }






    func refreshNewSongs() async {
        if newReleases.isEmpty { newState = .loading }
        do {
            let releases = try await KuwoPlaylist.fetch(.newSongs)
            newReleases = releases
            newDay = day
            newState = .loaded
        } catch {
            newState = newReleases.isEmpty ? .failed : .loaded
        }
    }



    func loadHotIfNeeded() async {
        if hotState == .loading { return }

        if !hotSongs.isEmpty {


            await revalidateHotIfNeeded()
            if !hotFromChart, hotDay != day { await refreshHot() }
            return
        }
        if let cached = cachedHot(), !cached.songs.isEmpty {
            hotSongs = cached.songs
            hotFromChart = cached.fromChart
            hotDay = cached.day
            hotChartDate = cached.chartDate
            hotState = .loaded
            await revalidateHotIfNeeded()
            if !hotFromChart, hotDay != day { await refreshHot() }
            return
        }
        await refreshHot()
    }








    private func revalidateHotIfNeeded() async {
        guard hotFromChart else { return }
        let now = Date()
        guard DiscoverRules.needsHotRevalidate(lastCheckAt: lastHotRevalidateAt,
                                              lastCheckDay: lastHotRevalidateDay,
                                              today: day, now: now) else { return }
        lastHotRevalidateAt = now
        lastHotRevalidateDay = day
        guard let latest = await KuwoChart.latestPublishedDate(.hot) else { return }
        if latest != hotChartDate {
            await refreshHot()
        }
    }

    func refreshHot() async {
        hotState = .loading


        if let page = try? await KuwoChart.fetchPage(.hot),
           let songs = DiscoverRules.hotModuleSongs(page.songs) {
            hotSongs = songs
            hotFromChart = true
            hotDay = day
            hotChartDate = page.publishedDate
            hotState = .loaded
            saveHot(songs, fromChart: true, chartDate: page.publishedDate)
            return
        }



        if hotFromChart, !hotSongs.isEmpty {
            hotState = .loaded
            return
        }


        let words = DiscoverRules.rotate(DiscoverCatalog.hotSeedWords, day: day, take: 6)

        var pool: [Song] = []
        await withTaskGroup(of: [Song].self) { group in
            for word in words {
                group.addTask {
                    let result = await SearchService.shared.searchRanked(keyword: word, limit: 10)
// search-pool-ok：热歌池只把候选原样收进池子（DiscoverRules.pick 再选），此处不判「是不是同一首歌」
                    return result.songs
                }
            }
            for await songs in group {
                pool.append(contentsOf: songs)
            }
        }

        let picked = DiscoverRules.pick(pool, limit: DiscoverRules.hotModuleLimit)
        if picked.isEmpty {
            hotState = .failed
            return
        }
        hotSongs = picked
        hotFromChart = false
        hotDay = day
        hotChartDate = nil
        hotState = .loaded
        saveHot(picked, fromChart: false, chartDate: nil)
    }



    private func cachedHot() -> HotCache? {
        guard let data = defaults.data(forKey: Self.hotCacheKey) else { return nil }
        return try? JSONDecoder().decode(HotCache.self, from: data)
    }

    private func saveHot(_ songs: [Song], fromChart: Bool, chartDate: String?) {
        let cache = HotCache(day: day, songs: songs, fromChart: fromChart, chartDate: chartDate)
        guard let data = try? JSONEncoder().encode(cache) else { return }
        defaults.set(data, forKey: Self.hotCacheKey)
    }

    private func cachedBanners() -> BannerCache? {
        guard let data = defaults.data(forKey: Self.bannerCacheKey) else { return nil }
        return try? JSONDecoder().decode(BannerCache.self, from: data)
    }

    private func saveBanners(_ items: [NeteaseBannerItem]) {
        let cache = BannerCache(day: day, items: items)
        guard let data = try? JSONEncoder().encode(cache) else { return }
        defaults.set(data, forKey: Self.bannerCacheKey)
    }
}
