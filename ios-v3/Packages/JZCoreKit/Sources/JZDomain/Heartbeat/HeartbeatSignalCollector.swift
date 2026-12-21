import Foundation
import JZCore

/// 五路信号采集（M7-S2）：收藏 `addedAt` / 下载 `createdAt` / 搜索日期 / 导入 `importedAt` / 播放事件。
///
/// 全部走窄端口只读：`FavoriteReading`（`LibraryStore.favorites()`）、`DownloadServing.items()`、
/// `SearchHistoryEntryReading`（`LibraryStore.searchHistoryEntries()`）、`HeartbeatPlaylistReading`、
/// `HeartbeatSignalStoring.events()`。不联网、不写盘、不造第二份时间/身份。
///
/// `now` 由调用方固定：`signals(now:)` 以入参为本次快照的唯一 `now`（引擎用自己注入的 clock 取一次）；
/// 无入参的 `signals()` 用注入 `clock()` 取一次。两者都不在内部多次读时钟，保证同一批信号时间一致。
public struct HeartbeatSignalCollector: HeartbeatSignalReading, Sendable {
    private let favorites: any FavoriteReading
    private let downloads: any DownloadServing
    private let search: any SearchHistoryEntryReading
    private let playlists: any HeartbeatPlaylistReading
    private let plays: any HeartbeatSignalStoring
    private let clock: @Sendable () -> Date

    public init(favorites: any FavoriteReading,
                downloads: any DownloadServing,
                search: any SearchHistoryEntryReading,
                playlists: any HeartbeatPlaylistReading,
                plays: any HeartbeatSignalStoring,
                clock: @escaping @Sendable () -> Date = Date.init) {
        self.favorites = favorites
        self.downloads = downloads
        self.search = search
        self.playlists = playlists
        self.plays = plays
        self.clock = clock
    }

    /// 无调用方 `now` 时的便捷入口：用注入 `clock()` 固定一次。
    public func signals() async -> HeartbeatSignals {
        await signals(now: clock())
    }

    public func signals(now: Date) async -> HeartbeatSignals {
        let favoriteRead = await favorites.favorites()
        let downloadRead = await downloads.items()
        let searchRead = await search.searchHistoryEntries()
        let importRead = await playlists.importedSignals()
        let playRead = await plays.events()

        let favoriteSignals = favoriteRead.map { DatedTrack(track: $0.track, at: $0.addedAt) }
        // 下载信号 = 已完成的下载；`createdAt` 作时间（旧版口径）。
        let downloadSignals = downloadRead
            .filter { $0.status == .completed }
            .map { DatedTrack(track: $0.track, at: $0.createdAt) }
        let searchSignals = searchRead.map { DatedKeyword(keyword: $0.keyword, at: $0.recordedAt) }

        return HeartbeatSignals(downloads: downloadSignals,
                                favorites: favoriteSignals,
                                imports: importRead,
                                searches: searchSignals,
                                plays: playRead,
                                now: now)
    }
}

/// 导入歌单只读口（第五路信号）：只读 `Data/ImportedPlaylists.json`（`JSONFileStore` 信封，
/// payload = `[PlaylistSnapshot]`，由迁移/未来 IMP 写入）。
///
/// - 无文件 → 空；
/// - 坏文件 → 空 + 诊断（不崩）；
/// - `importedAt` 统一 Unix 秒；旧 2001 纪元秒由 `ImportRules.normalizedImportedAt` 兼容归一后读；
/// - `songs` 是旧 `Track` → `DownloadRecordCodec.displayTrack(from:)`；
/// - 跨歌单按 `TrackID` 去重，首个歌单名保留。
public struct ImportedPlaylistSnapshotReader: HeartbeatPlaylistReading, Sendable {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: any FileStore,
                path: String = MigrationPaths.newFile(for: .importedPlaylists) ?? "Data/ImportedPlaylists.json",
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func importedSignals() async -> [HeartbeatImportSignal] {
        switch await store.load([PlaylistSnapshot].self, from: path) {
        case .loaded(let snapshots), .recoveredFromBackup(let snapshots):
            return Self.signals(from: snapshots)
        case .empty:
            return []
        case .unrecoverable(let failure):
            diagnostics?.record("heartbeat-imports-unreadable:\(failure)", level: .warning)
            return []
        }
    }

    /// 快照 → 播放信号（纯映射；测试可直接调用）。
    static func signals(from snapshots: [PlaylistSnapshot]) -> [HeartbeatImportSignal] {
        var seen = Set<TrackID>()
        var out: [HeartbeatImportSignal] = []
        for snapshot in snapshots {
            // 兼容尚未归一化的旧快照（2001 纪元秒）：与新写入的 Unix 秒统一口径。
            let at = Date(timeIntervalSince1970: ImportRules.normalizedImportedAt(snapshot.importedAt))
            let playlistName = snapshot.name
            for song in snapshot.songs {
                let track = DownloadRecordCodec.displayTrack(from: song)
                guard seen.insert(track.id).inserted else { continue }
                out.append(HeartbeatImportSignal(track: track, playlistName: playlistName, at: at))
            }
        }
        return out
    }
}
