import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeQualityStream: QualityStreamServing {
    private let audio: ResolvedAudio?
    private let failure: AppFailure?
    /// T118：本地文件/播放缓存直取结果（nil = 未命中，需要联网）。
    private let cachedAudio: ResolvedAudio?
    private(set) var askedQualities: [QualityTier] = []
    /// 实际交给取流引擎的 target（S2：B 站行下载经 seed 解析，展示身份原样保留）。
    private(set) var targets: [PlaybackTarget] = []
    /// T118：本地/缓存直取（resolveLocalOrCached）查询次数。
    private(set) var localCacheChecks = 0
    /// 下载解析时传下来的剩余预算（2026-12-29：下载选档要用 `TimeBudget.downloadResolve`，不再是播放 8s）。
    private(set) var remainingBudgets: [Duration] = []

    init(audio: ResolvedAudio, cachedAudio: ResolvedAudio? = nil) {
        self.audio = audio
        self.failure = nil
        self.cachedAudio = cachedAudio
    }

    init(failure: AppFailure) {
        self.audio = nil
        self.failure = failure
        self.cachedAudio = nil
    }

    func resolveLocalOrCached(_ target: PlaybackTarget) async -> StreamResolution? {
        localCacheChecks += 1
        guard let cachedAudio else { return nil }
        return .resolved(cachedAudio)
    }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        targets.append(target)
        guard let audio else { return .failed(failure ?? .noSource) }
        return .resolved(audio)
    }

    func resolve(_ target: PlaybackTarget, quality: QualityTier,
                 before deadline: Deadline) async -> StreamResolution {
        targets.append(target)
        askedQualities.append(quality)
        remainingBudgets.append(deadline.remaining)
        guard let audio else { return .failed(failure ?? .noSource) }
        return .resolved(audio)
    }
}

actor FakeDownloadTransport: DownloadTransporting {
    private var continuation: AsyncStream<DownloadTransferEvent>.Continuation?
    private var pending: [DownloadTransferEvent] = []
    private(set) var started: [DownloadTransfer] = []
    private(set) var cancelled: [DownloadID] = []

    func start(_ transfer: DownloadTransfer) async throws(AppFailure) {
        started.append(transfer)
    }

    func cancel(_ id: DownloadID) async {
        cancelled.append(id)
    }

    func events() async -> AsyncStream<DownloadTransferEvent> {
        let (stream, continuation) = AsyncStream<DownloadTransferEvent>.makeStream()
        self.continuation = continuation
        for event in pending { continuation.yield(event) }
        pending.removeAll()
        return stream
    }

    func reconcile() async -> [DownloadTransferEvent] { [] }

    func emit(_ event: DownloadTransferEvent) async {
        if let continuation {
            continuation.yield(event)
        } else {
            pending.append(event)
        }
    }
}

actor FakeDownloadFiles: DownloadFilePort {
    private var contents: [String: Data] = [:]
    private var refusedRemoval: Set<String> = []
    private var location = DownloadSaveLocation(displayName: "下载",
                                                path: "Download/Music", isDefault: true)
    private(set) var locationChanges = 0

    /// T130：模拟删除失败（文件仍在）。
    func refuseRemoval(at path: String) {
        refusedRemoval.insert(path)
    }

    func destinationPath(for fileName: String) async -> String {
        "\(location.path)/\(fileName)"
    }

    func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String {
        let data: Data
        do {
            data = try Data(contentsOf: tempURL)
        } catch {
            throw AppFailure.fileMissing
        }
        contents[path] = data
        return path
    }

    func write(_ data: Data, path: String) async throws(AppFailure) -> String {
        contents[path] = data
        return path
    }

    func exists(at path: String) async -> Bool {
        contents[path] != nil
    }

    func size(at path: String) async -> Int64? {
        contents[path].map { Int64($0.count) }
    }

    func head(at path: String, bytes: Int) async -> [UInt8] {
        guard let data = contents[path] else { return [] }
        return [UInt8](data.prefix(bytes))
    }

    func remove(at path: String) async {
        guard !refusedRemoval.contains(path) else { return }
        contents[path] = nil
    }

    func url(for path: String) async -> URL? {
        guard contents[path] != nil else { return nil }
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return URL(fileURLWithPath: "/tmp/\(path)")
    }

    func saveLocation() async -> DownloadSaveLocation { location }

    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        guard url.lastPathComponent != "readonly" else { throw AppFailure.permissionDenied(.files) }
        locationChanges += 1
        location = DownloadSaveLocation(displayName: url.lastPathComponent,
                                        path: url.path, isDefault: false)
        return location
    }

    func resetSaveLocation() async {
        locationChanges += 1
        location = DownloadSaveLocation(displayName: "下载",
                                        path: "Download/Music", isDefault: true)
    }

    func put(_ data: Data, at path: String) {
        contents[path] = data
    }

    func data(at path: String) -> Data? { contents[path] }

    // T106 分享临时文件：只允许操作 /tmp/JZShare/ 下的路径（与真实端口同口径）。
    private static let shareTempRoot = "/tmp/JZShare"

    func shareTempPath(for requestID: DownloadID, fileName: String) async -> String {
        "\(Self.shareTempRoot)/\(requestID.rawValue.uuidString)/\(fileName)"
    }

    func copyIntoShareTemp(from source: URL, to path: String) async -> Bool {
        guard path.hasPrefix("/") else { return false }
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard standardized.hasPrefix(Self.shareTempRoot + "/") else { return false }
        let sourceKey = source.isFileURL
            ? URL(fileURLWithPath: source.path).standardizedFileURL.path
            : source.absoluteString
        guard let data = contents[sourceKey] else { return false }
        contents[standardized] = data
        return true
    }

    func removeShareTemp(at path: String) async -> Bool {
        guard path.hasPrefix("/") else { return false }
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard standardized.hasPrefix(Self.shareTempRoot + "/") else { return false }
        let existed = contents[standardized] != nil
        contents[standardized] = nil
        return existed
    }

    func cleanupShareTemps() async {
        for key in Array(contents.keys) where key.hasPrefix(Self.shareTempRoot + "/") {
            contents[key] = nil
        }
    }
}

actor FakeDownloadNetwork: DownloadNetworkPort {
    private var cellular: Bool

    init(cellular: Bool = false) {
        self.cellular = cellular
    }

    func isCellular() async -> Bool { cellular }
    func setCellular(_ value: Bool) { cellular = value }
}

struct FakeDownloadSettings: DownloadSettingsPort {
    let wifiOnly: Bool
    let background: Bool

    init(wifiOnly: Bool = false, background: Bool = true) {
        self.wifiOnly = wifiOnly
        self.background = background
    }

    func wifiOnlyDownload() async -> Bool { wifiOnly }
    func backgroundDownload() async -> Bool { background }
}

actor FakeDownloadNotifier: DownloadNotifying {
    private(set) var completed: [DownloadItem] = []

    init() {}

    func completed(_ item: DownloadItem) async {
        completed.append(item)
    }
}

actor MemoryDownloadFileStore: FileStore {
    private var files: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        files[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        files[path] = nil
    }

    func raw(at path: String) -> Data? { files[path] }
}

func mp3Body(bytes: Int) -> Data {
    var data = Data("ID3".utf8)
    data.append(Data(repeating: 0, count: max(0, bytes - 3)))
    return data
}

func downloadSong(duration: TimeInterval = 60) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: "qq", raw: "song-1"), title: "晴天",
                   artists: ["周杰伦"], album: "叶惠美", duration: duration,
                   coverURL: nil, platform: .qq)
}

func resolvedAudio(kbps: Int64 = 40, container: AudioContainer = .mp3,
                   totalBytes: Int64 = 300_000,
                   origin: AudioOrigin = .network) -> ResolvedAudio {
    ResolvedAudio(url: URL(string: "https://cdn.example.com/a.mp3")!,
                  backend: "qq-official",
                  facts: AudioFacts(container: container, totalBytes: totalBytes,
                                    measuredKbps: kbps, measuredDuration: 60,
                                    method: .rangeSniff),
                  identity: .same(.exactTitle), origin: origin,
                  headers: ["Referer": "https://y.qq.com/"])
}

@MainActor
enum DownloadTestSupport {
    static func engine(stream: FakeQualityStream,
                       transport: FakeDownloadTransport = FakeDownloadTransport(),
                       files: FakeDownloadFiles = FakeDownloadFiles(),
                       store: MemoryDownloadFileStore = MemoryDownloadFileStore(),
                       network: FakeDownloadNetwork = FakeDownloadNetwork(),
                       settings: FakeDownloadSettings = FakeDownloadSettings(),
                       notifier: FakeDownloadNotifier = FakeDownloadNotifier())
        -> (DownloadEngine, FakeDownloadTransport, FakeDownloadFiles, FakeDownloadNotifier) {
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        let engine = DownloadEngine(streams: stream, transport: transport, files: files,
                                    records: records, network: network, settings: settings,
                                    notifier: notifier, diagnostics: FakeLyricsDiagnostics())
        return (engine, transport, files, notifier)
    }

    static func wait(_ condition: @escaping () async -> Bool,
                     attempts: Int = 200) async {
        for _ in 0..<attempts {
            if await condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    static func waitStatus(_ engine: DownloadEngine, _ id: DownloadID,
                           _ status: DownloadStatus) async -> Bool {
        await wait { await engine.items().first(where: { $0.id == id })?.status == status }
        return await engine.items().first(where: { $0.id == id })?.status == status
    }
}
