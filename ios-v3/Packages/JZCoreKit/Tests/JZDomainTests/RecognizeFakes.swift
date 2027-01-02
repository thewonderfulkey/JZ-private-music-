import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 公共构造 / 调用日志

enum RecognizeFixture {
    static func candidate(_ title: String, artists: [String] = ["周杰伦"], album: String = "",
                          duration: TimeInterval = 269, channel: RecognizeChannel = .kugou,
                          rank: Int = 0,
                          mark: RecognizeOriginalMark = .unknown) -> RecognizeCandidate {
        RecognizeCandidate(title: title, artists: artists, album: album, duration: duration,
                           channel: channel, rank: rank, originalMark: mark)
    }

    static func track(_ raw: String, _ title: String, artists: [String] = ["周杰伦"],
                      album: String = "叶惠美", duration: TimeInterval = 269,
                      platform: MusicPlatform = .qq) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw), title: title,
                       artists: artists, album: album, duration: duration,
                       coverURL: nil, platform: platform)
    }

    /// 交替 ±amplitude 的方波 PCM（8k 单声道 Int16；AC-RMS = amplitude）。
    static func pcm(seconds: Int = 12, fill: UInt8 = 0x11) -> Data {
        // fill 当幅度用：0x11 → 4369（≈0.133）、0x22 → 8738（≈0.267）、0x33 → 13005（≈0.397）。
        let amplitude = Int16(clamping: Int(fill) * 257)
        return pcm(seconds: seconds, amplitude: Double(amplitude) / 32768.0)
    }

    static func pcm(seconds: Int = 12, amplitude: Double) -> Data {
        let count = max(0, seconds * RecognizePolicies.sampleRate)
        let value = Int16(clamping: Int((min(max(amplitude, 0), 1) * 32767.0).rounded()))
        var samples = [Int16](repeating: 0, count: count)
        for index in 0..<count {
            samples[index] = index.isMultiple(of: 2) ? value : -value
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    /// 近静音底噪 + 指定时段突发（模拟 click/瞬态或短促有声）。
    static func pcm(seconds: Int = 12, base: Double = 0.0005,
                    burstAt: Double, burstSeconds: Double, burstAmplitude: Double = 0.4) -> Data {
        let rate = RecognizePolicies.sampleRate
        let count = max(0, seconds * rate)
        let baseValue = Int16(clamping: Int((max(base, 0) * 32767.0).rounded()))
        let burstValue = Int16(clamping: Int((min(max(burstAmplitude, 0), 1) * 32767.0).rounded()))
        let start = max(0, Int(burstAt * Double(rate)))
        let end = min(count, start + max(0, Int(burstSeconds * Double(rate))))
        var samples = [Int16](repeating: 0, count: count)
        for index in 0..<count {
            let value = (index >= start && index < end) ? burstValue : baseValue
            samples[index] = index.isMultiple(of: 2) ? value : -value
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    static func snapshot(seconds: Int = 12, peak: Float = 0.5, fill: UInt8 = 0x11) -> RecognizeCaptureSnapshot {
        RecognizeCaptureSnapshot(pcm: pcm(seconds: seconds, fill: fill), peak: peak)
    }

    static func snapshot(seconds: Int = 12, amplitude: Double) -> RecognizeCaptureSnapshot {
        RecognizeCaptureSnapshot(pcm: pcm(seconds: seconds, amplitude: amplitude), peak: Float(amplitude))
    }

    static func quietSnapshot(seconds: Int = 12) -> RecognizeCaptureSnapshot {
        RecognizeCaptureSnapshot(pcm: pcm(seconds: seconds, amplitude: 0.0005), peak: 0.0005)
    }

    /// 记录调用顺序（播放暂停 vs 采集启动等跨 fake 顺序断言）。
    static func logIndex(_ log: RecognizeCallLog, _ entry: String) -> Int? {
        log.all.firstIndex(of: entry)
    }
}

final class RecognizeCallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []

    func append(_ entry: String) {
        lock.lock()
        entries.append(entry)
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    func firstIndex(of entry: String) -> Int? { all.firstIndex(of: entry) }
}

// MARK: - 采集假件

actor FakeRecognizeCapture: RecognizeAudioCapturePort {
    private let log: RecognizeCallLog
    private let permissionGranted: Bool
    private let startFailure: AppFailure?
    private let earlySnapshot: RecognizeCaptureSnapshot
    private let finalSnapshot: RecognizeCaptureSnapshot

    private(set) var permissionRequests = 0
    private(set) var starts = 0
    private(set) var snapshots = 0
    private(set) var stops = 0
    private(set) var cancels = 0
    private(set) var levelsCalls = 0
    private(set) var sessionBegins = 0
    private(set) var sessionEnds = 0
    private let sessionFailure: AppFailure?

    init(log: RecognizeCallLog = RecognizeCallLog(),
         permissionGranted: Bool = true,
         startFailure: AppFailure? = nil,
         sessionFailure: AppFailure? = nil,
         earlySnapshot: RecognizeCaptureSnapshot = RecognizeFixture.snapshot(seconds: 2),
         finalSnapshot: RecognizeCaptureSnapshot = RecognizeFixture.snapshot(seconds: 12)) {
        self.log = log
        self.permissionGranted = permissionGranted
        self.startFailure = startFailure
        self.sessionFailure = sessionFailure
        self.earlySnapshot = earlySnapshot
        self.finalSnapshot = finalSnapshot
    }

    func beginSession() async throws(AppFailure) {
        sessionBegins += 1
        log.append("capture.beginSession")
        if let sessionFailure { throw sessionFailure }
    }

    func endSession() async {
        sessionEnds += 1
        log.append("capture.endSession")
    }

    func requestPermission() async -> Bool {
        permissionRequests += 1
        log.append("capture.requestPermission")
        return permissionGranted
    }

    func startCapture() async throws(AppFailure) {
        starts += 1
        log.append("capture.start")
        if let startFailure { throw startFailure }
    }

    func snapshot() async -> RecognizeCaptureSnapshot {
        snapshots += 1
        log.append("capture.snapshot")
        return earlySnapshot
    }

    func stopCapture() async -> RecognizeCaptureSnapshot {
        stops += 1
        log.append("capture.stop")
        return finalSnapshot
    }

    func cancelCapture() async {
        cancels += 1
        log.append("capture.cancel")
    }

    func levels() async -> AsyncStream<Float> {
        levelsCalls += 1
        return AsyncStream { continuation in
            continuation.yield(0.25)
            continuation.finish()
        }
    }
}

// MARK: - 通道假件

actor FakeRecognizeChannel: RecognizeChannelPort {
    nonisolated let channel: RecognizeChannel
    private var queue: [Result<[RecognizeCandidate], AppFailure>]
    private var defaultResult: Result<[RecognizeCandidate], AppFailure>
    private(set) var receivedPCMs: [Data] = []
    private(set) var deadlines: [Deadline] = []

    init(channel: RecognizeChannel,
         results: [Result<[RecognizeCandidate], AppFailure>] = [],
         defaultResult: Result<[RecognizeCandidate], AppFailure> = .success([])) {
        self.channel = channel
        self.queue = results
        self.defaultResult = defaultResult
    }

    func enqueue(_ result: Result<[RecognizeCandidate], AppFailure>) {
        queue.append(result)
    }

    func setDefault(_ result: Result<[RecognizeCandidate], AppFailure>) {
        defaultResult = result
    }

    var callCount: Int { receivedPCMs.count }

    func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure> {
        receivedPCMs.append(pcm)
        deadlines.append(deadline)
        if !queue.isEmpty { return queue.removeFirst() }
        return defaultResult
    }
}

// MARK: - 搜索假件（按 query 配响应；可 hold / 永不返回，测取消与预算）

actor FakeRecognizeSearch: SearchServing {
    private var responses: [String: [DisplayedTrack]] = [:]
    private var defaultSongs: [DisplayedTrack] = []
    private(set) var requests: [SearchRequest] = []

    init(responses: [String: [DisplayedTrack]] = [:], defaultSongs: [DisplayedTrack] = []) {
        self.responses = responses
        self.defaultSongs = defaultSongs
    }

    private var holdTexts: Set<String> = []
    private var holdWaiters: [CheckedContinuation<Void, Never>] = []
    private var neverReturnTexts: Set<String> = []
    private var neverWaiters: [CheckedContinuation<Void, Never>] = []
    private var arrivalWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func set(query: String, songs: [DisplayedTrack]) {
        responses[query] = songs
    }

    func setDefault(_ songs: [DisplayedTrack]) {
        defaultSongs = songs
    }

    func hold(_ text: String) {
        holdTexts.insert(text)
    }

    func neverReturn(_ text: String) {
        neverReturnTexts.insert(text)
    }

    func releaseAll() {
        holdTexts.removeAll()
        let waiters = holdWaiters
        holdWaiters = []
        for waiter in waiters { waiter.resume() }
        let never = neverWaiters
        neverWaiters = []
        for waiter in never { waiter.resume() }
    }

    func waitForRequests(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if requests.count >= count {
                continuation.resume()
            } else {
                arrivalWaiters.append((count: count, continuation: continuation))
            }
        }
    }

    func requestTexts() -> [String] { requests.map(\.text) }
    func requestLimits() -> [Int] { requests.map(\.limit) }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        requests.append(request)
        resumeArrivals()
        if neverReturnTexts.contains(request.text) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                neverWaiters.append(continuation)
            }
            return Self.outcome(request: request, songs: [])
        }
        if holdTexts.contains(request.text) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                holdWaiters.append(continuation)
            }
        }
        let songs = responses[request.text] ?? defaultSongs
        return Self.outcome(request: request, songs: songs)
    }

    func suggest(_ prefix: String) async -> [Suggestion] { [] }

    private func resumeArrivals() {
        let ready = arrivalWaiters.filter { requests.count >= $0.count }
        guard !ready.isEmpty else { return }
        arrivalWaiters.removeAll { requests.count >= $0.count }
        for waiter in ready { waiter.continuation.resume() }
    }

    private static func outcome(request: SearchRequest, songs: [DisplayedTrack]) -> SearchOutcome {
        SearchOutcome(request: request, songs: songs, platformStatus: [],
                      mergedCount: songs.count, dedupedCount: 0, hasMore: false, alternates: [:])
    }
}

// MARK: - 时钟假件

/// 瞬时推进（每跳立即返回；可取消）。
actor AutoRecognizeClock: RecognizeTicking {
    private(set) var ticks = 0

    func tick() async throws {
        ticks += 1
        try Task.checkCancellation()
    }
}

/// 手动闸门时钟：`tick()` 进入后挂起，测试检查 listening 状态并 cancel 后再放行。
actor GatedRecognizeClock: RecognizeTicking {
    private(set) var entered = 0
    private var tickWaiters: [CheckedContinuation<Void, Error>] = []
    private var arrivalWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func tick() async throws {
        entered += 1
        resumeArrivals()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            tickWaiters.append(continuation)
        }
        try Task.checkCancellation()
    }

    func waitUntilTicking(_ count: Int = 1) async {
        if entered >= count { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if entered >= count {
                continuation.resume()
            } else {
                arrivalWaiters.append((count: count, continuation: continuation))
            }
        }
    }

    func releaseAll() {
        let waiters = tickWaiters
        tickWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    private func resumeArrivals() {
        let ready = arrivalWaiters.filter { entered >= $0.count }
        guard !ready.isEmpty else { return }
        arrivalWaiters.removeAll { entered >= $0.count }
        for waiter in ready { waiter.continuation.resume() }
    }
}

// MARK: - T131：可手动步进时钟（测 45 秒后台重试窗口；不真实 sleep）

/// 手动步进时钟：每次 `tick()` 等到测试 `advance` 才返回；可取消（取消时抛 CancellationError 并释放等待）。
/// 默认每次 `advance(n)` 放行 n 个 tick；没等待者时先记账（与 Auto 时钟一致，测试不用抢时序）。
actor SteppingRecognizeClock: RecognizeTicking {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Error>
    }

    private var credits = 0
    private var waiters: [Waiter] = []
    private var entered = 0
    private var arrivalWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func tick() async throws {
        try Task.checkCancellation()
        entered += 1
        resumeArrivals()
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if credits > 0 {
                    credits -= 1
                    continuation.resume()
                } else {
                    waiters.append(Waiter(id: id, continuation: continuation))
                }
            }
        } onCancel: {
            Task { await self.cancelWaiter(id) }
        }
        try Task.checkCancellation()
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiters.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
    }

    /// 放行 n 个 tick（有等待者先唤醒，未用完的记账给后续 tick）。
    func advance(_ count: Int) {
        var remaining = count
        while remaining > 0, !waiters.isEmpty {
            let waiter = waiters.removeFirst()
            waiter.continuation.resume()
            remaining -= 1
        }
        credits += remaining
    }

    /// 等到第 count 个 tick 进入（用于确认新一轮已经开始等待节拍）。
    func waitUntilTicking(_ count: Int) async {
        if entered >= count { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if entered >= count {
                continuation.resume()
            } else {
                arrivalWaiters.append((count: count, continuation: continuation))
            }
        }
    }

    private func resumeArrivals() {
        let ready = arrivalWaiters.filter { entered >= $0.count }
        guard !ready.isEmpty else { return }
        arrivalWaiters.removeAll { entered >= $0.count }
        for waiter in ready { waiter.continuation.resume() }
    }
}

// MARK: - 播放 / 历史 / 状态采集假件

actor FakeRecognizePauser: RecognizePlaybackPausing {
    private let log: RecognizeCallLog
    private(set) var pauses = 0

    init(log: RecognizeCallLog = RecognizeCallLog()) {
        self.log = log
    }

    func pauseForRecognition() async {
        pauses += 1
        log.append("playback.pause")
    }
}

actor FakePlaybackControl: PlaybackControlling {
    private var state: PlaybackState
    private(set) var sent: [PlaybackEvent] = []

    init(phase: PlaybackPhase = .playing) {
        var value = PlaybackState.idle()
        value.phase = phase
        self.state = value
    }

    func snapshot() async -> PlaybackState { state }

    func send(_ event: PlaybackEvent) async {
        sent.append(event)
        if event == .command(.pause) { state.phase = .paused }
    }

    func updates() async -> AsyncStream<PlaybackState> {
        AsyncStream { continuation in continuation.finish() }
    }
}

actor FakeRecognizeHistory: RecognizeHistoryRecording {
    private var entries: [DisplayedTrack] = []
    private(set) var recorded: [DisplayedTrack] = []
    private(set) var clearCalls = 0

    func seed(_ tracks: [DisplayedTrack]) {
        entries = tracks
    }

    func recordRecognized(_ track: DisplayedTrack) async {
        recorded.append(track)
        entries = LibraryRules.insertingRecognized(entries, track: track)
    }

    func recognizeHistory() async -> [DisplayedTrack] { entries }

    func clearRecognizeHistory() async {
        clearCalls += 1
        entries.removeAll()
    }
}

// MARK: - 构造 harness（engine + 全部 fake；调用顺序共享 log）

struct RecognizeHarness {
    let log: RecognizeCallLog
    let capture: FakeRecognizeCapture
    let kugou: FakeRecognizeChannel
    let netease: FakeRecognizeChannel
    let search: FakeRecognizeSearch
    let history: FakeRecognizeHistory
    let pauser: FakeRecognizePauser
    let diagnostics: FakeDiagnostics
    let clock: any RecognizeTicking
    let engine: RecognizeEngine
}

enum RecognizeHarnessFactory {
    static func make(permissionGranted: Bool = true,
                     startFailure: AppFailure? = nil,
                     sessionFailure: AppFailure? = nil,
                     earlySnapshot: RecognizeCaptureSnapshot? = nil,
                     finalSnapshot: RecognizeCaptureSnapshot? = nil,
                     kugouResults: [Result<[RecognizeCandidate], AppFailure>] = [],
                     kugouDefault: Result<[RecognizeCandidate], AppFailure> = .success([]),
                     neteaseResults: [Result<[RecognizeCandidate], AppFailure>] = [],
                     neteaseDefault: Result<[RecognizeCandidate], AppFailure> = .success([]),
                     searchResponses: [String: [DisplayedTrack]] = [:],
                     searchDefault: [DisplayedTrack] = [],
                     clockOverride: (any RecognizeTicking)? = nil,
                     resolveBudget: Duration = .seconds(2)) -> RecognizeHarness {
        let log = RecognizeCallLog()
        let capture = FakeRecognizeCapture(
            log: log,
            permissionGranted: permissionGranted,
            startFailure: startFailure,
            sessionFailure: sessionFailure,
            earlySnapshot: earlySnapshot ?? RecognizeFixture.snapshot(seconds: 2),
            finalSnapshot: finalSnapshot ?? RecognizeFixture.snapshot(seconds: 12))
        let kugou = FakeRecognizeChannel(channel: .kugou, results: kugouResults,
                                         defaultResult: kugouDefault)
        let netease = FakeRecognizeChannel(channel: .netease, results: neteaseResults,
                                           defaultResult: neteaseDefault)
        let search = FakeRecognizeSearch(responses: searchResponses, defaultSongs: searchDefault)
        let history = FakeRecognizeHistory()
        let pauser = FakeRecognizePauser(log: log)
        let diagnostics = FakeDiagnostics()
        let clock: any RecognizeTicking = clockOverride ?? AutoRecognizeClock()
        let engine = RecognizeEngine(capture: capture, kugou: kugou, netease: netease,
                                     search: search, history: history, clock: clock,
                                     playback: pauser, diagnostics: diagnostics,
                                     resolveBudget: resolveBudget)
        return RecognizeHarness(log: log, capture: capture, kugou: kugou, netease: netease,
                                search: search, history: history, pauser: pauser,
                                diagnostics: diagnostics, clock: clock, engine: engine)
    }

    /// 订阅 `updates()`（先收到当前状态）并在终态（result/noMatch/failed）停止收集。
    static func collectStates(_ engine: RecognizeEngine) async -> AsyncStream<RecognizeState> {
        await engine.updates()
    }

    static func isTerminal(_ state: RecognizeState) -> Bool {
        switch state {
        case .result, .noMatch, .failed: return true
        case .idle, .listening, .resolving: return false
        }
    }
}
