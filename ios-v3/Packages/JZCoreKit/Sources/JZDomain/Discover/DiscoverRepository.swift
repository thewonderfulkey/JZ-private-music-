import Foundation
import JZCore

/// 发现页仓库：本地日缓存 + 网络 + 失败降级（FR-HOME-005；plan §2.1/§2.2）。
///
/// 口径：
/// - 本地日 = `LocalDay.today(now: now(), calendar: calendar)`；读缓存**只在 `!force` 且 `day == today` 时命中**。
/// - 成功且内容非空才写缓存；空/失败不写；旧日缓存文件保留（不删、不覆写失败结果）。
/// - `force == true`（下拉刷新/重试）绕过读，但成功仍写新缓存。
/// - 写缓存失败只记诊断，不影响本次返回（`DiscoverCacheCodec.write` 不抛错）。
/// - 详情/歌手页每一页按日缓存（T40：翻页不再重复打 source）；网易歌单按页缓存（v2 键，避免复用旧 30 张 p1）。
public actor DiscoverRepository: DiscoverRepositoryProtocol {
    private let source: any DiscoverRemoteSourcing
    private let codec: DiscoverCacheCodec
    private let diagnostics: any DiagnosticsPort
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    public init(source: any DiscoverRemoteSourcing,
                backing: any DiscoverCacheBacking,
                diagnostics: any DiagnosticsPort,
                now: @escaping @Sendable () -> Date = Date.init,
                calendar: Calendar = .current) {
        self.source = source
        self.codec = DiscoverCacheCodec(backing: backing, diagnostics: diagnostics, now: now)
        self.diagnostics = diagnostics
        self.now = now
        self.calendar = calendar
    }

    // MARK: - 首页 section

    public func loadSection(_ id: DiscoverSectionID, force: Bool) async
        -> Result<DiscoverSectionContent, AppFailure> {
        let day = today()
        switch id {
        case .artists:
            if let cached = cachedSection(.artists, day: day, force: force) { return .success(cached) }
            let result = await source.artists(category: DiscoverArtistDirectory.allCategoryID,
                                              prefix: "", page: 1)
            return await finishSection(result.map { DiscoverSectionContent.artists($0) },
                                       id: .artists, day: day)
        case .newReleases:
            if let cached = cachedSection(.newReleases, day: day, force: force) {
                return .success(cached)
            }
            let result = await source.latestReleases(limit: DiscoverLimits.latestPage)
            return await finishSection(result.map { DiscoverSectionContent.newReleases($0) },
                                       id: .newReleases, day: day)
        case .kuwoHot:
            if let cached = cachedSection(.kuwoHot, day: day, force: force) { return .success(cached) }
            let result = await source.kuwoHotChart(limit: DiscoverLimits.kuwoHotPage)
            return await finishSection(result.map { DiscoverSectionContent.kuwoHot($0) },
                                       id: .kuwoHot, day: day)
        case .playlistSquare:
            if let cached = cachedSection(.playlistSquare, day: day, force: force) {
                return .success(cached)
            }
            let result = await source.playlistSquare(sort: .hot, page: 1)
            return await finishSection(result.map { DiscoverSectionContent.playlistSquare($0) },
                                       id: .playlistSquare, day: day)
        case .banner:
            if let cached = cachedSection(.banner, day: day, force: force) { return .success(cached) }
            let result = await source.banners()
            switch result {
            case .failure(let failure):
                return .failure(failure)
            case .success(let items):
                // 只收「有图 + 歌单目标」（BannerRules 唯一过滤口径）；全被滤掉 → 空内容（策略表 → 隐藏、不写缓存）。
                return await finishSection(.success(.banner(BannerRules.usable(items))),
                                           id: .banner, day: day)
            }
        case .neteaseHot:
            if let cached = cachedSection(.neteaseHot, day: day, force: force) { return .success(cached) }
            let result = await source.neteaseHotChart(limit: DiscoverLimits.neteaseHotPage)
            return await finishSection(result.map { DiscoverSectionContent.neteaseHot($0) },
                                       id: .neteaseHot, day: day)
        case .bilibiliChart:
            if let cached = cachedSection(.bilibiliChart, day: day, force: force) { return .success(cached) }
            let result = await loadBiliChartPage(kind: .hot, listID: nil, force: force)
            return await finishSection(result.map { DiscoverSectionContent.bilibiliChart($0) },
                                       id: .bilibiliChart, day: day)
        case .recentPlays, .myPlaylists:
            return .failure(.unknown("discover-not-remote"))
        }
    }

    /// 酷我热歌整页：与首页模块共用 `section-kuwoHot` 缓存（整页 100 首）。
    public func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        switch await loadSection(.kuwoHot, force: force) {
        case .failure(let failure):
            return .failure(failure)
        case .success(.kuwoHot(let chart)):
            return .success(chart.songs)
        case .success:
            return .failure(.unknown("discover-section-mismatch"))
        }
    }

    /// 最新单曲整页：与首页模块共用 `section-newReleases` 缓存（整页 100 首）。
    public func loadLatestSongs(force: Bool) async -> Result<[DiscoverRelease], AppFailure> {
        switch await loadSection(.newReleases, force: force) {
        case .failure(let failure):
            return .failure(failure)
        case .success(.newReleases(let releases)):
            return .success(releases)
        case .success:
            return .failure(.unknown("discover-section-mismatch"))
        }
    }

    // MARK: - 歌单广场 / 详情

    public func loadSquarePage(sort: PlaylistSquareSort, page: Int, force: Bool) async
        -> Result<PlaylistSquarePage, AppFailure> {
        let pageNumber = clampPage(page)
        let day = today()
        // hot p1 与首页歌单广场模块是同一份数据：复用 section 键（section-playlistSquare）。
        if pageNumber == 1, sort == .hot {
            switch await loadSection(.playlistSquare, force: force) {
            case .success(.playlistSquare(let squarePage)):
                return .success(squarePage)
            case .success:
                return .failure(.unknown("discover-section-mismatch"))
            case .failure(let failure):
                return .failure(failure)
            }
        }
        if pageNumber == 1 {
            let key = DiscoverCacheKey.squarePage(sort, page: pageNumber)
            if !force, let envelope = codec.read(PlaylistSquarePage.self, key: key),
               envelope.day == day {
                return .success(envelope.payload)
            }
            let result = await source.playlistSquare(sort: sort, page: pageNumber)
            if case .success(let content) = result, !content.items.isEmpty {
                await codec.write(content, key: key, day: day)
            }
            return result
        }
        // 第 2 页起不进磁盘（分页在页面模型内存里，随页面销毁）。
        return await source.playlistSquare(sort: sort, page: pageNumber)
    }

    public func loadPlaylistDetail(id: String, force: Bool) async
        -> Result<KuwoPlaylistDetail, AppFailure> {
        let day = today()
        let key = DiscoverCacheKey.playlistDetail(id)
        if !force, let envelope = codec.read(KuwoPlaylistDetail.self, key: key),
           envelope.day == day {
            return .success(envelope.payload)
        }
        let result = await source.playlistDetail(id: id, limit: DiscoverLimits.playlistDetailPage)
        if case .success(let detail) = result, !detail.songs.isEmpty {
            await codec.write(detail, key: key, day: day)
        }
        return result
    }

    // MARK: - 歌手大全 / 歌手页

    /// 只缓存第 1 页；第 2 页起直接打 source（30/页自动加载不进磁盘）。
    public func loadArtistDirectory(category: Int, prefix: String, page: Int, force: Bool) async
        -> Result<ArtistPage, AppFailure> {
        let pageNumber = clampPage(page)
        let day = today()
        guard pageNumber == 1 else {
            return await source.artists(category: category, prefix: prefix, page: pageNumber)
        }
        let key = DiscoverCacheKey.artistDirectory(category: category, prefix: prefix,
                                                   page: pageNumber)
        if !force, let envelope = codec.read(ArtistPage.self, key: key), envelope.day == day {
            return .success(envelope.payload)
        }
        let result = await source.artists(category: category, prefix: prefix, page: pageNumber)
        if case .success(let content) = result, !content.items.isEmpty {
            await codec.write(content, key: key, day: day)
        }
        return result
    }

    /// 歌手搜索（与歌手大全同源，不写日缓存）：仓库统一做模糊排序/截断，视图不自己判相似度。
    public func loadArtistSearch(keyword: String) async -> Result<[ArtistSummary], AppFailure> {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return .failure(.unknown("artist-search-empty")) }
        let result = await source.artistSearch(keyword: query,
                                               limit: DiscoverLimits.artistSearchLimit)
        switch result {
        case .failure(let failure):
            return .failure(failure)
        case .success(let items):
            let ranked = DiscoverArtistSearchRank.rank(items, query: query,
                                                       limit: DiscoverLimits.artistSearchLimit)
            return .success(ranked)
        }
    }

    // MARK: - S2 网易 / B 站 / 子行

    /// 网易热歌整页：与首页模块共用 `section-neteaseHot`（100 首日缓存），模块取前 21。
    public func loadNeteaseChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        switch await loadSection(.neteaseHot, force: force) {
        case .failure(let failure):
            return .failure(failure)
        case .success(.neteaseHot(let page)):
            return .success(page.songs)
        case .success:
            return .failure(.unknown("discover-section-mismatch"))
        }
    }

    /// 网易歌单广场（来源=网易；分页）：`offset = (page - 1) × 100`，`total` 来自接口。
    /// 与首页网易歌单子行共用 p1 日缓存（v2 文件名，旧 30 张缓存自动失效）；空 → 由解析器判 failure。
    public func loadNeteasePlaylistSquare(page: Int, force: Bool) async
        -> Result<PlaylistSquarePage, AppFailure> {
        let pageNumber = clampPage(page)
        let day = today()
        let key = DiscoverCacheKey.neteaseSquare(page: pageNumber)
        if !force, let envelope = codec.read(PlaylistSquarePage.self, key: key), envelope.day == day {
            return .success(envelope.payload)
        }
        let offset = (pageNumber - 1) * DiscoverLimits.neteasePlaylistLimit
        let result = await source.neteasePlaylists(limit: DiscoverLimits.neteasePlaylistLimit,
                                                   offset: offset)
        if case .success(let content) = result, !content.items.isEmpty {
            await codec.write(content, key: key, day: day)
        }
        return result
    }

    /// 网易歌单详情（`netease-playlist-<id>` 本地日缓存；≤`DiscoverLimits.neteasePlaylistDetailSongs` 首；
    /// 空/失败不写缓存）。
    public func loadNeteasePlaylistDetail(id: String, force: Bool) async
        -> Result<PlaylistDetail, AppFailure> {
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return .failure(.unknown("netease-detail-id-empty")) }
        let day = today()
        let key = DiscoverCacheKey.neteasePlaylistDetail(trimmedID)
        if !force, let envelope = codec.read(PlaylistDetail.self, key: key), envelope.day == day {
            return .success(envelope.payload)
        }
        let result = await source.neteasePlaylistDetail(id: trimmedID,
                                                        limit: DiscoverLimits.neteasePlaylistDetailSongs)
        if case .success(let detail) = result, !detail.songs.isEmpty {
            await codec.write(detail, key: key, day: day)
        }
        return result
    }

    /// B 站期数索引：`bili-periods-<kind>` 本地日缓存（跨日/下拉刷新才重查 `all_period` → 新期自动换）。
    public func loadBiliPeriods(kind: BiliChartKind, force: Bool) async
        -> Result<[BiliPeriod], AppFailure> {
        let day = today()
        let key = DiscoverCacheKey.biliPeriods(kind)
        if !force, let envelope = codec.read([BiliPeriod].self, key: key), envelope.day == day {
            return .success(envelope.payload)
        }
        let result = await source.biliPeriods(kind: kind)
        if case .success(let periods) = result, !periods.isEmpty {
            await codec.write(periods, key: key, day: day)
        }
        return result
    }

    /// B 站某一期榜单：`listID == nil` = 最新期；期数索引按本地日、榜单行按期 `bili-chart-<listID>` 缓存
    /// （同一期内容不变，跨日不重取；`force` 同时绕过期数索引与榜单缓存 → 下拉刷新可换新期）。
    public func loadBiliChartPage(kind: BiliChartKind, listID: Int?, force: Bool) async
        -> Result<BiliChartPage, AppFailure> {
        let periods: [BiliPeriod]
        switch await loadBiliPeriods(kind: kind, force: force) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let list):
            periods = list
        }
        let target: BiliPeriod?
        if let listID {
            target = periods.first { $0.listID == listID }
        } else {
            target = periods.first
        }
        guard let target else { return .failure(.unknown("bili-period-missing")) }
        let targetIndex = periods.firstIndex(of: target) ?? 0
        let previousPublishedAt = targetIndex + 1 < periods.count
            ? periods[targetIndex + 1].publishedAt : nil

        let key = DiscoverCacheKey.biliChart(listID: target.listID)
        if !force, let envelope = codec.read([BiliChartItem].self, key: key),
           !envelope.payload.isEmpty {
            return .success(BiliChartPage(kind: kind, period: target, items: envelope.payload,
                                          previousPublishedAt: previousPublishedAt))
        }
        let result = await source.biliChart(listID: target.listID)
        switch result {
        case .failure(let failure):
            return .failure(failure)
        case .success(let items):
            guard !items.isEmpty else { return .failure(.unknown("bili-chart-empty")) }
            await codec.write(items, key: key, day: today())
            return .success(BiliChartPage(kind: kind, period: target, items: items,
                                          previousPublishedAt: previousPublishedAt))
        }
    }

    /// 歌手歌曲分页：**每一页都按本地日缓存**（T40）。酷我 `artistMusic` 按 IP 频率限流，
    /// 同一个歌手当天再次进入/来回翻页不再重复请求；只有缓存未命中才打 source。
    /// 记录一条诊断（页码 + 成功条数 / 失败码）用于真机区分 429 与超时。
    public func loadArtistSongs(artistID: String, page: Int, force: Bool) async
        -> Result<ArtistSongPage, AppFailure> {
        let pageNumber = clampPage(page)
        let day = today()
        let key = DiscoverCacheKey.artistSongs(artistID: artistID, page: pageNumber)
        if !force, let envelope = codec.read(ArtistSongPage.self, key: key), envelope.day == day {
            diagnostics.record("discover.artistSongs.cache artist=\(artistID) page=\(pageNumber) n=\(envelope.payload.items.count)",
                                level: .info)
            return .success(envelope.payload)
        }
        let result = await source.artistSongs(artistID: artistID, page: pageNumber)
        switch result {
        case .success(let content):
            diagnostics.record("discover.artistSongs.ok artist=\(artistID) page=\(pageNumber) n=\(content.items.count)",
                                level: .info)
            if !content.items.isEmpty {
                await codec.write(content, key: key, day: day)
            }
        case .failure(let failure):
            diagnostics.record("discover.artistSongs.fail artist=\(artistID) page=\(pageNumber) reason=\(AppFailureCode.encode(failure))",
                                level: .warning)
        }
        return result
    }

    // MARK: - 内部

    private func today() -> LocalDay {
        LocalDay.today(now: now(), calendar: calendar)
    }

    private func clampPage(_ page: Int) -> Int {
        page < 1 ? 1 : page
    }

    private func cachedSection(_ id: DiscoverSectionID, day: LocalDay,
                               force: Bool) -> DiscoverSectionContent? {
        guard !force else { return nil }
        guard let envelope = codec.read(DiscoverSectionContent.self, key: .section(id)),
              envelope.day == day,
              envelope.payload.sectionID == id else { return nil }
        return envelope.payload
    }

    private func finishSection(_ result: Result<DiscoverSectionContent, AppFailure>,
                               id: DiscoverSectionID, day: LocalDay) async
        -> Result<DiscoverSectionContent, AppFailure> {
        switch result {
        case .failure(let failure):
            return .failure(failure)
        case .success(let content):
            guard content.sectionID == id else {
                return .failure(.unknown("discover-section-mismatch"))
            }
            if !content.isEmpty {
                await codec.write(content, key: .section(id), day: day)
            }
            return .success(content)
        }
    }
}
