import Foundation
import JZCore
import JZDomain

/// 发现页酷我请求头：Referer `https://www.kuwo.cn/`，UA/Accept 复用搜索适配器的同一份
/// （`SearchHTTP`，同一 JZNetwork 模块内唯一一份 UA 常量，避免第二套 header 口径）。
enum DiscoverHTTP {
    static let kuwoReferer = "https://www.kuwo.cn/"

    static func kuwoHeaders() -> [String: String] {
        SearchHTTP.headers(referer: kuwoReferer)
    }
}

/// 发现页适配器共用执行器：URL → GET → `HTTPTransport` + `Deadline` → 非 2xx 映射 `.httpStatus`；
/// transport 抛出的 `AppFailure` 原样透传；2xx 交解析器（解析器返回 `Result<_, AppFailure>`）。
enum DiscoverAdapterRunner {
    static func fetch<T>(_ url: URL?, headers: [String: String],
                         transport: any HTTPTransport, label: String,
                         parse: (Data) -> Result<T, AppFailure>) async -> Result<T, AppFailure> {
        guard let url else { return .failure(.unknown("\(label)-url")) }
        let request = HTTPRequest(method: .get, url: url, headers: headers)
        let deadline = Deadline.after(TimeBudget.discoverRequest)
        do {
            let response = try await transport.send(request, before: deadline)
            guard response.isSuccess else { return .failure(.httpStatus(response.status)) }
            return parse(response.body)
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("\(label)-transport"))
        }
    }
}

/// 酷我发现页适配器（酷我热歌 / 最新单曲 / 歌单广场 / 歌单详情 / 歌手目录 / 歌手歌曲）。
/// 只负责取数与失败映射；解析/排序/分页规则全在 JZDomain（`Kuwo*Parser`、`DiscoverLatestRules`）。
public struct KuwoDiscoverAdapter: DiscoverRemoteSourcing {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure> {
        let rn = min(max(limit, 1), DiscoverLimits.kuwoHotPage)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoHot(rn: rn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-hot",
            parse: KuwoChartParser.parse)
    }

    public func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure> {
        let rn = min(max(limit, 1), DiscoverLimits.latestPage)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoLatest(rn: rn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-latest",
            parse: KuwoPlaylistParser.parseLatest)
    }

    public func playlistSquare(sort: PlaylistSquareSort,
                               page: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        let pn = max(page, 1)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoSquare(sort: sort, pn: pn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-square-\(sort.rawValue)",
            parse: KuwoPlaylistParser.parseSquare)
    }

    public func playlistDetail(id: String,
                               limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure> {
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return .failure(.unknown("kuwo-detail-id-empty")) }
        let rn = min(max(limit, 1), DiscoverLimits.playlistDetailPage)
        let requestedID = trimmedID
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoPlaylist(pid: requestedID, rn: rn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-detail",
            parse: { data in KuwoPlaylistParser.parseDetail(data, requestedID: requestedID) })
    }

    public func artists(category: Int, prefix: String,
                        page: Int) async -> Result<ArtistPage, AppFailure> {
        let pn = max(page, 1)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoArtistDirectory(category: category, prefix: prefix, pn: pn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-artists",
            parse: KuwoArtistParser.parseDirectory)
    }

    public func artistSongs(artistID: String,
                            page: Int) async -> Result<ArtistSongPage, AppFailure> {
        let trimmedID = artistID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return .failure(.unknown("kuwo-artist-songs-id-empty")) }
        let pn = max(page, 1)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoArtistSongs(artistID: trimmedID, pn: pn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-artist-songs",
            parse: KuwoArtistParser.parseSongs)
    }
}

/// 发现页数据源注册表（组合根 `AppContainer` 用 `DiscoverAdapterRegistry(transport: network).source` 注入）。
public struct DiscoverAdapterRegistry: Sendable {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public var source: any DiscoverRemoteSourcing {
        KuwoDiscoverAdapter(transport: transport)
    }
}
