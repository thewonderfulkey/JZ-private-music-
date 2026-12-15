import Foundation
import Observation
import JZCore
import JZDomain

/// 榜单整页数据源（M6-S2）：酷我热歌榜（S1）/ 网易热歌榜（S2）共用同一套模型与模板。
/// - 标题/来源 meta/screen/row/favorite identifier 按源不同；
/// - 数据：酷我 `loadChartSongs`（与酷我模块共用 `section-kuwoHot`）；网易 `loadNeteaseChartSongs`
///   （与网易模块共用 `section-neteaseHot`）；两者都保持接口原序（rank = 原序下标 + 1，不重排/不删行）。
public enum ChartSongsSource: String, Sendable, Equatable {
    case kuwo
    case netease

    public var title: String {
        self == .kuwo ? DiscoverCopy.kuwoHotTitle : DiscoverCopy.neteaseHotTitle
    }

    /// 加载/失败态的真实来源副标题（不写假数字）。
    public var sourceMeta: String {
        self == .kuwo ? DiscoverCopy.kuwoHotSource : DiscoverCopy.neteaseHotSource
    }

    public var screenIdentifier: String {
        self == .kuwo ? "screen.chart" : "screen.neteaseChart"
    }

    public var rowIdentifier: String {
        self == .kuwo ? "discover.chart.row" : "discover.neteaseChart.row"
    }

    public var favoriteIdentifier: String {
        self == .kuwo ? "discover.chart.row.favorite" : "discover.neteaseChart.row.favorite"
    }

    /// 拿到内容后的 meta：酷我「共 N 首 · 酷我官方榜 · 每日更新」；网易「共 N 首 · 网易官方榜 · 每日更新」。
    public func meta(count: Int) -> String {
        self == .kuwo ? DiscoverCopy.kuwoChartMeta(count) : DiscoverCopy.neteaseChartMeta(count)
    }
}

/// 榜单整页（S1 酷我热歌；S2 参数化支持网易热歌）：`load*ChartSongs(force:)` 取官方整页（≤100，接口原序）。
///
/// - 官方名次 = 接口原始序号（`ranks`）；本页搜索只过滤显示，rank 不变；
/// - 不下发排序/删行/过滤（D4）；
/// - 刷新失败且已有内容：保留旧内容 + `FailureCopy.discoverStaleNotice`；无内容：`.failed`。
@MainActor
@Observable
public final class ChartSongsModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var ranks: [TrackID: Int] = [:]
    public private(set) var notice: String?

    private let repository: any DiscoverRepositoryProtocol
    private let source: ChartSongsSource

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(repository: any DiscoverRepositoryProtocol, source: ChartSongsSource = .kuwo) {
        self.repository = repository
        self.source = source
    }

    /// 官方整页条数（= 已载入曲目数；meta 文案用它）。
    public var total: Int { tracks.count }

    public func start() async {
        guard !started else { return }
        started = true
        await load(force: false)
    }

    /// 下拉刷新 / 提示行重试：`force = true` 绕过当日缓存。
    public func refresh() async {
        await load(force: true)
    }

    /// 失败态 / 空态重试：同样强制重取。
    public func retry() async {
        await load(force: true)
    }

    private func load(force: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        // 首载/失败后重试显示骨架；刷新已有内容时不闪骨架、不清空。
        if tracks.isEmpty {
            phase = .loading
        }
        let outcome: Result<[DisplayedTrack], AppFailure>
        switch source {
        case .kuwo:
            outcome = await repository.loadChartSongs(force: force)
        case .netease:
            outcome = await repository.loadNeteaseChartSongs(force: force)
        }
        switch outcome {
        case .success(let songs):
            tracks = songs
            ranks = DiscoverTrackRanks.official(songs)
            notice = nil
            phase = songs.isEmpty ? .empty : .ready
        case .failure(let failure):
            if tracks.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
