import Foundation
import JZCore

/// 酷我发现页数据源（S1；酷我适配器只实现这一组，不替别的源背桩）。
public protocol KuwoDiscoverSourcing: Sendable {
    func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure>
    func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure>
    func playlistSquare(sort: PlaylistSquareSort, page: Int) async -> Result<PlaylistSquarePage, AppFailure>
    func playlistDetail(id: String, limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure>
    func artists(category: Int, prefix: String, page: Int) async -> Result<ArtistPage, AppFailure>
    func artistSongs(artistID: String, page: Int) async -> Result<ArtistSongPage, AppFailure>
    /// 歌手搜索（与歌手大全同源；T6 歌手大全模糊搜索、T4 播放页歌手查找共用）。
    func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], AppFailure>
}

/// 网易 / Banner 发现数据源（S2）。
public protocol NeteaseDiscoverSourcing: Sendable {
    /// 网易首页 Banner 块（原始条目；可用性过滤在 `BannerRules.usable`，空/失败 → 隐藏）。
    func banners() async -> Result<[BannerItem], AppFailure>
    /// 网易热歌榜（`id=3778678`，v3 失败/空回退 v1；≤100 首官方原序）。
    func neteaseHotChart(limit: Int) async -> Result<NeteaseChartPage, AppFailure>
    /// 网易歌单列表（`/api/playlist/list`，广场网易来源与首页子行共用）；offset 分页，total 来自接口。
    func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, AppFailure>
    /// 网易歌单详情（v6→v3 取数 + `trackIds` 补歌；≤`DiscoverLimits.neteasePlaylistDetailSongs` 首）。
    func neteasePlaylistDetail(id: String, limit: Int) async -> Result<PlaylistDetail, AppFailure>
}

/// B 站发现数据源（S2）。
public protocol BiliDiscoverSourcing: Sendable {
    /// B 站榜期数索引（`all_period`，按 `priod` 降序；含年份 key 与 `publish_time`）。
    func biliPeriods(kind: BiliChartKind) async -> Result<[BiliPeriod], AppFailure>
    /// B 站某一期榜单行（`music_list?list_id=`，接口原序；rank 缺省按下标+1）。
    func biliChart(listID: Int) async -> Result<[BiliChartItem], AppFailure>
}

/// 发现页外部数据源（组合协议：酷我/网易/B 站统一由 `DiscoverAdapterRegistry` 聚合注入仓库）。
public protocol DiscoverRemoteSourcing: KuwoDiscoverSourcing, NeteaseDiscoverSourcing, BiliDiscoverSourcing {}

/// 发现页缓存文件端口（同步读用于首帧 prime；异步写；失败不阻塞 UI）。
public protocol DiscoverCacheBacking: Sendable {
    func readSync(_ fileName: String) -> Data?
    func write(_ data: Data, fileName: String) async throws(AppFailure)
    func remove(fileName: String) async
    func listFileNames() -> [String]
}

/// 一个 section 的加载器：远程 section 调仓库；本地 section（最近播放/我的歌单）读本机存储。
/// `force == true` 表示下拉刷新/重试：远程 loader 应绕过当日缓存强制重取。
public struct DiscoverSectionLoader: Sendable {
    public let id: DiscoverSectionID
    public let load: @Sendable (_ force: Bool) async -> Result<DiscoverSectionContent, AppFailure>

    public init(id: DiscoverSectionID,
                load: @escaping @Sendable (_ force: Bool) async -> Result<DiscoverSectionContent, AppFailure>) {
        self.id = id
        self.load = load
    }
}

/// 一个子行（S2：歌单广场模块下的网易歌单子行）的加载器：与 section 同一套缓存/日键/显隐策略语义。
public struct DiscoverSubRowLoader: Sendable {
    public let id: DiscoverSubRowID
    public let load: @Sendable (_ force: Bool) async -> Result<[PlaylistSummary], AppFailure>

    public init(id: DiscoverSubRowID,
                load: @escaping @Sendable (_ force: Bool) async -> Result<[PlaylistSummary], AppFailure>) {
        self.id = id
        self.load = load
    }
}

/// 发现页仓库（缓存 + 网络 + 本地日）；首页引擎与各详情页共用同一份缓存口径。
public protocol DiscoverRepositoryProtocol: Sendable {
    func loadSection(_ id: DiscoverSectionID, force: Bool) async -> Result<DiscoverSectionContent, AppFailure>
    func loadSquarePage(sort: PlaylistSquareSort, page: Int, force: Bool) async -> Result<PlaylistSquarePage, AppFailure>
    func loadPlaylistDetail(id: String, force: Bool) async -> Result<KuwoPlaylistDetail, AppFailure>
    func loadArtistDirectory(category: Int, prefix: String, page: Int, force: Bool) async -> Result<ArtistPage, AppFailure>
    func loadArtistSongs(artistID: String, page: Int, force: Bool) async -> Result<ArtistSongPage, AppFailure>
    /// 歌手搜索（不落日缓存；歌手大全搜索与播放页歌手查找共用）。
    func loadArtistSearch(keyword: String) async -> Result<[ArtistSummary], AppFailure>
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
    func loadLatestSongs(force: Bool) async -> Result<[DiscoverRelease], AppFailure>
    // S2 网易 / B 站 / 子行
    /// 网易热歌整页：与首页模块共用 `section-neteaseHot`（100 首日缓存）。
    func loadNeteaseChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
    /// 网易歌单广场（来源=网易，分页；与首页网易歌单子行共用 p1 日缓存）。
    func loadNeteasePlaylistSquare(page: Int, force: Bool) async -> Result<PlaylistSquarePage, AppFailure>
    /// 网易歌单详情（`netease-playlist-<id>` 日缓存；≤`DiscoverLimits.neteasePlaylistDetailSongs` 首）。
    func loadNeteasePlaylistDetail(id: String, force: Bool) async -> Result<PlaylistDetail, AppFailure>
    /// B 站期数索引（`bili-periods-<kind>` 本地日缓存）。
    func loadBiliPeriods(kind: BiliChartKind, force: Bool) async -> Result<[BiliPeriod], AppFailure>
    /// B 站某一期榜单（`listID == nil` = 最新期；`bili-chart-<listID>` 按期缓存，`force` 绕过期数与榜单缓存）。
    func loadBiliChartPage(kind: BiliChartKind, listID: Int?, force: Bool) async -> Result<BiliChartPage, AppFailure>
}

extension DiscoverLimits {
    /// 网易歌单详情一次最多取多少首：复用歌单导入上限（`ImportPolicies.maxSongs = 1000`），
    /// `tracks` 被服务端截断时按 `trackIds` 补 `song/detail`；酷我详情仍用 `playlistDetailPage`（100）。
    public static let neteasePlaylistDetailSongs = ImportPolicies.maxSongs
}
