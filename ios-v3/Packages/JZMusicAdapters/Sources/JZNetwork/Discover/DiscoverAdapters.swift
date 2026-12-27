import Foundation
import JZCore
import JZDomain

/// 发现页请求头：Referer 按源区分，UA/Accept 复用搜索适配器的同一份
/// （`SearchHTTP`，同一 JZNetwork 模块内唯一一份 UA 常量，避免第二套 header 口径）。
enum DiscoverHTTP {
    static let kuwoReferer = "https://www.kuwo.cn/"
    static let neteaseReferer = "https://music.163.com/"

    static func kuwoHeaders() -> [String: String] {
        SearchHTTP.headers(referer: kuwoReferer)
    }

    static func neteaseHeaders() -> [String: String] {
        SearchHTTP.headers(referer: neteaseReferer)
    }
}

/// 发现页适配器共用执行器：URL → GET → `HTTPTransport` + `Deadline` → 非 2xx 映射 `.httpStatus`；
/// transport 抛出的 `AppFailure` 原样透传；2xx 交解析器（解析器返回 `Result<_, AppFailure>`）。
/// 瞬态失败在总 deadline 内自动重试一次（共享 `RetryRunner`；408/5xx/offline/timeout/decodeFailed，
/// 403/429/cancelled 永不重试）；每次尝试按 `TimeBudget.discoverAttempt` 封顶，首尝试不吃掉整个总预算。
/// `before` 可由调用方传入共享 deadline（如网易 v3→v1 回退共用 20s）；nil 时按 `TimeBudget.discoverRequest`。
/// `policy` 默认 `RetryPolicies.policy(attemptBudget: TimeBudget.discoverAttempt)`；歌手页「显示更多」
/// 用默认策略（瞬态最多 1 次重试，6s 单次预算）并先过 `RequestPacingGate`（T40），不另写重试循环。
enum DiscoverAdapterRunner {
    static func fetch<T: Sendable>(_ url: URL?, headers: [String: String],
                                   transport: any HTTPTransport, label: String,
                                   before deadline: Deadline? = nil,
                                   policy: RetryPolicy? = nil,
                                   parse: @Sendable (Data) -> Result<T, AppFailure>) async -> Result<T, AppFailure> {
        guard let url else { return .failure(.unknown("\(label)-url")) }
        let request = HTTPRequest(method: .get, url: url, headers: headers)
        let effectiveDeadline = deadline ?? Deadline.after(TimeBudget.discoverRequest)
        let retryPolicy = policy ?? RetryPolicies.policy(attemptBudget: TimeBudget.discoverAttempt)
        return await RetryRunner.run(
            before: effectiveDeadline,
            policy: retryPolicy
        ) { attemptDeadline in
            do {
                let response = try await transport.send(request, before: attemptDeadline)
                guard response.isSuccess else { return .failure(.httpStatus(response.status)) }
                return parse(response.body)
            } catch let failure as AppFailure {
                return .failure(failure)
            } catch {
                return .failure(.unknown("\(label)-transport"))
            }
        }
    }
}

/// 酷我发现页适配器（酷我热歌 / 最新单曲 / 歌单广场 / 歌单详情 / 歌手目录 / 歌手歌曲）。
/// 只负责取数与失败映射；解析/排序/分页规则全在 JZDomain（`Kuwo*Parser`、`DiscoverLatestRules`）。
public struct KuwoDiscoverAdapter: KuwoDiscoverSourcing {
    private let transport: any HTTPTransport
    /// 歌手歌曲翻页的唯一节流闸（T40）：连点不再连发，避免触发酷我按 IP 的频率限流（429「超过阈值」）。
    private let artistSongsGate: RequestPacingGate

    public init(transport: any HTTPTransport,
                artistSongsGate: RequestPacingGate = RequestPacingGate(
                    minInterval: TimeBudget.kuwoArtistMusicMinInterval)) {
        self.transport = transport
        self.artistSongsGate = artistSongsGate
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
        // T40：先过唯一节流闸（排队 + 最小间隔），再走唯一 RetryRunner（瞬态 1 次重试；429/403 不重试）。
        do {
            try await artistSongsGate.waitTurn()
        } catch {
            return .failure(.cancelled)
        }
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoArtistSongs(artistID: trimmedID, pn: pn),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-artist-songs",
            before: Deadline.after(TimeBudget.artistMoreRequest),
            policy: RetryPolicies.policy(attemptBudget: TimeBudget.artistMoreAttempt),
            parse: KuwoArtistParser.parseSongs)
    }

    public func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], AppFailure> {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return .failure(.unknown("kuwo-artist-search-empty")) }
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.kuwoArtistSearch(keyword: query, limit: limit),
            headers: DiscoverHTTP.kuwoHeaders(),
            transport: transport,
            label: "kuwo-artist-search",
            parse: KuwoArtistParser.parseSearchProfiles)
    }
}

/// 组合发现数据源：把酷我/网易/B 站三个适配器聚合成仓库需要的 `DiscoverRemoteSourcing`。
/// 各源只实现自己的子协议（`KuwoDiscoverSourcing`/`NeteaseDiscoverSourcing`/`BiliDiscoverSourcing`），
/// 这里做唯一转发；仓库/引擎看不到具体适配器类型。
private struct CombinedDiscoverSource: DiscoverRemoteSourcing {
    private let kuwo: KuwoDiscoverAdapter
    private let netease: NeteaseDiscoverAdapter
    private let bili: BiliDiscoverAdapter

    init(transport: any HTTPTransport) {
        self.kuwo = KuwoDiscoverAdapter(transport: transport)
        self.netease = NeteaseDiscoverAdapter(transport: transport)
        self.bili = BiliDiscoverAdapter(transport: transport)
    }

    // MARK: 酷我

    func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure> {
        await kuwo.kuwoHotChart(limit: limit)
    }

    func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure> {
        await kuwo.latestReleases(limit: limit)
    }

    func playlistSquare(sort: PlaylistSquareSort, page: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        await kuwo.playlistSquare(sort: sort, page: page)
    }

    func playlistDetail(id: String, limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure> {
        await kuwo.playlistDetail(id: id, limit: limit)
    }

    func artists(category: Int, prefix: String, page: Int) async -> Result<ArtistPage, AppFailure> {
        await kuwo.artists(category: category, prefix: prefix, page: page)
    }

    func artistSongs(artistID: String, page: Int) async -> Result<ArtistSongPage, AppFailure> {
        await kuwo.artistSongs(artistID: artistID, page: page)
    }

    func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], AppFailure> {
        await kuwo.artistSearch(keyword: keyword, limit: limit)
    }

    // MARK: 网易 / Banner

    func banners() async -> Result<[BannerItem], AppFailure> {
        await netease.banners()
    }

    func neteaseHotChart(limit: Int) async -> Result<NeteaseChartPage, AppFailure> {
        await netease.neteaseHotChart(limit: limit)
    }

    func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        await netease.neteasePlaylists(limit: limit, offset: offset)
    }

    func neteasePlaylistDetail(id: String, limit: Int) async -> Result<PlaylistDetail, AppFailure> {
        await netease.neteasePlaylistDetail(id: id, limit: limit)
    }

    // MARK: B 站

    func biliPeriods(kind: BiliChartKind) async -> Result<[BiliPeriod], AppFailure> {
        await bili.biliPeriods(kind: kind)
    }

    func biliChart(listID: Int) async -> Result<[BiliChartItem], AppFailure> {
        await bili.biliChart(listID: listID)
    }
}

/// 发现页数据源注册表（组合根 `AppContainer` 用 `DiscoverAdapterRegistry(transport: network).source` 注入）。
public struct DiscoverAdapterRegistry: Sendable {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public var source: any DiscoverRemoteSourcing {
        CombinedDiscoverSource(transport: transport)
    }
}
