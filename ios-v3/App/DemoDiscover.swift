#if DEBUG
import Foundation
import JZCore
import JZDomain

/// 发现页离线演示夹具（M6-S1；仅 DEBUG，只在 `JZ_DEMO=1` 时注入）。
/// 口径：确定性夹具、不读网络/文件、不引用 AppContainer/UI；名称带 `Demo`+ASCII 编号供 UI 用例断言；
/// `JZ_DISCOVER_CACHED=1` 由 `AppContainer` 用 `primedContent` + hold loaders 实现。
/// 场景环境变量（仅 DEBUG；值大小写不敏感，逗号分隔）：
/// - `JZ_DISCOVER_FAIL`：`kuwoHot` / `newReleases` / `artists` / `playlistSquare`
///   （另支持 `playlistDetail` / `artistSongs`），或 `all` → 对应方法返回 `.failure(.offline)`。
/// - `JZ_DISCOVER_FAIL_ONCE`：同一「方法 + 参数」首次调用失败，之后成功（actor 内计数）。
///   `kuwoHot` = 酷我热歌首取失败、重试成功；`all` = 所有方法各自首次失败。
/// - `JZ_DISCOVER_SLOW=1`：每次返回前等待 1.5s；`JZ_DISCOVER_SLOW_SQUARE_LANES` 按 lane 加延迟。
/// 夹具命名表（`DiscoverUITests` 断言与之一致）：
/// | 模块 | 名称 | 备注 |
/// |---|---|---|
/// | 酷我热歌 | `Demo 热歌 001`…`Demo 热歌 100` | artist `Demo 歌手 N`；id `demo-kw-N`；duration 200；coverURL nil |
/// | 最新单曲 | `Demo 新歌 001`…`Demo 新歌 100` | 已按 FR-HOME-008 排好：`2026-12-14` ×3、`2026-12-13` ×2…、末 2 条 nil |
/// | 歌单广场 | 热门 `Demo 热门歌单 001`…`075`；最新 `Demo 最新歌单 001`…`075` | id `demo-square-<hot|new>-NNN`；total 75；30/30/15 |
/// | 歌单详情 | 名称随 id；`Demo 歌单曲 001`…`Demo 歌单曲 100` | creator `Demo 用户`；totalSongCount 120；playCount 12345 |
/// | 歌手大全 | `Demo 全部歌手 001`… 等 7 分类各 45；字母 `Z Demo 歌手 1`…`3` | 7 分类 total 45，30+15；字母 total 3 |
/// | 歌手页 | `Demo 歌曲 001`…`Demo 歌曲 070` | 50+20 |
actor DemoDiscoverSource: DiscoverRemoteSourcing {
    private enum SectionKey {
        static let all = "all"
        static let kuwoHot = "kuwohot"
        static let newReleases = "newreleases"
        static let playlistSquare = "playlistsquare"
        static let artists = "artists"
        static let playlistDetail = "playlistdetail"
        static let artistSongs = "artistsongs"
        // S2 场景键（与 `JZ_DISCOVER_FAIL` / `JZ_DISCOVER_FAIL_ONCE` 值匹配前 lowercased）
        static let banner = "banner"
        static let neteaseHot = "neteasehot"
        static let neteasePlaylists = "neteaseplaylists"
        static let neteasePlaylistDetail = "neteaseplaylistdetail"
        /// Home B 站 section（periods + chart 都受它管）：`FAIL=bilibiliChart` → 模块隐藏（D-14）。
        static let bilibiliChart = "bilibilichart"
        /// 仅整页端点（periods + chart）：配合 `JZ_DISCOVER_CACHED=1` 做「Home 有缓存、整页失败」场景。
        static let biliDetail = "bilidetail"
        static let biliPeriods = "biliperiods"
        static let biliChart = "bilichart"
        static let biliHot = "bilihot"
        static let biliCreation = "bilicreation"
    }

    private let failKeys: Set<String>
    private let failOnceKeys: Set<String>
    private let slowMode: Bool
    private let slowSquareLanes: Set<String>
    private let bannerSingle: Bool
    private var failOnceCounts: [String: Int] = [:]

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.failKeys = Self.keySet(environment["JZ_DISCOVER_FAIL"])
        self.failOnceKeys = Self.keySet(environment["JZ_DISCOVER_FAIL_ONCE"])
        self.slowMode = Self.flag(environment["JZ_DISCOVER_SLOW"])
        self.slowSquareLanes = Self.keySet(environment["JZ_DISCOVER_SLOW_SQUARE_LANES"])
        self.bannerSingle = Self.flag(environment["JZ_DISCOVER_BANNER_SINGLE"])
    }

    // MARK: - DiscoverRemoteSourcing

    func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure> {
        if let failure = await gate(section: SectionKey.kuwoHot, call: "kuwoHotChart:\(limit)") {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.kuwoHotPage(limit: limit))
    }

    func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure> {
        if let failure = await gate(section: SectionKey.newReleases, call: "latestReleases:\(limit)") {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.latestItems(limit: limit))
    }

    func playlistSquare(sort: PlaylistSquareSort,
                        page: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        let call = "playlistSquare:\(sort.rawValue):\(page)"
        if let failure = await gate(section: SectionKey.playlistSquare, call: call,
                                    laneSlow: slowSquareLanes.contains(sort.rawValue)) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.squarePage(sort: sort, page: page))
    }

    func playlistDetail(id: String, limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure> {
        let call = "playlistDetail:\(id):\(limit)"
        if let failure = await gate(section: SectionKey.playlistDetail, call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.playlistDetail(id: id, limit: limit))
    }

    func artists(category: Int, prefix: String,
                 page: Int) async -> Result<ArtistPage, AppFailure> {
        let call = "artists:\(category):\(prefix):\(page)"
        if let failure = await gate(section: SectionKey.artists, call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.artistPage(category: category, prefix: prefix, page: page))
    }

    func artistSongs(artistID: String, page: Int) async -> Result<ArtistSongPage, AppFailure> {
        let call = "artistSongs:\(artistID):\(page)"
        if let failure = await gate(section: SectionKey.artistSongs, call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.artistSongPage(artistID: artistID, page: page))
    }


    // MARK: - S2 网易 / Banner / B 站（场景键见 SectionKey）

    func banners() async -> Result<[BannerItem], AppFailure> {
        if let failure = await gate(section: SectionKey.banner, call: "banners") {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixturesS2.banners(single: bannerSingle))
    }

    func neteaseHotChart(limit: Int) async -> Result<NeteaseChartPage, AppFailure> {
        let call = "neteaseHotChart:\(limit)"
        if let failure = await gate(section: SectionKey.neteaseHot, call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixturesS2.neteaseHotPage(limit: limit))
    }

    func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        let call = "neteasePlaylists:\(limit):\(offset)"
        if let failure = await gate(section: SectionKey.neteasePlaylists, call: call,
                                    laneSlow: slowSquareLanes.contains("netease")) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixturesS2.neteasePlaylistsPage(limit: limit, offset: offset))
    }

    func neteasePlaylistDetail(id: String, limit: Int) async -> Result<PlaylistDetail, AppFailure> {
        let call = "neteasePlaylistDetail:\(id):\(limit)"
        if let failure = await gate(section: SectionKey.neteasePlaylistDetail, call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixturesS2.neteasePlaylistDetail(id: id, limit: limit))
    }

    func biliPeriods(kind: BiliChartKind) async -> Result<[BiliPeriod], AppFailure> {
        let keys = biliKeys(kind: kind, extra: SectionKey.biliPeriods)
        if let failure = await gate(sections: keys, call: "biliPeriods:\(kind.key)") {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixturesS2.biliPeriods(kind: kind))
    }

    func biliChart(listID: Int) async -> Result<[BiliChartItem], AppFailure> {
        guard let kind = DemoDiscoverFixturesS2.biliKind(forListID: listID) else {
            return .failure(.unknown("demo-bili-unknown-list"))
        }
        let keys = biliKeys(kind: kind, extra: SectionKey.biliChart)
        if let failure = await gate(sections: keys, call: "biliChart:\(listID)") {
            return .failure(failure)
        }
        guard let items = DemoDiscoverFixturesS2.biliChart(kind: kind, listID: listID) else {
            return .failure(.unknown("demo-bili-unknown-list"))
        }
        return .success(items)
    }

    /// B 站 gate 公共键：`bilibiliChart`（整模块/整页）/ `biliDetail`（整页端点）/ `biliHot`|`biliCreation`（按榜）+ 端点键。
    private func biliKeys(kind: BiliChartKind, extra: String) -> [String] {
        [
            SectionKey.bilibiliChart,
            SectionKey.biliDetail,
            kind == .hot ? SectionKey.biliHot : SectionKey.biliCreation,
            extra,
        ]
    }

    // MARK: - 场景闸（延迟 / 常失败 / 首次失败）

    /// 返回非 nil 表示本次调用应失败（先延迟再判定；取消时返回 `.cancelled`）。
    func gate(section: String, call: String, laneSlow: Bool = false) async -> AppFailure? {
        await gate(sections: [section], call: call, laneSlow: laneSlow)
    }

    /// 多键版：任一键命中（或 `all`）即失败；`FAIL_ONCE` 按「调用串」首次失败、之后成功。
    /// 注：`biliDetail`/`biliHot`/`biliCreation` 等同时管多个端点时，`FAIL_ONCE` 仍是每个调用串各自首次；
    /// 整页失败→重试恢复请用 `JZ_DISCOVER_CACHED=1` + `JZ_DISCOVER_FAIL_ONCE=biliChart`（periods 成功、chart 首败）。
    private func gate(sections: [String], call: String, laneSlow: Bool = false) async -> AppFailure? {
        if slowMode || laneSlow {
            let delay = laneSlow
                ? DemoDiscoverFixtures.slowSquareLaneNanoseconds
                : DemoDiscoverFixtures.slowNanoseconds
            do {
                try await Task.sleep(for: .nanoseconds(delay))
            } catch {
                return .cancelled
            }
        }
        let keys = sections.map { $0.lowercased() }
        if failKeys.contains(SectionKey.all) || keys.contains(where: { failKeys.contains($0) }) {
            return .offline
        }
        if failOnceKeys.contains(SectionKey.all) || keys.contains(where: { failOnceKeys.contains($0) }) {
            let seen = (failOnceCounts[call] ?? 0) + 1
            failOnceCounts[call] = seen
            if seen == 1 {
                return .offline
            }
        }
        return nil
    }

    private static func keySet(_ raw: String?) -> Set<String> {
        guard let raw else { return [] }
        let keys = raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return Set(keys)
    }

    private static func flag(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["1", "true", "yes", "on"].contains(value)
    }
}

/// UI 用例专用：发现页内存缓存 backing（不落盘；`JZ_DEMO` 下替代 `DiscoverCacheLive`）。
///
/// 为什么需要：若 `JZ_DEMO` 沿用磁盘缓存，同一模拟器里先跑的「正常」用例会把今日 section 写进
/// `Library/Caches/Discover/`，后面的 `JZ_DISCOVER_FAIL=all` / `JZ_DISCOVER_FAIL_ONCE=kuwoHot`
/// 用例会先读到今日缓存、根本不触发失败行/重试（跨用例污染，用例不再确定）；失败场景还会被前一次
/// 运行留下的缓存影响。`JZ_DEMO` 一律用内存 backing：每次启动都是空缓存（cached 场景仍由
/// `DemoDiscoverFixtures.primedContent` 预置）。真实磁盘缓存口径由 `DiscoverCacheTests` 单测与
/// 真机证据覆盖；Release 不编译本文件。
final class DemoDiscoverMemoryCache: DiscoverCacheBacking, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data] = [:]

    func readSync(_ fileName: String) -> Data? {
        lock.withLock { files[fileName] }
    }

    func write(_ data: Data, fileName: String) async throws(AppFailure) {
        lock.withLock { files[fileName] = data }
    }

    func remove(fileName: String) async {
        lock.withLock { files[fileName] = nil }
    }

    func listFileNames() -> [String] {
        lock.withLock { files.keys.sorted() }
    }
}

/// 夹具构造器（唯一数据定义处：`DemoDiscoverSource` 与 `primedContent` 共用同一份）。
enum DemoDiscoverFixtures {
    // MARK: - 数量 / 演示值（夹具常量，非业务阈值）

    static let kuwoHotCount = 100
    static let latestCount = 100
    static let latestSameDayCount = 3
    static let latestUndatedCount = 2
    static let squareTotal = 75
    static let squarePageSize = 30
    static let playlistLoadedCount = 100
    static let playlistTotalCount = 120
    static let playlistCreator = "Demo 用户"
    static let squareCreator = "Demo 用户"
    static let squareSongCount = 120
    static let squarePlayCount = 12345
    static let artistTotal = 45
    static let artistPageSize = 30
    static let artistLetterTotal = 3
    static let artistSongTotal = 70
    static let artistSongPageSize = 50
    static let artistFansBase = 10_000
    static let artistFansStep = 137
    static let artistAlbumCount = 5
    static let trackLength = 200.0
    static let slowNanoseconds: UInt64 = 1_500_000_000
    /// 歌单广场单 lane 延迟（`JZ_DISCOVER_SLOW_SQUARE_LANES`）：足够 UI 用例在目标加载期间核对已呈现内容。
    /// Intel CI 的 UI 查询/滚动开销可能超过 10 秒，10s 窗口会在点击前就加载完；这里拉到 60s，测试再等目标落地。
    static let slowSquareLaneNanoseconds: UInt64 = 60_000_000_000
    /// 固定基准日（最新单曲夹具），不依赖运行时的「今天」，跨日/跨时区确定。
    static let latestBaseDate = (year: 2026, month: 12, day: 14)
    static let kuwoPublishedDate = "2026-12-15"

    // MARK: - 今日缓存（`JZ_DISCOVER_CACHED=1` 由 AppContainer 使用）

    /// 预置今日缓存：S1 五个数据 section + S2 三个 section（Banner/网易热歌/B 站；`recentPlays` 为空 → 隐藏）。
    /// key 与 `DiscoverSectionID` 一致；`kuwoHot`/`newReleases` 为 100 首，`artists` 45/30 条，
    /// `playlistSquare` hot total 75 / 30 条；`neteaseHot` 100 首；`bilibiliChart` 最新热歌期 20 行。
    /// 子行由 `DemoDiscoverFixturesS2.primedSubRows(day:)` 单独预置（`AppContainer` 传入引擎）。
    static func primedContent(day: LocalDay) -> DiscoverPrimedCache {
        var primed: DiscoverPrimedCache = [:]
        primed[.banner] = DiscoverPrimedSection(
            day: day,
            content: .banner(DemoDiscoverFixturesS2.banners()))
        primed[.artists] = DiscoverPrimedSection(
            day: day,
            content: .artists(artistPage(category: DiscoverArtistDirectory.allCategoryID,
                                         prefix: "", page: 1)))
        primed[.recentPlays] = DiscoverPrimedSection(day: day, content: .recentPlays([]))
        primed[.newReleases] = DiscoverPrimedSection(
            day: day,
            content: .newReleases(latestItems(limit: latestCount)))
        primed[.kuwoHot] = DiscoverPrimedSection(
            day: day,
            content: .kuwoHot(kuwoHotPage(limit: kuwoHotCount)))
        primed[.neteaseHot] = DiscoverPrimedSection(
            day: day,
            content: .neteaseHot(DemoDiscoverFixturesS2.neteaseHotPage(
                limit: DemoDiscoverFixturesS2.neteaseHotCount)))
        primed[.bilibiliChart] = DiscoverPrimedSection(
            day: day,
            content: .bilibiliChart(DemoDiscoverFixturesS2.biliPage(kind: .hot)))
        primed[.playlistSquare] = DiscoverPrimedSection(
            day: day,
            content: .playlistSquare(squarePage(sort: .hot, page: 1)))
        return primed
    }

    /// 统一展示行构造（S2 网易夹具用；`DemoDiscoverS2.swift` 不直接写 `DisplayedTrack(`，
    /// 避免与 `DemoBiliSeedProvider: TrackSeedProviding` 同文件触发 G23 R2d）。
    static func makeTrack(platform: MusicPlatform, id: String, title: String,
                          artists: [String], album: String, duration: TimeInterval,
                          coverURL: String?) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: id),
                       title: title,
                       artists: artists,
                       album: album,
                       duration: duration,
                       coverURL: coverURL,
                       platform: platform)
    }

    // MARK: - 酷我热歌（100 首，官方顺序 = 001..100）

    static func kuwoHotPage(limit: Int) -> KuwoChartPage {
        KuwoChartPage(publishedDate: kuwoPublishedDate, songs: kuwoHotTracks(limit: limit))
    }

    static func kuwoHotTracks(limit: Int) -> [DisplayedTrack] {
        let count = max(0, min(limit, kuwoHotCount))
        return (0..<count).map { index in
            let number = index + 1
            let padded = pad3(number)
            return DisplayedTrack(
                id: trackID("demo-kw-\(number)"),
                title: "Demo 热歌 \(padded)",
                artists: ["Demo 歌手 \(number)"],
                album: "Demo 专辑 \(padded)",
                duration: trackLength,
                coverURL: nil,
                platform: .kuwo
            )
        }
    }

    // MARK: - 最新单曲（100 首，已按 FR-HOME-008 稳定排序）

    /// 与 `latestItems` 一一对应的发行日：前 3 条同日 `2026-12-14`，之后每天 2 条逐日递减，
    /// 最后 2 条缺日期（`nil`）。整体日期非递增 → 同日保序、缺日期排最后。
    static func latestReleaseDates() -> [String?] {
        let undatedStart = latestCount - latestUndatedCount + 1
        return (1...latestCount).map { number in
            if number >= undatedStart { return nil }
            if number <= latestSameDayCount { return dayString(offset: 0) }
            let offset = (number - latestSameDayCount - 1) / 2 + 1
            return dayString(offset: offset)
        }
    }

    static func latestItems(limit: Int) -> [DiscoverRelease] {
        let count = max(0, min(limit, latestCount))
        let dates = latestReleaseDates()
        return (0..<count).map { index in
            let number = index + 1
            let padded = pad3(number)
            let track = DisplayedTrack(
                id: trackID("demo-new-\(padded)"),
                title: "Demo 新歌 \(padded)",
                artists: ["Demo 歌手 \(number)"],
                album: "Demo 专辑 \(padded)",
                duration: trackLength,
                coverURL: nil,
                platform: .kuwo
            )
            return DiscoverRelease(track: track, releaseDate: dates[index])
        }
    }

    // MARK: - 歌单广场（total 75：hot/new 各自 001..075；30/30/15）

    static func squarePage(sort: PlaylistSquareSort, page: Int) -> PlaylistSquarePage {
        PlaylistSquarePage(total: squareTotal, items: squareItems(sort: sort, page: page))
    }

    static func squareItems(sort: PlaylistSquareSort, page: Int) -> [PlaylistSummary] {
        let safePage = max(page, 1)
        let start = (safePage - 1) * squarePageSize
        guard start < squareTotal else { return [] }
        let end = min(start + squarePageSize, squareTotal)
        let idPrefix = sort == .new ? "demo-square-new-" : "demo-square-hot-"
        let namePrefix = sort == .new ? "Demo 最新歌单 " : "Demo 热门歌单 "
        return (start..<end).map { index in
            let padded = pad3(index + 1)
            return PlaylistSummary(
                id: "\(idPrefix)\(padded)",
                name: "\(namePrefix)\(padded)",
                coverURL: nil,
                creator: squareCreator,
                songCount: squareSongCount,
                playCount: squarePlayCount
            )
        }
    }

    // MARK: - 歌单详情（总 120 首、已载入 100 首、creator 演示用户、播放量 12345）

    static func playlistDetail(id: String, limit: Int) -> KuwoPlaylistDetail {
        let count = max(0, min(limit, playlistLoadedCount))
        let songs = (0..<count).map { index in
            let number = index + 1
            let padded = pad3(number)
            return DisplayedTrack(
                id: trackID("demo-pl-\(padded)"),
                title: "Demo 歌单曲 \(padded)",
                artists: ["Demo 歌手 \(number)"],
                album: "Demo 专辑 \(padded)",
                duration: trackLength,
                coverURL: nil,
                platform: .kuwo
            )
        }
        return KuwoPlaylistDetail(
            id: id,
            name: playlistName(id: id),
            coverURL: nil,
            creator: playlistCreator,
            totalSongCount: playlistTotalCount,
            playCount: squarePlayCount,
            songs: songs
        )
    }

    /// 歌单详情名称随 id：广场卡 id → 对应名称；未知 id 给通用演示名。
    static func playlistName(id: String) -> String {
        let hotMark = "demo-square-hot-"
        let newMark = "demo-square-new-"
        if id.hasPrefix(hotMark) {
            return "Demo 热门歌单 " + String(id.dropFirst(hotMark.count))
        }
        if id.hasPrefix(newMark) {
            return "Demo 最新歌单 " + String(id.dropFirst(newMark.count))
        }
        return "Demo 歌单"
    }

    // MARK: - 歌手大全（7 分类各 45：30+15；字母前缀 3 条，名字以该字母开头）

    static let artistCategoryNames: [Int: String] = [
        0: "全部歌手",
        11: "华语歌手",
        13: "欧美歌手",
        12: "组合歌手",
        4: "日韩男歌手",
        5: "日韩女歌手",
        6: "日韩组合歌手",
    ]

    static func artistCategoryName(_ category: Int) -> String {
        artistCategoryNames[category] ?? "全部歌手"
    }

    static func artistPage(category: Int, prefix: String, page: Int) -> ArtistPage {
        let safePage = max(page, 1)
        if let letter = letterPrefix(prefix) {
            guard safePage == 1 else { return ArtistPage(total: artistLetterTotal, items: []) }
            let items = (1...artistLetterTotal).map { number in
                ArtistSummary(
                    id: "demo-artist-letter-\(letter)-\(number)",
                    name: "\(letter) Demo 歌手 \(number)",
                    alias: nil,
                    avatarURL: nil,
                    fans: artistFansBase + number * artistFansStep,
                    songCount: artistSongTotal,
                    albumCount: artistAlbumCount
                )
            }
            return ArtistPage(total: artistLetterTotal, items: items)
        }
        let start = (safePage - 1) * artistPageSize
        guard start < artistTotal else { return ArtistPage(total: artistTotal, items: []) }
        let end = min(start + artistPageSize, artistTotal)
        let label = artistCategoryName(category)
        let items = (start..<end).map { index in
            let number = index + 1
            let padded = pad3(number)
            return ArtistSummary(
                id: "demo-artist-\(category)-\(padded)",
                name: "Demo \(label) \(padded)",
                alias: nil,
                avatarURL: nil,
                fans: artistFansBase + number * artistFansStep,
                songCount: artistSongTotal,
                albumCount: artistAlbumCount
            )
        }
        return ArtistPage(total: artistTotal, items: items)
    }

    // MARK: - 歌手页歌曲（total 70：50+20）

    static func artistSongPage(artistID: String, page: Int) -> ArtistSongPage {
        if let featured = featuredArtistSongs(artistID: artistID, page: page) { return featured }
        let safePage = max(page, 1)
        let start = (safePage - 1) * artistSongPageSize
        guard start < artistSongTotal else {
            return ArtistSongPage(total: artistSongTotal, items: [])
        }
        let end = min(start + artistSongPageSize, artistSongTotal)
        let artistName = artistDisplayName(forID: artistID)
        let items = (start..<end).map { index in
            let number = index + 1
            let padded = pad3(number)
            return DisplayedTrack(
                id: trackID("demo-art-\(artistID)-\(padded)"),
                title: "Demo 歌曲 \(padded)",
                artists: [artistName],
                album: "Demo 专辑 \(padded)",
                duration: trackLength,
                coverURL: nil,
                platform: .kuwo
            )
        }
        return ArtistSongPage(total: artistSongTotal, items: items)
    }

    /// 歌手页歌曲的 artist 字段回推为对应歌手名（与目录卡片/详情标题一致）。
    static func artistDisplayName(forID artistID: String) -> String {
        if let featured = featuredArtistName(forID: artistID) { return featured }
        let letterMark = "demo-artist-letter-"
        if artistID.hasPrefix(letterMark) {
            let rest = String(artistID.dropFirst(letterMark.count))
            let parts = rest.split(separator: "-")
            if parts.count >= 2 {
                return "\(parts[0]) Demo 歌手 \(parts[1])"
            }
        }
        let categoryMark = "demo-artist-"
        if artistID.hasPrefix(categoryMark) {
            let rest = String(artistID.dropFirst(categoryMark.count))
            let parts = rest.split(separator: "-")
            if parts.count >= 2, let category = Int(parts[0]) {
                return "Demo \(artistCategoryName(category)) \(parts[1])"
            }
        }
        return "Demo 歌手"
    }

    // MARK: - 工具

    private static func trackID(_ raw: String) -> TrackID {
        TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw)
    }

    private static func pad3(_ number: Int) -> String {
        String(format: "%03d", number)
    }

    private static func dayString(offset: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0) ?? .current
        let baseParts = DateComponents(year: latestBaseDate.year,
                                       month: latestBaseDate.month,
                                       day: latestBaseDate.day)
        let base = calendar.date(from: baseParts) ?? Date(timeIntervalSince1970: 0)
        let target = calendar.date(byAdding: .day, value: -offset, to: base) ?? base
        let parts = calendar.dateComponents([.year, .month, .day], from: target)
        return String(format: "%04d-%02d-%02d",
                      parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 空 / `热门` / `hot` 视为不做字母筛选；其余按字母前缀（大写）返回 3 位。
    private static func letterPrefix(_ prefix: String) -> String? {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed == DiscoverArtistDirectory.hotLetter { return nil }
        if trimmed.lowercased() == "hot" { return nil }
        return trimmed.uppercased()
    }
}
#endif
