import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 资产线测试假件（sleep-assets 所有；不依赖/不修改 SleepFakes.swift）

func sleepAssetSound(_ id: String) -> SleepSound {
    guard let sound = SleepCatalog.find(SleepSoundID(id)) else {
        preconditionFailure("SleepCatalog 缺少环境音：\(id)")
    }
    return sound
}

/// 合法 mp3 头（`ID3` 魔数 → `StreamVerifier.sniffContainer == .mp3`），总长 `bytes`。
func sleepAssetMP3Data(bytes: Int) -> Data {
    let header: [UInt8] = [0x49, 0x44, 0x33, 0x04, 0x00, 0x00]
    let head = Data(header.prefix(max(0, min(bytes, header.count))))
    guard bytes > header.count else { return head }
    return head + Data(repeating: 0x55, count: bytes - header.count)
}

/// 合法 wav 头（`RIFF....WAVE` 魔数 → `StreamVerifier.sniffContainer == .wav`），总长 `bytes`。
func sleepAssetWAVData(bytes: Int) -> Data {
    let header: [UInt8] = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00,
                           0x57, 0x41, 0x56, 0x45]
    let head = Data(header.prefix(max(0, min(bytes, header.count))))
    guard bytes > header.count else { return head }
    return head + Data(repeating: 0x11, count: bytes - header.count)
}

func sleepAssetKey(_ area: SleepAssetArea, _ name: String) -> String {
    "\(area.rawValue)/\(name)"
}

// MARK: - 文件端口假件（内存双层目录；可控 mtime / 失败）

actor FakeSleepAssetFilePort: SleepAssetFilePort {
    struct Entry: Equatable, Sendable {
        var data: Data
        var modifiedAt: Date
    }

    private var storage: [SleepAssetArea: [String: Entry]] = [.cache: [:], .downloads: [:]]
    private var clock: Date
    private let tick: TimeInterval = 1

    private(set) var ensureCalls = 0
    private(set) var listCalls = 0
    private(set) var writeCalls: [String] = []
    private(set) var touchCalls: [String] = []
    private(set) var removeCalls: [String] = []
    private(set) var removeAllCalls: [SleepAssetArea] = []
    private(set) var existsCalls: [String] = []
    private(set) var urlCalls: [String] = []

    private var ensureFailure: AppFailure?
    private var writeFailure: AppFailure?
    private var writeFailuresByName: [String: AppFailure] = [:]

    init(start: Date = Date(timeIntervalSince1970: 1_000_000)) {
        self.clock = start
    }

    // MARK: 控制

    func setEnsureFailure(_ failure: AppFailure?) { ensureFailure = failure }
    func setWriteFailure(_ failure: AppFailure?) { writeFailure = failure }
    func setWriteFailure(_ failure: AppFailure?, area: SleepAssetArea, name: String) {
        writeFailuresByName[sleepAssetKey(area, name)] = failure
    }
    func setClock(_ date: Date) { clock = date }
    func advanceClock(by seconds: TimeInterval) { clock = clock.addingTimeInterval(seconds) }

    private func nextStamp() -> Date {
        let current = clock
        clock = clock.addingTimeInterval(tick)
        return current
    }

    // MARK: 预置 / 检查（测试用；不属于端口）

    func seed(_ area: SleepAssetArea, name: String, data: Data, modifiedAt: Date? = nil) {
        storage[area, default: [:]][name] = Entry(data: data, modifiedAt: modifiedAt ?? nextStamp())
    }

    func seedBytes(_ area: SleepAssetArea, name: String, bytes: Int, modifiedAt: Date? = nil) {
        seed(area, name: name, data: Data(repeating: 0x41, count: bytes), modifiedAt: modifiedAt)
    }

    func data(_ area: SleepAssetArea, name: String) -> Data? {
        storage[area]?[name]?.data
    }

    func modifiedAt(_ area: SleepAssetArea, name: String) -> Date? {
        storage[area]?[name]?.modifiedAt
    }

    func names(_ area: SleepAssetArea) -> [String] {
        (storage[area] ?? [:]).keys.sorted()
    }

    func totalBytes(_ area: SleepAssetArea) -> Int64 {
        (storage[area] ?? [:]).values.reduce(0) { $0 + Int64($1.data.count) }
    }

    // MARK: SleepAssetFilePort

    func ensureDirectories() async throws(AppFailure) {
        ensureCalls += 1
        if let ensureFailure { throw ensureFailure }
    }

    func list(_ area: SleepAssetArea) async -> [SleepAssetFile] {
        listCalls += 1
        return (storage[area] ?? [:]).map {
            SleepAssetFile(name: $0.key, bytes: Int64($0.value.data.count), modifiedAt: $0.value.modifiedAt)
        }.sorted { $0.name < $1.name }
    }

    func exists(_ area: SleepAssetArea, name: String) async -> Bool {
        existsCalls.append(sleepAssetKey(area, name))
        return storage[area]?[name] != nil
    }

    func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure) {
        let key = sleepAssetKey(area, name)
        writeCalls.append(key)
        if let failure = writeFailuresByName[key] { throw failure }
        if let writeFailure { throw writeFailure }
        storage[area, default: [:]][name] = Entry(data: data, modifiedAt: nextStamp())
    }

    func touch(_ area: SleepAssetArea, name: String) async {
        touchCalls.append(sleepAssetKey(area, name))
        guard storage[area]?[name] != nil else { return }
        storage[area]?[name]?.modifiedAt = nextStamp()
    }

    func remove(_ area: SleepAssetArea, name: String) async {
        removeCalls.append(sleepAssetKey(area, name))
        storage[area]?[name] = nil
    }

    func removeAll(_ area: SleepAssetArea) async {
        removeAllCalls.append(area)
        storage[area] = [:]
    }

    func url(_ area: SleepAssetArea, name: String) async -> URL? {
        urlCalls.append(sleepAssetKey(area, name))
        guard storage[area]?[name] != nil else { return nil }
        return URL(fileURLWithPath: "/fake-sleep-assets/\(area.rawValue)/\(name)")
    }
}

// MARK: - HTTP 传输假件（可控响应 / 失败 / 延迟 / 闸门 / 请求事件流）

actor FakeSleepAssetTransport: HTTPTransport {
    private var responses: [String: HTTPResponse] = [:]
    private var failures: [String: AppFailure] = [:]
    private var defaultFailure: AppFailure?
    private var delay: Duration?
    private var heldURLs: Set<String> = []
    private var held: [CheckedContinuation<Void, Never>] = []
    private var eventContinuation: AsyncStream<HTTPRequest>.Continuation?
    private var pendingRequests: [HTTPRequest] = []

    private(set) var requests: [HTTPRequest] = []
    /// 每次 `send` 收到的 `deadline.remaining`（秒；用于断言 `TimeBudget.sleepAsset`）。
    private(set) var remainingBudgets: [TimeInterval] = []

    // MARK: 配置

    func setResponse(_ url: String, status: Int = 200, headers: [String: String] = [:], body: Data) {
        responses[url] = HTTPResponse(status: status, headers: headers, body: body)
    }

    func setFailure(_ url: String, _ failure: AppFailure) {
        failures[url] = failure
    }

    func setDefaultFailure(_ failure: AppFailure?) {
        defaultFailure = failure
    }

    func setDelay(_ delay: Duration?) {
        self.delay = delay
    }

    /// 只闸住指定 URL 的请求（其余请求照常返回），用于并发/跳过下载中用例。
    func hold(_ url: String) {
        heldURLs.insert(url)
    }

    func releaseHeld() {
        heldURLs.removeAll()
        let waiters = held
        held.removeAll()
        for waiter in waiters { waiter.resume() }
    }

    // MARK: 请求事件流（让并发用例确定性地等到"请求已发出"）

    func requestEvents() -> AsyncStream<HTTPRequest> {
        let (stream, continuation) = AsyncStream<HTTPRequest>.makeStream()
        eventContinuation = continuation
        for request in pendingRequests { continuation.yield(request) }
        pendingRequests.removeAll()
        return stream
    }

    private func record(_ request: HTTPRequest, before deadline: Deadline) {
        requests.append(request)
        remainingBudgets.append(deadline.remaining.timeInterval)
        if let eventContinuation {
            eventContinuation.yield(request)
        } else {
            pendingRequests.append(request)
        }
    }

    // MARK: HTTPTransport

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        record(request, before: deadline)
        let key = request.url.absoluteString
        if heldURLs.contains(key) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                held.append(continuation)
            }
        }
        if let delay {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                throw AppFailure.cancelled
            }
        }
        if let failure = failures[key] { throw failure }
        if let failure = defaultFailure { throw failure }
        guard let response = responses[key] else { throw AppFailure.noSource }
        return response
    }
}

// MARK: - 网络状态假件

actor FakeSleepAssetNetwork: NetworkStatusPort {
    private var offline: Bool
    private(set) var checks = 0

    init(offline: Bool = false) {
        self.offline = offline
    }

    func setOffline(_ value: Bool) { offline = value }

    func isOffline() async -> Bool {
        checks += 1
        return offline
    }
}

// MARK: - 音源假件（URL 只来自 source；可配置抛错）

struct FakeSleepAssetSource: SleepSourceAdapting {
    static let defaultBase = "https://sleep-assets.test"

    let base: String
    let failures: [SleepSoundID: AppFailure]

    init(base: String = FakeSleepAssetSource.defaultBase,
         failures: [SleepSoundID: AppFailure] = [:]) {
        self.base = base
        self.failures = failures
    }

    func url(for sound: SleepSound) throws(AppFailure) -> URL {
        if let failure = failures[sound.id] { throw failure }
        guard let url = URL(string: "\(base)\(sound.path)") else {
            throw AppFailure.unknown("sleep-url")
        }
        return url
    }

    func urlString(for sound: SleepSound) -> String {
        "\(base)\(sound.path)"
    }
}

// MARK: - 诊断记录假件

final class SleepAssetDiagnosticsRecorder: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(event: String, level: DiagnosticLevel)] = []

    var recorded: [String] {
        lock.lock(); defer { lock.unlock() }
        return entries.map(\.event)
    }

    var recordedLevels: [(event: String, level: DiagnosticLevel)] {
        lock.lock(); defer { lock.unlock() }
        return entries
    }

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock(); defer { lock.unlock() }
        entries.append((event, level))
    }

    func contains(_ event: String) -> Bool {
        recorded.contains(event)
    }

    func containing(_ fragment: String) -> [String] {
        recorded.filter { $0.contains(fragment) }
    }
}

// MARK: - 组合夹具（fake file/transport/network/source + 诊断 + 真 Store）

struct SleepAssetHarness {
    let files: FakeSleepAssetFilePort
    let transport: FakeSleepAssetTransport
    let network: FakeSleepAssetNetwork
    let source: FakeSleepAssetSource
    let diagnostics: SleepAssetDiagnosticsRecorder
    let store: SleepAssetStore

    init(cacheLimit: Int64 = SleepPolicies.cacheMaxBytes,
         maxAssetBytes: Int64 = SleepPolicies.maxAssetBytes,
         source: FakeSleepAssetSource = FakeSleepAssetSource(),
         offline: Bool = false,
         files: FakeSleepAssetFilePort = FakeSleepAssetFilePort(),
         transport: FakeSleepAssetTransport = FakeSleepAssetTransport(),
         diagnostics: SleepAssetDiagnosticsRecorder = SleepAssetDiagnosticsRecorder()) {
        let network = FakeSleepAssetNetwork(offline: offline)
        self.files = files
        self.transport = transport
        self.network = network
        self.source = source
        self.diagnostics = diagnostics
        self.store = SleepAssetStore(
            files: files,
            transport: transport,
            network: network,
            source: source,
            diagnostics: diagnostics,
            cacheLimit: cacheLimit,
            maxAssetBytes: maxAssetBytes
        )
    }

    /// 远程 URL（与 source 生成结果一致）。
    func remoteURL(_ sound: SleepSound) -> String {
        source.urlString(for: sound)
    }

    /// 预置一条成功音频响应（默认 mp3，`audio/mpeg`）。
    func respondMP3(_ sound: SleepSound, bytes: Int = 32, status: Int = 200,
                    headers: [String: String]? = nil) async {
        await transport.setResponse(
            remoteURL(sound), status: status,
            headers: headers ?? ["Content-Type": "audio/mpeg"],
            body: sleepAssetMP3Data(bytes: bytes)
        )
    }

    /// 预置一条成功 wav 响应（`audio/wav`）。
    func respondWAV(_ sound: SleepSound, bytes: Int = 32, status: Int = 200,
                    headers: [String: String]? = nil) async {
        await transport.setResponse(
            remoteURL(sound), status: status,
            headers: headers ?? ["Content-Type": "audio/wav"],
            body: sleepAssetWAVData(bytes: bytes)
        )
    }
}
