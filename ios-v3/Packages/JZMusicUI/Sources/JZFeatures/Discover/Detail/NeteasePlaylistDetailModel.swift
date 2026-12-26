import Foundation
import Observation
import JZCore
import JZDomain

/// 网易歌单详情（S2）：`loadNeteasePlaylistDetail(id:force:)`；上限 `DiscoverLimits.neteasePlaylistDetailSongs`
/// （= `ImportPolicies.maxSongs` 1000，复用网易共享取数器按 trackIds 补全）、保持接口顺序（不排序/不删行，D4）。
///
/// 字段口径（A 线 `NeteaseDiscoverParser` / `PlaylistDetail`）：
/// - `name` → 标题；空则 fallback（卡片名/Banner 标题）→ 再空用「网易歌单」（不造标题）；
/// - `creator` → `creator.nickname | userId`，空则不显示创建者；
/// - `coverImgUrl` → `coverURL`；空则 fallback；
/// - `trackCount` → `totalSongCount = max(trackCount ?? songs.count, songs.count)`；
///   加载期只有 fallback 首数（来自卡片/Banner）时先用它，**未知时不显示 fake 0**；
/// - `playCount`：仅 >0 显示（`shortCount` + "次播放"）；0/缺失不显示；
/// - `songs` = 前 ≤1000 首；`总曲数 > 已载入` → `DiscoverCopy.playlistLoadedNote`「已载入 X 首 / 共 N 首」，
///   与酷我详情同一诚实口径；
/// - 刷新失败且已有内容：保留旧内容 + `FailureCopy.discoverStaleNotice`；无内容：`.failed`。
@MainActor
@Observable
public final class NeteasePlaylistDetailModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var detail: PlaylistDetail?
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var notice: String?

    public let playlistID: String
    private let fallbackName: String
    private let fallbackCoverURL: String?
    private let fallbackSongCount: Int?
    private let fallbackCreator: String
    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(playlistID: String,
                fallbackName: String = "",
                fallbackCoverURL: String? = nil,
                fallbackSongCount: Int? = nil,
                fallbackCreator: String = "",
                repository: any DiscoverRepositoryProtocol) {
        self.playlistID = playlistID
        self.fallbackName = fallbackName
        self.fallbackCoverURL = fallbackCoverURL
        self.fallbackSongCount = fallbackSongCount
        self.fallbackCreator = fallbackCreator
        self.repository = repository
    }

    // MARK: - 展示投影（加载期用 fallback，不写假数字）

    public var title: String {
        if let name = nonEmpty(detail?.name) { return name }
        if let fallback = nonEmpty(fallbackName) { return fallback }
        return DiscoverCopy.neteasePlaylistLabel
    }

    public var creator: String {
        if let name = nonEmpty(detail?.creator) { return name }
        return fallbackCreator
    }

    public var coverURL: String? {
        detail?.coverURL ?? fallbackCoverURL
    }

    public var playCount: Int {
        detail?.playCount ?? 0
    }

    public var playCountText: String? {
        guard playCount > 0 else { return nil }
        return "\(DiscoverCopy.shortCount(playCount)) 次播放"
    }

    /// 已知总曲数：详情返回后以真实 `totalSongCount` 为准；加载期用卡片 fallback（>0 才用）；都不知 → nil（不写 0 首）。
    public var knownSongCount: Int? {
        if let detail {
            let total = max(detail.totalSongCount, detail.songs.count)
            if total > 0 { return total }
        }
        if let fallbackSongCount, fallbackSongCount > 0 {
            return max(fallbackSongCount, tracks.count)
        }
        return tracks.isEmpty ? nil : tracks.count
    }

    /// 真实总曲数；不会小于已载入条数（不让「共 N 首」小于已载入）。
    public var totalSongCount: Int {
        max(knownSongCount ?? tracks.count, tracks.count)
    }

    /// 头部 meta：`N 首 · 网易歌单 · 创建者`；首数未知时只写来源（不写「0 首」）。
    public var metaText: String {
        guard let count = knownSongCount, count > 0 else {
            return DiscoverCopy.neteasePlaylistLabel
        }
        return DiscoverCopy.neteasePlaylistMeta(songCount: count, creator: creator)
    }

    /// 仅在「总曲数 > 已载入」时显示「已载入 X 首 / 共 N 首」；已全部载入时 hero meta 已有「N 首」，
    /// 不再重复一行「共 N 首」（M8-6 G-6）。列表还没有内容时不显示（加载/失败态不写假数字）。
    public var loadedNote: String? {
        guard tracks.count > 0, tracks.count < totalSongCount else { return nil }
        return DiscoverCopy.playlistLoadedNote(loaded: tracks.count, total: totalSongCount)
    }

    // MARK: - 加载 / 刷新 / 重试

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
        let outcome = await repository.loadNeteasePlaylistDetail(id: playlistID, force: force)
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

    private func nonEmpty(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }
}
