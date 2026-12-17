import Foundation
import JZCore

/// 心动模式窄端口（M7-S2）：Feature/Playback 只经这些协议与引擎交互，不读信号源、不自己算推荐。

/// 五路信号读取（收藏/下载/导入/搜索/播放事件；生产由 `HeartbeatSignalCollector` 聚合）。
public protocol HeartbeatSignalReading: Sendable {
    func signals(now: Date) async -> HeartbeatSignals
}

/// 导入歌单只读口（生产只读 `Data/ImportedPlaylists.json`；IMP 未落地前无文件→空）。
public protocol HeartbeatPlaylistReading: Sendable {
    func importedSignals() async -> [HeartbeatImportSignal]
}

/// 热榜唯一读取口（T3/T9：复用发现页 `DiscoverRepository.loadChartSongs`，不另拉酷我榜）。
public protocol HeartbeatHotChartReading: Sendable {
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
}

extension DiscoverRepository: HeartbeatHotChartReading {}

/// 播放事件 + 不感兴趣的唯一持久化写入口（`Data/HeartbeatState.json`，T7）。
public protocol HeartbeatSignalStoring: Sendable {
    func events() async -> [HeartbeatPlayEvent]
    func append(_ event: HeartbeatPlayEvent) async
    func dislikedSongs() async -> Set<TrackID>
    func dislikedArtists() async -> Set<String>
    /// 对一首歌不感兴趣：歌曲硬排除 + 主歌手 ×0.15（D-05，直到一键恢复）。
    func dislike(track: TrackID, artist: String?) async
    func restoreDislikes() async
    func dislikedCount() async -> Int
}

/// 熟悉度滑杆唯一读口（设置值只来自 `SettingsStore` 的 `.heartbeatOldShare`，不缓存）。
public protocol HeartbeatSettingsReading: Sendable {
    func heartbeatOldShare() async -> Double
}

extension SettingsStore: HeartbeatSettingsReading {
    public func heartbeatOldShare() async -> Double { double(.heartbeatOldShare) }
}

/// 候选试流/预取（只经 `StreamServing.resolve` 播放入口；不升档 D-06）。
public protocol HeartbeatStreamResolving: Sendable {
    func resolve(_ track: DisplayedTrack, before deadline: Deadline) async -> StreamResolution
}

/// 播放引擎的「心动下一首」端口：曲终 / 用户下一首 / 锁屏下一首都先问它（T11）。
/// 返回 nil = 没拿到（播放引擎走原队列推进/末尾停住；引擎已置好提示，不静默停）。
public protocol HeartbeatNextProviding: Sendable {
    func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack?
}

/// Feature 侧只读投影 + 命令（`PlayerModel` 用）。
public protocol HeartbeatServing: Sendable {
    func snapshot() async -> HeartbeatSnapshot
    func updates() async -> AsyncStream<HeartbeatSnapshot>
    func dislikeCurrent() async
    func dislikeUpcoming(_ id: TrackID) async
    func playNowUpcoming(_ id: TrackID) async
}

/// 设置页只读计数 + 一键恢复（`SettingsModel` 用；不碰设置存储）。
public protocol HeartbeatAdmin: Sendable {
    func dislikedCount() async -> Int
    func restoreNotInterested() async
}
