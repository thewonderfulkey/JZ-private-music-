import Foundation
import JZCore

/// 下载记录的落盘映射（唯一一份：磁盘上是旧版 `DownloadRecord` 数组，
/// 迁移、本地播放器、旧版回滚都读同一个格式；内存里是 `DownloadItem`）。
public enum DownloadRecordCodec {
    public static func makeRecord(from item: DownloadItem) -> DownloadRecord {
        DownloadRecord(
            id: item.id.rawValue,
            song: Track(platform: item.track.platform.rawValue,
                        platformID: item.track.id.raw,
                        name: item.track.title,
                        singer: item.track.artists.joined(separator: "/"),
                        album: item.track.album,
                        duration: item.track.duration,
                        picURL: item.track.coverURL),
            streamURL: "",
            backendName: item.backend?.rawValue ?? "",
            quality: item.requestedQuality.rawValue,
            fileName: item.fileName ?? "",
            localPath: item.localPath,
            status: item.status.persistedValue,
            progress: item.progress.fraction,
            receivedBytes: item.progress.receivedBytes,
            totalBytes: item.progress.expectedBytes ?? item.progress.receivedBytes,
            expectedBytes: item.progress.expectedBytes,
            createdAt: item.createdAt,
            finishedAt: item.finishedAt,
            errorMessage: item.failure.map(AppFailureCode.encode),
            actualNote: item.actualQuality?.displayName,
            origin: item.origin?.rawValue,
            fileMissing: item.fileMissing,
            displayTrack: item.track,
            actualQualityRaw: item.actualQuality?.rawValue,
            containerRaw: item.container?.rawValue,
            confirmedLower: item.confirmedLowerQuality
        )
    }

    public static func makeItem(from record: DownloadRecord) -> DownloadItem {
        let track = record.displayTrack ?? displayTrack(from: record.song)
        let expected = record.expectedBytes ?? (record.totalBytes > 0 ? record.totalBytes : nil)
        return DownloadItem(
            id: DownloadID(rawValue: record.id),
            track: track,
            requestedQuality: QualityTier(rawValue: record.quality) ?? .standard,
            actualQuality: record.actualQualityRaw.flatMap(QualityTier.init(rawValue:)),
            backend: record.backendName.isEmpty ? nil : BackendID(record.backendName),
            container: record.containerRaw.flatMap(AudioContainer.init(rawValue:)),
            status: DownloadStatus(persisted: record.status),
            progress: DownloadProgress(receivedBytes: record.receivedBytes,
                                       expectedBytes: expected),
            fileName: record.fileName.isEmpty ? nil : record.fileName,
            localPath: record.localPath,
            failure: record.errorMessage.flatMap(AppFailureCode.decode),
            createdAt: record.createdAt,
            finishedAt: record.finishedAt,
            confirmedLowerQuality: record.confirmedLower ?? false,
            fileMissing: record.fileMissing ?? false,
            origin: record.origin.flatMap(AudioOrigin.init(rawValue:))
        )
    }

    /// 旧记录没有 `displayTrack`（M4 及更早写的），从 `Track` 还原展示字段。
    public static func displayTrack(from song: Track) -> DisplayedTrack {
        let platform = MusicPlatform(rawValue: song.platform) ?? .qq
        let artists = song.singer
            .split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return DisplayedTrack(id: TrackID(platform: song.platform, raw: song.platformID),
                              title: song.name,
                              artists: artists.isEmpty ? [song.singer] : artists,
                              album: song.album,
                              duration: song.duration,
                              coverURL: song.picURL,
                              platform: platform)
    }
}

/// 记录存储：一次读全量、一次写全量（记录量 < 5000 条，文件 < 2MB）。
public actor DownloadRecordStore {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: any FileStore, path: String = DownloadPolicies.recordsPath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func load() async -> [DownloadItem] {
        switch await store.load([DownloadRecord].self, from: path) {
        case .loaded(let records), .recoveredFromBackup(let records):
            return records.map(DownloadRecordCodec.makeItem(from:))
        case .empty:
            return []
        case .unrecoverable(let failure):
            diagnostics?.record("download-records-unreadable:\(failure)", level: .warning)
            return []
        }
    }

    public func save(_ items: [DownloadItem]) async {
        let records = items.map(DownloadRecordCodec.makeRecord(from:))
        do {
            try await store.save(records, to: path)
        } catch let failure {
            diagnostics?.record("download-records-save-failed:\(failure)", level: .error)
        }
    }
}

/// 保存位置（默认 = `Documents/Download/Music`；自选 = 用户目录的书签）。
public struct DownloadSaveLocation: Equatable, Sendable {
    public let displayName: String
    public let path: String
    public let isDefault: Bool

    public init(displayName: String, path: String, isDefault: Bool) {
        self.displayName = displayName
        self.path = path
        self.isDefault = isDefault
    }
}
