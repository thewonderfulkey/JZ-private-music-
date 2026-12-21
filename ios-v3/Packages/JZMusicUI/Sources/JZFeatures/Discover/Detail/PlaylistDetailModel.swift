import Foundation
import Observation
import JZCore
import JZDomain

/// 酷我歌单详情（S1-10）：`loadPlaylistDetail(id:force:)`；最多 100 首、保持接口顺序（不排序/不删行，D4/D9）。
///
/// - 头部先显示广场卡带来的 `summary`，详情返回后以真实字段覆盖（名称/创建者/头图/首数/播放量）；
/// - `总曲数 > 已载入` 时由 `DiscoverCopy.playlistLoadedNote(loaded:total:)` 显示「已载入 100 首 / 共 N 首」；
/// - 刷新失败且已有内容：保留旧内容 + 提示；无内容：`.failed`。
@MainActor
@Observable
public final class PlaylistDetailModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var detail: KuwoPlaylistDetail?
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var notice: String?

    public let summary: PlaylistSummary

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(summary: PlaylistSummary, repository: any DiscoverRepositoryProtocol) {
        self.summary = summary
        self.repository = repository
    }

    public var title: String { detail?.name ?? summary.name }
    public var creator: String { detail?.creator ?? summary.creator }
    public var coverURL: String? { detail?.coverURL ?? summary.coverURL }
    public var playCount: Int { detail?.playCount ?? summary.playCount }

    /// 真实总曲数；若接口 total 异常偏小则以已载入条数为准（不让「共 N 首」小于已载入）。
    public var totalSongCount: Int {
        max(detail?.totalSongCount ?? summary.songCount, tracks.count)
    }

    /// 仅在「总曲数 > 已载入」时显示「已载入 X 首 / 共 N 首」；已全部载入时 hero meta 已有「N 首」，
    /// 不再重复一行「共 N 首」（M8-6 G-6）。列表还没有内容时不显示（加载/失败态不写假数字）。
    public var loadedNote: String? {
        guard tracks.count > 0, tracks.count < totalSongCount else { return nil }
        return DiscoverCopy.playlistLoadedNote(loaded: tracks.count, total: totalSongCount)
    }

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
        let outcome = await repository.loadPlaylistDetail(id: summary.id, force: force)
        switch outcome {
        case .success(let fetched):
            detail = fetched
            tracks = fetched.songs
            notice = nil
            phase = fetched.songs.isEmpty ? .empty : .ready
        case .failure(let failure):
            if tracks.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
