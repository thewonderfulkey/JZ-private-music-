import Foundation
import JZCore
import JZDomain

/// 网易发现页适配器（S2：Banner / 热歌榜 / 歌单列表 / 歌单详情）。
/// 请求头统一走 `DiscoverHTTP.neteaseHeaders()`（`Referer: https://music.163.com/`；UA/Accept 复用 `SearchHTTP`）。
///
/// - 只做取数与失败映射；解析/回退口径在 JZDomain（`NeteaseDiscoverParser`、`BannerParser`、`NeteaseDetailFallback`）。
/// - 热歌榜与歌单详情：v3 主腿 → v1 兜底；两次请求**共用一个** `Deadline.after(TimeBudget.discoverRequest)`
///   （避免最坏 2×20s）；HTTP 非 2xx 由 `DiscoverAdapterRunner` 映射 `.httpStatus`。
/// - 列表支持 offset 分页（`limit<=100`；`offset=(page-1)*limit`）；total/more 由接口返回。
public struct NeteaseDiscoverAdapter: NeteaseDiscoverSourcing {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func banners() async -> Result<[BannerItem], AppFailure> {
        await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.neteaseHomepage(),
            headers: DiscoverHTTP.neteaseHeaders(),
            transport: transport,
            label: "netease-banner",
            parse: BannerParser.parse)
    }

    public func neteaseHotChart(limit: Int) async -> Result<NeteaseChartPage, AppFailure> {
        let clamped = min(max(limit, 1), DiscoverLimits.neteaseHotPage)
        let identifier = DiscoverSourceIDs.neteaseHotChartID
        let deadline = Deadline.after(TimeBudget.discoverRequest)
        let transport = transport
        return await NeteaseDetailFallback.load(
            primary: {
                await DiscoverAdapterRunner.fetch(
                    DiscoverEndpoints.neteasePlaylistDetail(id: identifier, limit: clamped),
                    headers: DiscoverHTTP.neteaseHeaders(),
                    transport: transport,
                    label: "netease-hot-v3",
                    before: deadline,
                    parse: { NeteaseDiscoverParser.parseHotChart($0, limit: clamped) })
            },
            fallback: {
                await DiscoverAdapterRunner.fetch(
                    DiscoverEndpoints.neteasePlaylistDetailLegacy(id: identifier),
                    headers: DiscoverHTTP.neteaseHeaders(),
                    transport: transport,
                    label: "netease-hot-v1",
                    before: deadline,
                    parse: { NeteaseDiscoverParser.parseHotChart($0, limit: clamped) })
            },
            isUsable: { !$0.songs.isEmpty })
    }

    public func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        let clamped = min(max(limit, 1), DiscoverLimits.neteasePlaylistLimit)
        return await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.neteasePlaylistList(limit: clamped, offset: max(offset, 0)),
            headers: DiscoverHTTP.neteaseHeaders(),
            transport: transport,
            label: "netease-playlists",
            parse: { NeteaseDiscoverParser.parsePlaylistList($0, limit: clamped) })
    }

    public func neteasePlaylistDetail(id: String,
                                      limit: Int) async -> Result<PlaylistDetail, AppFailure> {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.unknown("netease-detail-id-empty")) }
        let clamped = min(max(limit, 1), DiscoverLimits.playlistDetailPage)
        let deadline = Deadline.after(TimeBudget.discoverRequest)
        let transport = transport
        return await NeteaseDetailFallback.load(
            primary: {
                await DiscoverAdapterRunner.fetch(
                    DiscoverEndpoints.neteasePlaylistDetail(id: trimmed, limit: clamped),
                    headers: DiscoverHTTP.neteaseHeaders(),
                    transport: transport,
                    label: "netease-detail-v3",
                    before: deadline,
                    parse: { NeteaseDiscoverParser.parsePlaylistDetail($0, requestedID: trimmed,
                                                                      limit: clamped) })
            },
            fallback: {
                await DiscoverAdapterRunner.fetch(
                    DiscoverEndpoints.neteasePlaylistDetailLegacy(id: trimmed),
                    headers: DiscoverHTTP.neteaseHeaders(),
                    transport: transport,
                    label: "netease-detail-v1",
                    before: deadline,
                    parse: { NeteaseDiscoverParser.parsePlaylistDetail($0, requestedID: trimmed,
                                                                      limit: clamped) })
            },
            isUsable: { !$0.songs.isEmpty })
    }
}

