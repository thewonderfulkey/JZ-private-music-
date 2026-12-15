import Foundation
import Observation
import JZCore
import JZDomain

/// 最新单曲整页（S1-7）：`loadLatestSongs(force:)` 取酷我官方新歌歌单整页（≤100，仓库侧已按发行日稳定排序）。
///
/// - 不在页面二次排序（排序唯一源在仓库/解析侧，D2）；
/// - 行不显示 rank；刷新失败且已有内容：保留旧内容 + 提示；无内容：`.failed`。
@MainActor
@Observable
public final class NewSongsModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var notice: String?

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
    }

    public var total: Int { tracks.count }

    public func start() async {
        guard !started else { return }
        started = true
        await load(force: false)
    }

    public func refresh() async {
        await load(force: true)
    }

    public func retry() async {
        await load(force: true)
    }

    private func load(force: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if tracks.isEmpty {
            phase = .loading
        }
        let outcome = await repository.loadLatestSongs(force: force)
        switch outcome {
        case .success(let releases):
            tracks = releases.map(\.track)
            notice = nil
            phase = tracks.isEmpty ? .empty : .ready
        case .failure(let failure):
            if tracks.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
