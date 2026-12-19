import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeQualityStream: QualityStreamServing {
    private let audio: ResolvedAudio?
    private let failure: AppFailure?
    private(set) var askedQualities: [QualityTier] = []
    /// 实际交给取流引擎的 target（S2：B 站行下载经 seed 解析，展示身份原样保留）。
    private(set) var targets: [PlaybackTarget] = []

    init(audio: ResolvedAudio) {
        self.audio = audio
        self.failure = nil
    }

    init(failure: AppFailure) {
        self.audio = nil
        self.failure = failure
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
    private var location = DownloadSaveLocation(displayName: "下载",
                                                path: "Download/Music", isDefault: true)
    private(set) var locationChanges = 0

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
        contents[path] = nil
    }

    func url(for path: String) async -> URL? {
        contents[path] == nil ? nil : URL(fileURLWithPath: "/tmp/\(path)")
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
    /// `prepare()` 被调用次数（K8：每个新入队任务请求一次，既有条目/retry 不重复请求）。
    private(set) var preparedCount = 0
    private var prepareHook: (@Sendable () async -> Void)?

    init() {}

    /// 可注入 prepare 行为（如挂起模拟慢授权；协议 `prepare()` 不 throws，拒绝在真实实现里只记诊断）。
    func setPrepareHook(_ hook: @escaping @Sendable () async -> Void) {
        prepareHook = hook
    }

    func prepare() async {
        preparedCount += 1
        await prepareHook?()
    }

    func completed(_ item: DownloadItem) async {
        completed.append(item)
    }
}

/// 可门控的 prepare 闸（验证「请求权限不阻塞下载」）：`hold()` 挂起直到 `release()`。
actor PrepareGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var entered = 0

    var isHolding: Bool { continuation != nil }

    func hold() async {
        entered += 1
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func release() {
        continuation?.resume()
        continuation = nil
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
