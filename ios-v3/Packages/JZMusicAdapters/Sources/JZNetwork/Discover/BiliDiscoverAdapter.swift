import Foundation
import JZCore
import JZDomain

/// B 站发现页适配器（S2）：只负责取数与失败映射；解析/排序/缓存规则全在 JZDomain。
///
/// 口径（`work/bili-music-chart/report.md` 实测）：
/// - `all_period`（`list_type=1|3`）与 `music_list`（`list_id=`）均为匿名 GET，`web_location=333.934`；
/// - 无 cookie、无 csrf、无 w_rid、无需 Referer（实测直连 200）；UA 复用 JZNetwork 唯一 `SearchHTTP.userAgent`，
///   `Accept: application/json`（按实测条件不发 Referer）；
/// - 超时复用 `DiscoverAdapterRunner` 的 `TimeBudget.discoverRequest`（20s，与酷我同表）；
/// - HTTP 非 2xx → `.httpStatus`；transport 的 `AppFailure` 原样透传；解析器返回 `Result<_, AppFailure>`。
public struct BiliDiscoverAdapter: BiliDiscoverSourcing {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func biliPeriods(kind: BiliChartKind) async -> Result<[BiliPeriod], AppFailure> {
        await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.biliPeriods(kind: kind),
            headers: Self.headers,
            transport: transport,
            label: "bili-periods",
            parse: BiliChartParser.parsePeriods)
    }

    public func biliChart(listID: Int) async -> Result<[BiliChartItem], AppFailure> {
        await DiscoverAdapterRunner.fetch(
            DiscoverEndpoints.biliChart(listID: listID),
            headers: Self.headers,
            transport: transport,
            label: "bili-chart",
            parse: { data in BiliChartParser.parseChart(data, expectedListID: listID) })
    }

    private static var headers: [String: String] {
        ["User-Agent": SearchHTTP.userAgent, "Accept": "application/json"]
    }
}
