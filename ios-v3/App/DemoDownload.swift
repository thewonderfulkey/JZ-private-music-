#if DEBUG
import Foundation
import JZCore
import JZDomain

/// UI 用例专用：离线下载假件（没有任何网络与磁盘副作用）。
actor DemoDownloadServing: DownloadServing {
    private var order: [DownloadID] = []
    private var itemsByID: [DownloadID: DownloadItem] = [:]
    private var continuations: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]
    private var location = DownloadSaveLocation(displayName: "JZ 音乐/Download/Music",
                                                path: "Download/Music", isDefault: true)

    init(items: [DownloadItem] = DemoDownloadServing.seed()) {
        for item in items {
            itemsByID[item.id] = item
            order.append(item.id)
        }
    }

    /// M8-26 T123：UI 用例的大库夹具（仅 DEBUG + demo 环境变量 `JZ_DEMO_DOWNLOAD_COUNT`）。
    /// 默认 `seed()`（7 条）保持不变，不影响既有下载页用例。
    static func seed(count: Int) -> [DownloadItem] {
        guard count > 0 else { return seed() }
        let base = Date(timeIntervalSince1970: 1_800_000_000) // gate-g01-ok 演示数据
        var items: [DownloadItem] = []
        items.reserveCapacity(count)
        for index in 1...count {
            let id = String(format: "30000000-0000-0000-0000-%012d", index)
            let title = String(format: "演示歌曲 %03d", index)
            items.append(item(title, artist: "演示歌手", status: .completed, megabytes: 3.0,
                              createdAt: base + Double(index), id: id))
        }
        return items
    }

    static func seed() -> [DownloadItem] {
        let base = Date(timeIntervalSince1970: 1_800_000_000) // gate-g01-ok 演示数据
        // M8-27 T130：UI 用例需要「已存在同一录音」的夹具——播放页演示首曲是 晴天/周杰伦/叶惠美/269s，
        // 默认 seed 的 晴天是 演示专辑/240s（不同录音，不触发提示）。仅 `JZ_DEMO_DOWNLOAD_DUPLICATE=1` 时
        // 把第一条换成与演示首曲同录音的元数据（仅 DEBUG + demo，不影响既有 UI 用例）。
        let matchPlayerSong = ProcessInfo.processInfo.environment["JZ_DEMO_DOWNLOAD_DUPLICATE"] == "1"
        return [
            item("晴天", artist: "周杰伦", status: .completed, megabytes: 3.2,
                 createdAt: base, id: "10000000-0000-0000-0000-000000000001",
                 album: matchPlayerSong ? "叶惠美" : "演示专辑", // gate-g01-ok 演示数据
                 duration: matchPlayerSong ? 269 : 240), // gate-g01-ok 演示数据
            item("Yesterday", artist: "The Beatles", status: .completed, megabytes: 2.0,
                 createdAt: base + 5, id: "10000000-0000-0000-0000-000000000007"),
            item("稻香", artist: "周杰伦", status: .completed, megabytes: 2.8,
                 createdAt: base + 10, id: "10000000-0000-0000-0000-000000000002"),
            item("温柔", artist: "五月天", status: .completed, megabytes: 2.1,
                 createdAt: base + 20, id: "10000000-0000-0000-0000-000000000003"),
            item("夜曲", artist: "周杰伦", status: .completed, megabytes: 2.6,
                 createdAt: base + 30, fileMissing: true,
                 id: "10000000-0000-0000-0000-000000000004"),
            item("七里香", artist: "周杰伦", status: .failed, megabytes: 0,
                 createdAt: base + 40, failure: .noSource,
                 id: "10000000-0000-0000-0000-000000000005"),
            item("简单爱", artist: "周杰伦", status: .downloading, megabytes: 3.0,
                 createdAt: base + 50, progress: 0.42,
                 id: "10000000-0000-0000-0000-000000000006"),
        ]
    }

    private static func item(_ title: String, artist: String, status: DownloadStatus,
                             megabytes: Double, createdAt: Date,
                             progress: Double = 1, fileMissing: Bool = false,
                             failure: AppFailure? = nil, id: String,
                             album: String = "演示专辑",
                             duration: TimeInterval = 240) -> DownloadItem { // gate-g01-ok 演示数据
        let bytes = Int64(megabytes * Double(DownloadPolicies.bytesPerMegabyte))
        return DownloadItem(
            id: DownloadID(string: id) ?? DownloadID(),
            track: DisplayedTrack(id: TrackID(platform: "qq", raw: id), title: title,
                                  artists: [artist], album: album, duration: duration,
                                  coverURL: nil, platform: .qq),
            requestedQuality: .high,
            actualQuality: status == .failed ? nil : .high,
            backend: status == .failed ? nil : BackendID("qq-official"),
            container: status == .failed ? nil : .mp3,
            status: status,
            progress: DownloadProgress(receivedBytes: Int64(Double(bytes) * progress),
                                       expectedBytes: bytes),
            fileName: "\(artist) - \(title).mp3",
            localPath: fileMissing ? "Download/Music/\(artist) - \(title).mp3" : nil,
            failure: failure,
            createdAt: createdAt,
            finishedAt: status.isTerminal ? createdAt : nil,
            fileMissing: fileMissing
        )
    }

    func start() async {}

    func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        if let existing = snapshot().first(where: { $0.track.id == track.id }) {
            if existing.status == .completed, !existing.fileMissing {
                return .alreadyDownloaded(existing.id)
            }
            return .queued(existing.id)
        }
        let item = DownloadItem(track: track, requestedQuality: quality,
                                actualQuality: quality, backend: BackendID("qq-official"),
                                container: .mp3, status: .downloading,
                                progress: DownloadProgress(receivedBytes: 1, expectedBytes: 2_000_000),
                                fileName: "\(track.artistLine) - \(track.title).mp3")
        itemsByID[item.id] = item
        order.append(item.id)
        broadcast()
        Task { await self.finish(id: item.id) }
        return .queued(item.id)
    }

    func confirm(_ id: DownloadID) async {
        update(id) { item in
            item.status = .downloading
            item.confirmedLowerQuality = true
        }
    }

    func decline(_ id: DownloadID) async { remove(id) }

    func cancel(_ id: DownloadID) async { remove(id) }

    func delete(_ id: DownloadID) async { remove(id) }

    func retry(_ id: DownloadID) async -> DownloadEnqueueResult {
        guard var item = itemsByID[id] else { return .rejected(.fileMissing) }
        item.status = .downloading
        item.failure = nil
        item.fileMissing = false
        item.finishedAt = nil
        item.progress = DownloadProgress(receivedBytes: 1, expectedBytes: 2_000_000)
        itemsByID[id] = item
        broadcast()
        Task { await self.finish(id: id) }
        return .queued(id)
    }

    private func finish(id: DownloadID) async {
        try? await Task.sleep(nanoseconds: 300_000_000)
        update(id) { item in
            item.status = .completed
            item.failure = nil
            item.fileMissing = false
            item.finishedAt = Date()
            let expected = item.progress.expectedBytes ?? 2_000_000
            item.progress = DownloadProgress(receivedBytes: expected, expectedBytes: expected)
        }
    }

    func items() async -> [DownloadItem] { snapshot() }

    func changes() async -> AsyncStream<[DownloadItem]> {
        let (stream, continuation) = AsyncStream<[DownloadItem]>.makeStream()
        let id = UUID()
        continuations[id] = continuation
        continuation.yield(snapshot())
        continuation.onTermination = { [weak self] _ in
            Task { await self?.drop(id) }
        }
        return stream
    }

    func downloadedFile(for id: TrackID) async -> DownloadedFile? { nil }

    func refreshFilePresence() async {}

    func unresolved() async -> [DownloadItem] {
        DownloadListQuery.unresolved(snapshot())
    }

    func unresolvedText() async -> String {
        DownloadListQuery.unresolvedText(snapshot())
    }

    func saveLocation() async -> DownloadSaveLocation { location }

    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        guard url.lastPathComponent != "readonly" else { throw .permissionDenied(.files) }
        location = DownloadSaveLocation(displayName: url.lastPathComponent,
                                        path: url.path, isDefault: false)
        return location
    }

    func resetSaveLocation() async {
        location = DownloadSaveLocation(displayName: "JZ 音乐/Download/Music",
                                        path: "Download/Music", isDefault: true)
    }

    private func snapshot() -> [DownloadItem] {
        order.compactMap { itemsByID[$0] }
    }

    private func update(_ id: DownloadID, _ body: (inout DownloadItem) -> Void) {
        guard var item = itemsByID[id] else { return }
        body(&item)
        itemsByID[id] = item
        broadcast()
    }

    private func remove(_ id: DownloadID) {
        itemsByID[id] = nil
        order.removeAll { $0 == id }
        broadcast()
    }

    private func drop(_ id: UUID) {
        continuations[id] = nil
    }

    private func broadcast() {
        let value = snapshot()
        for continuation in continuations.values {
            continuation.yield(value)
        }
    }
}

// MARK: - 本地导入记录（M5-S3；UI 用例专用，全部在内存里，不碰磁盘）

extension DemoDownloadServing: LocalRecordWriting {
    func records() async -> [DownloadItem] {
        snapshot()
    }

    func record(for id: TrackID) async -> DownloadItem? {
        snapshot().first { $0.track.id == id }
    }

    func insertImported(_ drafts: [ImportedRecordDraft]) async -> [DownloadID] {
        var ids: [DownloadID] = []
        for draft in drafts {
            let item = DownloadItem(
                track: draft.track,
                requestedQuality: .standard,
                container: draft.container,
                status: .completed,
                progress: DownloadProgress(receivedBytes: draft.bytes, expectedBytes: draft.bytes),
                fileName: draft.fileName,
                localPath: draft.localPath,
                createdAt: Date(),
                finishedAt: Date(),
                origin: .localFile,
                trackMeta: draft.meta,
                fileFacts: draft.facts
            )
            itemsByID[item.id] = item
            order.append(item.id)
            ids.append(item.id)
        }
        broadcast()
        return ids
    }

    func updateTrack(_ id: TrackID, track: DisplayedTrack) async {
        guard let downloadID = snapshot().first(where: { $0.track.id == id })?.id else { return }
        update(downloadID) { item in
            item.track = track
        }
    }

    func updateLocalState(_ id: TrackID, meta: TrackMeta?, facts: LocalFileFacts?) async {
        guard let downloadID = snapshot().first(where: { $0.track.id == id })?.id else { return }
        update(downloadID) { item in
            if let meta { item.trackMeta = meta }
            if let facts { item.fileFacts = facts }
        }
    }
}

// MARK: - T106 分享假件（仅 DEBUG + JZ_DEMO=1；系统分享面板绝不真的弹出）

/// 场景环境变量（仅 DEBUG UI 用例）：
/// - 默认 / `downloaded`：按现有下载 seed，晴天/稻香已下载 320K（`JZ_DEMO_SHARE_SCENARIO` 不设时的默认）；
/// - `fresh`：视为都没下载，任何档位都走临时下载并按所选档完成；
/// - `low`：视为未下载，来源只有 128K（选 320K/FLAC 会弹低档确认）；
/// - `missing-cover` / `sidecar-only`：临时文件完成后元数据内嵌明确失败，验证清理与提示。
actor DemoShareServing: ShareSongServing {
    private let scenario: String
    private var downloadedFiles: [TrackID: DownloadedFile] = [:]
    private var order: [DownloadID] = []
    private var itemsByID: [DownloadID: DownloadItem] = [:]
    private var continuations: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]

    init() {
        let env = ProcessInfo.processInfo.environment
        let scenario = env["JZ_DEMO_SHARE_SCENARIO"] ?? "downloaded"
        self.scenario = scenario
        if scenario == "downloaded" || scenario.isEmpty {
            self.downloadedFiles = Self.seededDownloadedFiles()
        }
    }

    private static func seededDownloadedFiles() -> [TrackID: DownloadedFile] {
        var qualities: [String: QualityTier] = [:]
        for item in DemoDownloadServing.seed()
        where item.status == .completed && !item.fileMissing {
            qualities[downloadKey(item.track.title, item.track.artistLine)] =
                item.actualQuality ?? item.requestedQuality
        }
        var files: [TrackID: DownloadedFile] = [:]
        for track in DemoMode.tracks {
            guard let quality = qualities[downloadKey(track.title, track.artistLine)] else { continue }
            files[track.id] = makeDownloadedFile(track: track, quality: quality)
        }
        return files
    }

    private static func downloadKey(_ title: String, _ artist: String) -> String {
        title + "|" + artist
    }

    private static func makeDownloadedFile(track: DisplayedTrack,
                                           quality: QualityTier) -> DownloadedFile {
        let container: AudioContainer = quality == .lossless ? .flac : .mp3
        let fileName = "\(track.artistLine) - \(track.title).\(container.fileExtension)"
        let url = URL(fileURLWithPath: "/tmp/JZShare/demo-download/" + track.id.raw + "." + container.fileExtension)
        return DownloadedFile(trackID: track.id, url: url, fileName: fileName,
                              bytes: 3_200_000, quality: quality,
                              backend: BackendID("qq-official"), container: container)
    }

    func downloadedFileForShare(for trackID: TrackID) async -> DownloadedFile? {
        downloadedFiles[trackID]
    }

    func shareItems() async -> [DownloadItem] { snapshot() }

    func shareChanges() async -> AsyncStream<[DownloadItem]> {
        let (stream, continuation) = AsyncStream<[DownloadItem]>.makeStream()
        let id = UUID()
        continuations[id] = continuation
        continuation.yield(snapshot())
        continuation.onTermination = { [weak self] _ in
            Task { await self?.drop(id) }
        }
        return stream
    }

    func beginShareDownload(_ track: DisplayedTrack) async -> ShareDownloadStart {
        // T108：已下载任意档位直接发；未下载取最高可用档，来源不够自动降档（不询问）。
        if let existing = downloadedFiles[track.id] { return .useExisting(existing) }
        let requested = StreamPolicies.playbackQuality
        let actual: QualityTier = scenario == "low" ? .standard : .lossless
        let container: AudioContainer = actual == .lossless ? .flac : .mp3
        let fileName = "\(track.artistLine) - \(track.title).\(container.fileExtension)"
        let item = DownloadItem(track: track, requestedQuality: requested,
                                actualQuality: actual, backend: BackendID("qq-official"),
                                container: container, status: .resolving,
                                progress: .zero, fileName: fileName)
        itemsByID[item.id] = item
        order.append(item.id)
        broadcast()
        let id = item.id
        Task { await self.run(id: id, requested: requested, actual: actual) }
        return .started(id)
    }

    func cancelShareDownload(_ id: DownloadID) async { remove(id) }

    func finishShareDownload(_ id: DownloadID) async { remove(id) }

    func shareFileURL(for id: DownloadID) async -> URL? {
        guard let path = itemsByID[id]?.localPath else { return nil }
        return URL(fileURLWithPath: path)
    }

    private func run(id: DownloadID, requested: QualityTier, actual: QualityTier) async {
        do {
            try await Task.sleep(nanoseconds: 200_000_000)
        } catch {
            return
        }
        guard var item = itemsByID[id] else { return }
        item.actualQuality = actual
        if actual.rank < requested.rank { item.confirmedLowerQuality = true }
        item.status = .downloading
        item.progress = DownloadProgress(receivedBytes: 0, expectedBytes: 2_000_000)
        itemsByID[id] = item
        broadcast()
        await finish(id: id)
    }

    private func finish(id: DownloadID) async {
        do {
            try await Task.sleep(nanoseconds: 300_000_000)
        } catch {
            return
        }
        guard var item = itemsByID[id] else { return }
        item.status = .completed
        item.failure = nil
        item.finishedAt = Date()
        if let fileName = item.fileName {
            item.localPath = "/tmp/JZShare/\(id.rawValue.uuidString)/\(fileName)"
        }
        item.progress = DownloadProgress(receivedBytes: 2_000_000, expectedBytes: 2_000_000)
        itemsByID[id] = item
        broadcast()
    }

    private func remove(_ id: DownloadID) {
        itemsByID[id] = nil
        order.removeAll { $0 == id }
        broadcast()
    }

    private func drop(_ id: UUID) {
        continuations[id] = nil
    }

    private func snapshot() -> [DownloadItem] {
        order.compactMap { itemsByID[$0] }
    }

    private func broadcast() {
        let value = snapshot()
        for continuation in continuations.values {
            continuation.yield(value)
        }
    }
}

/// demo 元数据内嵌假件：默认返回 `.written`；场景变量可固定为缺封面/仅旁车以验证失败清理。
actor DemoShareMetadata: ShareMetadataEmbedding {
    func embedShareMetadata(for track: DisplayedTrack,
                            filePath: String,
                            container: AudioContainer) async -> ShareMetadataEmbeddingOutcome {
        switch ProcessInfo.processInfo.environment["JZ_DEMO_SHARE_SCENARIO"] ?? "" {
        case "missing-cover":
            return .missingCover
        case "sidecar-only":
            return .sidecarOnly
        default:
            return .written
        }
    }
}

/// demo 系统分享 presenter：只记录调用并异步回调完成（不弹 UIActivityViewController）。
@MainActor
final class DemoSharePresenter: SharePresenting {
    private(set) var requests: [SharePresentationRequest] = []
    private(set) var completionCount = 0

    func present(_ request: SharePresentationRequest,
                 completion: @escaping @Sendable (Bool) -> Void) {
        requests.append(request)
        Task { @MainActor in
            await Task.yield()
            completionCount += 1
            completion(true)
        }
    }
}
#endif
