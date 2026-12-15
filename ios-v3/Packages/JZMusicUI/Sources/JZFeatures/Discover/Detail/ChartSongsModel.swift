import Foundation
import Observation
import JZCore
import JZDomain

/// 酷我热歌整页（S1-6）：`loadChartSongs(force:)` 取官方整页（≤100，接口原序）。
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

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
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
        let outcome = await repository.loadChartSongs(force: force)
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
