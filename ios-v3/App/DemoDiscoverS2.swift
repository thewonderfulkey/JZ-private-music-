#if DEBUG
import Foundation
import JZCore
import JZDomain

/// M6-S2 发现页演示夹具与 B 站取流草稿提供者（仅 DEBUG；只在 `JZ_DEMO=1` 时由 `AppContainer` 注入）。
///
/// 口径：
/// - 确定性夹具，不读网络/文件、不引用 AppContainer/UI 类型（只 JZCore + JZDomain + Foundation）；
/// - 名称带 `Demo` 与 ASCII 编号，便于 XCUITest 用 ASCII 子串搜索与断言；不冒充真实内容；
/// - `DisplayedTrack` 构造统一走 `DemoDiscoverFixtures.makeTrack`（见 DemoDiscover.swift）：
///   本文件不直接写 `DisplayedTrack(`，避免与 `DemoBiliSeedProvider: TrackSeedProviding` 同文件
///   触发 G23 R2d（provider 文件不得造展示行）；B 站行映射只由 UI/Model 调 `BiliRowRules.track(from:)`；
/// - `DemoBiliSeedProvider` 给 B 站行一个**故意与榜单行不同**的取流 seed（平台 `.qq`、候选歌名/歌手/封面），
///   用于 UI 断言「展示身份=榜单行、解析只用于取流」；`JZ_DISCOVER_BILI_UNRESOLVED=1`（兼容
///   `JZ_DISCOVER_BILI_SEED_FAIL=1`）时返回解析失败（`BiliSeedFailure.unresolved`）。
///
/// 夹具命名表（`DiscoverUITests` 断言与之一致）：
/// | 模块 | 名称 | 备注 |
/// |---|---|---|
/// | Banner | `Demo 网易精选 001/002/003` | playlistID `demo-netease-pl-NNN`；`JZ_DISCOVER_BANNER_SINGLE=1` 只回 1 张 |
/// | 网易热歌 | `Demo 网易热歌 001`…`100` | artist `Demo 网易歌手 N`；id `demo-netease-hot-NNN`；platform 网易；coverURL nil |
/// | 网易歌单列表 | `Demo 网易歌单 001`…`030` | id `demo-netease-pl-NNN`；creator ""、playCount 0（哨兵）、songCount 55；coverURL nil |
/// | 网易歌单详情 | `Demo 网易歌单 NNN`；`Demo 网易歌单曲 001`…`120` | creator `Demo 网易用户`；total 120（120 首全载入）；playCount 54321；coverURL nil |
/// | B 站热歌期数 | 2026：234（12-04 周五）/233（11-27）/232（11-20）；2025：185（12-26）/184（12-19） | 最新 234 → 模块「第234期 · 每周五更新」；pill「第234期 · 12月4日更新」 |
/// | B 站热歌行 | 最新：`Demo B站热歌 001`…`020`（singer `Demo B站歌手 N`）；往期 `Demo B站热歌 <期>-NNN` | rank 1…20；heat 第 1 行 215.6万热、第 5 行 175.6万热、第 20 行 1234热 |
/// | B 站二创期数/行 | 2026：56（12-08 周二）/55（12-01）；2025：7（12-23）/6（12-16）；行 `Demo B站二创 001`…`030` 等 | 最新 56 → pill「第56期 · 12月8日更新」；二创第 1 行 645.4万热 |
enum DemoDiscoverFixturesS2 {
    // MARK: - 数量 / 演示值（夹具常量，非业务阈值；名字避开 G01 关键词）

    static let neteaseHotCount = 100
    static let neteasePlaylistCount = 115
    static let neteasePlaylistSongCount = 55
    static let neteaseDetailLoadedCount = 120
    static let neteaseDetailTotal = 120
    static let neteaseDetailPlayCount = 54321
    static let neteasePlaylistCreator = "Demo 网易用户"
    static let trackLength = 200.0

    static let biliHotRowCount = 20
    static let biliCreationRowCount = 30
    static let biliHotTopHeat = 2_155_817
    static let biliHotHeatStep = 100_000
    static let biliHotSmallHeat = 1_234
    static let biliCreationTopHeat = 6_453_790
    static let biliCreationHeatStep = 150_000
    static let biliRowCoverURL = "https://demo.invalid/bili-cover.jpg"
    static let seedCoverURL = "https://demo.invalid/seed-cover.jpg"
    static let seedPlatform: MusicPlatform = .qq
    static let seedLength = 200.0

    // MARK: - Banner（3 张可用；单张场景 1 张）

    static func banners(single: Bool = false) -> [BannerItem] {
        let all = [1, 2, 3].map { number -> BannerItem in
            let padded = pad3(number)
            return BannerItem(imageURL: "https://demo.invalid/banner-\(padded).jpg",
                              title: "Demo 网易精选 \(padded)",
                              playlistID: "demo-netease-pl-\(padded)")
        }
        if single, let first = all.first { return [first] }
        return all
    }

    // MARK: - 网易热歌（100 首；官方序=编号；模块取前 21）

    static func neteaseHotPage(limit: Int) -> NeteaseChartPage {
        NeteaseChartPage(songs: neteaseHotTracks(limit: limit), updateTime: nil)
    }

    static func neteaseHotTracks(limit: Int) -> [DisplayedTrack] {
        let count = max(0, min(limit, neteaseHotCount))
        return (0..<count).map { index in
            let number = index + 1
            let padded = pad3(number)
            return DemoDiscoverFixtures.makeTrack(platform: .netease,
                                                  id: "demo-netease-hot-\(padded)",
                                                  title: "Demo 网易热歌 \(padded)",
                                                  artists: ["Demo 网易歌手 \(number)"],
                                                  album: "Demo 网易专辑 \(padded)",
                                                  duration: trackLength,
                                                  coverURL: nil)
        }
    }

    // MARK: - 网易歌单列表（演示 115 张，100/页；首页子行取前 8；creator/playCount 为哨兵）

    static func neteasePlaylistsPage(limit: Int, offset: Int = 0) -> PlaylistSquarePage {
        let items = neteasePlaylists(limit: limit, offset: offset)
        return PlaylistSquarePage(total: neteasePlaylistCount, items: items)
    }

    static func neteasePlaylists(limit: Int, offset: Int = 0) -> [PlaylistSummary] {
        let start = max(0, min(offset, neteasePlaylistCount))
        let count = max(0, min(limit, neteasePlaylistCount - start))
        return (0..<count).map { index in
            let number = start + index + 1
            let padded = pad3(number)
            return PlaylistSummary(id: "demo-netease-pl-\(padded)",
                                   name: "Demo 网易歌单 \(padded)",
                                   coverURL: nil,
                                   creator: "",
                                   songCount: neteasePlaylistSongCount,
                                   playCount: 0)
        }
    }

    /// 详情名称随 id：`demo-netease-pl-NNN` → `Demo 网易歌单 NNN`（Banner 001/002/003 与列表 001..030 共用）。
    static func neteasePlaylistName(id: String) -> String {
        let mark = "demo-netease-pl-"
        if id.hasPrefix(mark) {
            let suffix = String(id.dropFirst(mark.count))
            if !suffix.isEmpty { return "Demo 网易歌单 \(suffix)" }
        }
        return "Demo 网易歌单"
    }

    // MARK: - 网易歌单详情（120 首全载入；total 120；playCount 54321；creator Demo 网易用户）

    static func neteasePlaylistDetail(id: String, limit: Int) -> PlaylistDetail {
        let count = max(0, min(limit, neteaseDetailLoadedCount))
        let idKey = id.replacingOccurrences(of: "demo-netease-pl-", with: "")
        let key = idKey.isEmpty ? "x" : idKey
        let songs = (0..<count).map { index -> DisplayedTrack in
            let number = index + 1
            let padded = pad3(number)
            return DemoDiscoverFixtures.makeTrack(platform: .netease,
                                                  id: "demo-netease-detail-\(key)-\(padded)",
                                                  title: "Demo 网易歌单曲 \(padded)",
                                                  artists: ["Demo 网易歌手 \(number)"],
                                                  album: "Demo 网易专辑 \(padded)",
                                                  duration: trackLength,
                                                  coverURL: nil)
        }
        return PlaylistDetail(id: id,
                              name: neteasePlaylistName(id: id),
                              coverURL: nil,
                              creator: neteasePlaylistCreator,
                              totalSongCount: neteaseDetailTotal,
                              playCount: neteaseDetailPlayCount,
                              songs: songs)
    }

    // MARK: - B 站期数（热歌/二创，各含 2026/2025 跨年；最新期与上一期相差 7 天）

    static func biliPeriods(kind: BiliChartKind) -> [BiliPeriod] {
        kind == .hot ? biliHotPeriods() : biliCreationPeriods()
    }

    private static func biliHotPeriods() -> [BiliPeriod] {
        [
            BiliPeriod(listID: 234, period: 234, publishedAt: east8Date(2026, 12, 4, 18), year: 2026),
            BiliPeriod(listID: 233, period: 233, publishedAt: east8Date(2026, 11, 27, 18), year: 2026),
            BiliPeriod(listID: 232, period: 232, publishedAt: east8Date(2026, 11, 20, 18), year: 2026),
            BiliPeriod(listID: 185, period: 185, publishedAt: east8Date(2025, 12, 26, 18), year: 2025),
            BiliPeriod(listID: 184, period: 184, publishedAt: east8Date(2025, 12, 19, 18), year: 2025),
        ]
    }

    private static func biliCreationPeriods() -> [BiliPeriod] {
        [
            BiliPeriod(listID: 56, period: 56, publishedAt: east8Date(2026, 12, 8, 18), year: 2026),
            BiliPeriod(listID: 55, period: 55, publishedAt: east8Date(2026, 12, 1, 18), year: 2026),
            BiliPeriod(listID: 7, period: 7, publishedAt: east8Date(2025, 12, 23, 18), year: 2025),
            BiliPeriod(listID: 6, period: 6, publishedAt: east8Date(2025, 12, 16, 18), year: 2025),
        ]
    }

    /// 模块/整页最新期页面（primed 用）：最新期 + 上一期 `publishedAt`（模块副标题 7 天判定）。
    static func biliPage(kind: BiliChartKind) -> BiliChartPage {
        let periods = biliPeriods(kind: kind)
        let latest = periods[0]
        let previous = periods.count > 1 ? periods[1].publishedAt : nil
        let items = biliChart(kind: kind, listID: latest.listID) ?? []
        return BiliChartPage(kind: kind, period: latest, items: items, previousPublishedAt: previous)
    }

    static func biliKind(forListID listID: Int) -> BiliChartKind? {
        if biliHotPeriods().contains(where: { $0.listID == listID }) { return .hot }
        if biliCreationPeriods().contains(where: { $0.listID == listID }) { return .creation }
        return nil
    }

    /// 某期榜单行（最新期用无期号前缀名字；往期带 `<期>-` 前缀，便于切期断言行已换）。
    static func biliChart(kind: BiliChartKind, listID: Int) -> [BiliChartItem]? {
        let periods = biliPeriods(kind: kind)
        guard let period = periods.first(where: { $0.listID == listID }) else { return nil }
        let latestID = periods[0].listID
        let isLatest = listID == latestID
        let count = kind == .hot ? biliHotRowCount : biliCreationRowCount
        let word = kind == .hot ? "热歌" : "二创"
        let singerStem = kind == .hot ? "Demo B站歌手" : "Demo B站二创歌手"
        let albumStem = kind == .hot ? "Demo B站专辑" : "Demo B站二创专辑"
        let idStem = kind == .hot ? "demo-bili-hot" : "demo-bili-creation"
        return (0..<count).map { index in
            let number = index + 1
            let padded = pad3(number)
            let title = isLatest ? "Demo B站\(word) \(padded)" : "Demo B站\(word) \(period.period)-\(padded)"
            let singer = isLatest ? "\(singerStem) \(number)" : "\(singerStem) \(period.period)-\(number)"
            let album = isLatest ? "\(albumStem) \(padded)" : "\(albumStem) \(period.period)-\(padded)"
            return BiliChartItem(musicID: "\(idStem)-\(period.period)-\(padded)",
                                 title: title,
                                 singer: singer,
                                 album: album,
                                 heat: biliHeat(kind: kind, number: number),
                                 rank: number,
                                 coverURL: biliRowCoverURL)
        }
    }

    private static func biliHeat(kind: BiliChartKind, number: Int) -> Int {
        if kind == .hot {
            if number == biliHotRowCount { return biliHotSmallHeat }
            return biliHotTopHeat - (number - 1) * biliHotHeatStep
        }
        return biliCreationTopHeat - (number - 1) * biliCreationHeatStep
    }

    // MARK: - 工具

    private static func east8Date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        let components = DateComponents(year: year, month: month, day: day,
                                        hour: hour, minute: 0, second: 0)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private static func pad3(_ number: Int) -> String {
        String(format: "%03d", number)
    }
}

/// Demo B 站取流 seed 提供者（`AppContainer` 在 `JZ_DEMO` 下注入 `PlaybackEngine` / `DownloadEngine`）：
/// - 非 B 站行：透传 `TrackSeed(display:)`（与 `IdentityTrackSeedProvider` 同语义）；
/// - B 站行：返回**故意与榜单行不同**的候选 seed（平台 `.qq`、歌名「Demo 候选原曲 N」、歌手「Demo 候选歌手」、
///   封面 `seed-cover.jpg`）——展示身份只取榜单行，解析结果只进 seed（FR-HOME-009）；
/// - `JZ_DISCOVER_BILI_UNRESOLVED=1`（兼容 `JZ_DISCOVER_BILI_SEED_FAIL=1`）：返回 `.failure(.unknown(BiliSeedFailure.unresolved))`
///   → 点行后停在当前首并显示「没搜到这首歌的原曲，稍后再试」，行仍在列表/队列。
///
/// G23：本文件不构造 `DisplayedTrack`，`TrackSeed` 只在 App 的演示 provider 内构造（允许）。
struct DemoBiliSeedProvider: TrackSeedProviding {
    private let unresolved: Bool

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.unresolved = Self.flag(environment["JZ_DISCOVER_BILI_UNRESOLVED"])
            || Self.flag(environment["JZ_DISCOVER_BILI_SEED_FAIL"])
    }

    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        guard display.isBilibiliChartRow else {
            return .success(TrackSeed(display: display))
        }
        if unresolved {
            return .failure(.unknown(BiliSeedFailure.unresolved))
        }
        let raw = display.id.raw
        let number = raw.split(separator: "-").last.map(String.init) ?? raw
        return .success(TrackSeed(platform: DemoDiscoverFixturesS2.seedPlatform,
                                  platformID: "demo-bili-seed-\(raw)",
                                  title: "Demo 候选原曲 \(number)",
                                  artists: ["Demo 候选歌手"],
                                  album: "Demo 候选专辑",
                                  duration: DemoDiscoverFixturesS2.seedLength,
                                  coverURL: DemoDiscoverFixturesS2.seedCoverURL))
    }

    private static func flag(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["1", "true", "yes", "on"].contains(value)
    }
}

extension DemoDiscoverFixtures {
    /// `JZ_DISCOVER_CACHED=1` / `JZ_DISCOVER_STALE=1` 预置子行：网易歌单子行（与 `square-netease-p1` 同一份夹具）。
    static func primedSubRows(day: LocalDay) -> DiscoverPrimedSubRows {
        [
            .neteasePlaylists: DiscoverPrimedSubRow(
                day: day,
                items: DemoDiscoverFixturesS2.neteasePlaylists(limit: DiscoverLimits.neteasePlaylistLimit)
            ),
        ]
    }
}
#endif
