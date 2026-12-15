import Foundation
import JZCore

/// 发现页外部数据源（酷我/网易/B 站统一由适配器实现；S2 扩展 banner/netease/bilibili）。
public protocol DiscoverRemoteSourcing: Sendable {
    func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure>
    func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure>
    func playlistSquare(sort: PlaylistSquareSort, page: Int) async -> Result<PlaylistSquarePage, AppFailure>
    func playlistDetail(id: String, limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure>
    func artists(category: Int, prefix: String, page: Int) async -> Result<ArtistPage, AppFailure>
    func artistSongs(artistID: String, page: Int) async -> Result<ArtistSongPage, AppFailure>
}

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

/// 发现页仓库（缓存 + 网络 + 本地日）；首页引擎与各详情页共用同一份缓存口径。
public protocol DiscoverRepositoryProtocol: Sendable {
    func loadSection(_ id: DiscoverSectionID, force: Bool) async -> Result<DiscoverSectionContent, AppFailure>
    func loadSquarePage(sort: PlaylistSquareSort, page: Int, force: Bool) async -> Result<PlaylistSquarePage, AppFailure>
    func loadPlaylistDetail(id: String, force: Bool) async -> Result<KuwoPlaylistDetail, AppFailure>
    func loadArtistDirectory(category: Int, prefix: String, page: Int, force: Bool) async -> Result<ArtistPage, AppFailure>
    func loadArtistSongs(artistID: String, page: Int, force: Bool) async -> Result<ArtistSongPage, AppFailure>
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
    func loadLatestSongs(force: Bool) async -> Result<[DiscoverRelease], AppFailure>
}
