import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 内存文件 / 诊断 / 时钟 / 调度

/// 内存文件桩（不触真实 Documents；键 = 路径，值 = 字节）。
actor SleepMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func has(_ path: String) -> Bool { storage[path] != nil }
    func keys() -> [String] { Array(storage.keys) }
}

/// 写入必失败的 FileStore（验证组合保存失败向上 throw、不崩、不冒充成功）。
actor SleepWriteFailingFiles: FileStore {
    func read(at path: String) async throws(AppFailure) -> Data { throw AppFailure.fileMissing }
    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) { throw AppFailure.diskFull }
    func remove(at path: String) async throws(AppFailure) { throw AppFailure.fileMissing }
}

final class FakeSleepDiagnostics: DiagnosticsPort, @unchecked Sendable {
    struct Event: Equatable {
        let message: String
        let level: DiagnosticLevel
    }

    private let lock = NSLock()
    private var storage: [Event] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(Event(message: event, level: level))
    }

    var events: [Event] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var messages: [String] { events.map(\.message) }

    func contains(_ prefix: String) -> Bool {
        messages.contains { $0.hasPrefix(prefix) }
    }

    func containsExact(_ message: String) -> Bool {
        messages.contains(message)
    }

    func count(prefix: String) -> Int {
        messages.filter { $0.hasPrefix(prefix) }.count
    }
}

/// 可控时钟（测试用；不读真实时间）。直接 `advance`/`set` 只改时间不触发调度（模拟后台挂起）。
final class TestSleepClock: @unchecked Sendable {
    static let baseNow = Date(timeIntervalSince1970: 1_800_000_000)

    private let lock = NSLock()
    private var value: Date

    init(_ start: Date = TestSleepClock.baseNow) { self.value = start }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        value = value.addingTimeInterval(interval)
        lock.unlock()
    }

    func set(_ date: Date) {
        lock.lock()
        value = date
        lock.unlock()
    }
}

/// 可手动推进的 `SleepScheduling`：`advance(by:)` 把时钟推进到目标，并按到期顺序触发一次性定时与节拍
/// （节拍逐拍触发，保证层包络 15 拍走完、淡出 30s 走完）；零真实等待。
final class ManualSleepScheduler: SleepScheduling, @unchecked Sendable {
    private struct OneShot {
        let id: Int
        let due: Date
        let handler: @Sendable () async -> Void
        var cancelled = false
    }

    private struct Ticker {
        let id: Int
        let interval: TimeInterval
        var nextFire: Date
        let handler: @Sendable () async -> Void
        var cancelled = false
    }

    private let lock = NSLock()
    private let clock: TestSleepClock
    private var nextID = 0

    /// 同步临界区（`NSLock` 在 async 上下文不可直接 lock/unlock；测试里用同步封装包一层）。
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
    private var oneShots: [OneShot] = []
    private var tickers: [Ticker] = []
    private var scheduleHistory: [TimeInterval] = []
    private var tickerHistory: [TimeInterval] = []
    private var timerFireCount = 0
    private var tickerFireCount = 0

    init(clock: TestSleepClock) { self.clock = clock }

    /// 已提交的一次性定时时长（含被替换/取消的，按提交顺序）。
    var scheduledDelays: [TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return scheduleHistory
    }

    /// 已提交的节拍间隔（按提交顺序）。
    var tickerIntervals: [TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return tickerHistory
    }

    var pendingTimerCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return oneShots.filter { !$0.cancelled }.count
    }

    var activeTickerCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return tickers.filter { !$0.cancelled }.count
    }

    var firedTimerCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return timerFireCount
    }

    var firedTickerCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return tickerFireCount
    }

    func schedule(after duration: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let delay = duration.timeInterval
        lock.lock()
        let id = nextID
        nextID += 1
        let due = clock.now().addingTimeInterval(delay)
        oneShots.append(OneShot(id: id, due: due, handler: handler))
        scheduleHistory.append(delay)
        lock.unlock()
        return ManualSleepTask { [weak self] in self?.cancelOneShot(id) }
    }

    func startTicker(interval: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let step = interval.timeInterval
        lock.lock()
        let id = nextID
        nextID += 1
        let nextFire = clock.now().addingTimeInterval(step)
        tickers.append(Ticker(id: id, interval: step, nextFire: nextFire, handler: handler))
        tickerHistory.append(step)
        lock.unlock()
        return ManualSleepTask { [weak self] in self?.cancelTicker(id) }
    }

    private func cancelOneShot(_ id: Int) {
        lock.lock()
        if let index = oneShots.firstIndex(where: { $0.id == id }) {
            oneShots[index].cancelled = true
        }
        lock.unlock()
    }

    private func cancelTicker(_ id: Int) {
        lock.lock()
        if let index = tickers.firstIndex(where: { $0.id == id }) {
            tickers[index].cancelled = true
        }
        lock.unlock()
    }

    private func earliestDueLocked() -> Date? {
        var earliest: Date?
        for shot in oneShots where !shot.cancelled {
            if let current = earliest {
                if shot.due < current { earliest = shot.due }
            } else {
                earliest = shot.due
            }
        }
        for ticker in tickers where !ticker.cancelled {
            if let current = earliest {
                if ticker.nextFire < current { earliest = ticker.nextFire }
            } else {
                earliest = ticker.nextFire
            }
        }
        return earliest
    }

    private func takeDueOneShotLocked(now: Date) -> (@Sendable () async -> Void)? {
        guard let index = oneShots.firstIndex(where: { !$0.cancelled && $0.due <= now }) else { return nil }
        let handler = oneShots[index].handler
        oneShots.remove(at: index)
        timerFireCount += 1
        return handler
    }

    private func takeDueTickerLocked(now: Date) -> (@Sendable () async -> Void)? {
        guard let index = tickers.firstIndex(where: { !$0.cancelled && $0.nextFire <= now }) else { return nil }
        let handler = tickers[index].handler
        // 正常逐拍推进时 now == nextFire；若时钟被直接拨快，不补发积压，直接对齐到下一拍。
        tickers[index].nextFire = now.addingTimeInterval(tickers[index].interval)
        tickerFireCount += 1
        return handler
    }

    /// 推进时钟并触发到期事件，直到目标时刻（含目标时刻到期的事件）。
    func advance(by interval: TimeInterval) async {
        let target = clock.now().addingTimeInterval(interval)
        var steps = 0
        while steps < 200_000 {
            steps += 1
            let now = clock.now()
            let nextDue = locked { earliestDueLocked() }
            if let nextDue, nextDue > now, nextDue <= target {
                clock.set(nextDue)
                continue
            }
            let shot = locked { takeDueOneShotLocked(now: clock.now()) }
            if let shot {
                await shot()
                continue
            }
            let ticker = locked { takeDueTickerLocked(now: clock.now()) }
            if let ticker {
                await ticker()
                continue
            }
            if now >= target { break }
            if let nextDue, nextDue <= target {
                clock.set(nextDue)
            } else {
                clock.set(target)
            }
        }
    }
}

final class ManualSleepTask: SleepScheduledTask, @unchecked Sendable {
    private let onCancel: @Sendable () -> Void

    init(_ onCancel: @escaping @Sendable () -> Void) { self.onCancel = onCancel }

    func cancel() { onCancel() }
}

// MARK: - 混音假件

enum SleepMixerCall: Equatable, Sendable {
    case load(SleepSoundID)
    case play(SleepSoundID, Float)
    case setVolume(SleepSoundID, Float)
    case stop(SleepSoundID)
    case stopAll
    case pauseAll
    case resumeAll
}

/// 混音端口假件：记录调用顺序/音量；可注入 load/play/resume 失败与 load 闸门（验证准备中取消）。
/// 语义对齐 `SleepMixerLive`：`play` 要求已 load；`stop` 卸下层；`stopAll` 停声但保留已装载层；`pauseAll` 保留队列。
actor FakeSleepMixer: SleepMixerPort {
    private(set) var loaded: Set<SleepSoundID> = []
    private(set) var playing: Set<SleepSoundID> = []
    private(set) var paused = false
    private(set) var volumes: [SleepSoundID: Float] = [:]
    private(set) var calls: [SleepMixerCall] = []
    private(set) var loadOrder: [SleepSoundID] = []
    private(set) var playOrder: [SleepSoundID] = []
    private(set) var playVolumes: [Float] = []
    private(set) var playVolumesByID: [SleepSoundID: [Float]] = [:]
    private(set) var stopOrder: [SleepSoundID] = []
    private(set) var volumeHistory: [SleepSoundID: [Float]] = [:]
    private(set) var loadURLs: [SleepSoundID: URL] = [:]
    private(set) var stopAllCount = 0
    private(set) var pauseAllCount = 0
    private(set) var resumeAllCount = 0

    private var loadFailures: [SleepSoundID: AppFailure] = [:]
    private var playFailures: [SleepSoundID: AppFailure] = [:]
    private var resumeFailure: AppFailure?
    private var gatedLoads: Set<SleepSoundID> = []
    private var preOpenedGates: Set<SleepSoundID> = []
    private var reachedGates: Set<SleepSoundID> = []
    private var gateContinuations: [SleepSoundID: CheckedContinuation<Void, Never>] = [:]
    private var gatedPlays: Set<SleepSoundID> = []
    private var preOpenedPlayGates: Set<SleepSoundID> = []
    private var reachedPlayGates: Set<SleepSoundID> = []
    private var playGateContinuations: [SleepSoundID: CheckedContinuation<Void, Never>] = [:]
    private var eventContinuation: AsyncStream<SleepMixerEvent>.Continuation?

    // MARK: 配置（测试脚本）

    func setLoadFailure(_ id: SleepSoundID, _ failure: AppFailure) { loadFailures[id] = failure }
    func clearLoadFailure(_ id: SleepSoundID) { loadFailures.removeValue(forKey: id) }
    func setPlayFailure(_ id: SleepSoundID, _ failure: AppFailure) { playFailures[id] = failure }
    func clearPlayFailure(_ id: SleepSoundID) { playFailures.removeValue(forKey: id) }
    func setResumeFailure(_ failure: AppFailure?) { resumeFailure = failure }

    /// 下一次 load 卡在闸门上；测试在 `isGateReached` 后做其它操作，再 `openGate`。
    func gateNextLoad(_ id: SleepSoundID) {
        gatedLoads.insert(id)
        preOpenedGates.remove(id)
        reachedGates.remove(id)
    }

    func isGateReached(_ id: SleepSoundID) -> Bool { reachedGates.contains(id) }

    func openGate(_ id: SleepSoundID) {
        if let continuation = gateContinuations.removeValue(forKey: id) {
            continuation.resume()
        } else {
            preOpenedGates.insert(id)
        }
    }

    /// 下一次 play 卡在闸门上（测试「起播 await 期间用户关层/让位」的取消路径）。
    func gateNextPlay(_ id: SleepSoundID) {
        gatedPlays.insert(id)
        preOpenedPlayGates.remove(id)
        reachedPlayGates.remove(id)
    }

    func isPlayGateReached(_ id: SleepSoundID) -> Bool { reachedPlayGates.contains(id) }

    func openPlayGate(_ id: SleepSoundID) {
        if let continuation = playGateContinuations.removeValue(forKey: id) {
            continuation.resume()
        } else {
            preOpenedPlayGates.insert(id)
        }
    }

    // MARK: SleepMixerPort

    func events() async -> AsyncStream<SleepMixerEvent> {
        AsyncStream { continuation in
            self.eventContinuation = continuation
        }
    }

    func emit(_ event: SleepMixerEvent) {
        eventContinuation?.yield(event)
    }

    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {
        calls.append(.load(sound.id))
        loadOrder.append(sound.id)
        if gatedLoads.remove(sound.id) != nil {
            if preOpenedGates.remove(sound.id) == nil {
                reachedGates.insert(sound.id)
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    gateContinuations[sound.id] = continuation
                }
            }
        }
        if let failure = loadFailures[sound.id] { throw failure }
        loaded.insert(sound.id)
        loadURLs[sound.id] = url
    }

    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {
        calls.append(.play(id, volume))
        playOrder.append(id)
        playVolumes.append(volume)
        playVolumesByID[id, default: []].append(volume)
        if gatedPlays.remove(id) != nil {
            if preOpenedPlayGates.remove(id) == nil {
                reachedPlayGates.insert(id)
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    playGateContinuations[id] = continuation
                }
            }
        }
        if let failure = playFailures[id] { throw failure }
        guard loaded.contains(id) else { throw AppFailure.unknown("fake-mixer-not-loaded") }
        playing.insert(id)
        paused = false
        volumes[id] = volume
    }

    func setVolume(_ id: SleepSoundID, volume: Float) async {
        calls.append(.setVolume(id, volume))
        guard loaded.contains(id) else { return }
        volumes[id] = volume
        volumeHistory[id, default: []].append(volume)
    }

    func stop(_ id: SleepSoundID) async {
        calls.append(.stop(id))
        stopOrder.append(id)
        loaded.remove(id)
        playing.remove(id)
        volumes.removeValue(forKey: id)
    }

    func stopAll() async {
        calls.append(.stopAll)
        stopAllCount += 1
        playing.removeAll()
        paused = false
    }

    func pauseAll() async {
        calls.append(.pauseAll)
        pauseAllCount += 1
        paused = true
    }

    func resumeAll() async throws(AppFailure) {
        calls.append(.resumeAll)
        resumeAllCount += 1
        if let resumeFailure { throw resumeFailure }
        paused = false
        playing = loaded
    }

    // MARK: 观测辅助

    func volume(of id: SleepSoundID) -> Float? { volumes[id] }
    func lastPlayVolume(of id: SleepSoundID) -> Float? { playVolumesByID[id]?.last }
    func playCount(of id: SleepSoundID) -> Int { playOrder.filter { $0 == id }.count }
    func loadCount(of id: SleepSoundID) -> Int { loadOrder.filter { $0 == id }.count }
    func isPlaying(_ id: SleepSoundID) -> Bool { playing.contains(id) }
    func isLoaded(_ id: SleepSoundID) -> Bool { loaded.contains(id) }
}

// MARK: - 资产假件

/// 资产存储假件：可配 downloaded/cached/offline/单条与整类下载失败；emit 变更流用于验 asset changes → 快照。
actor FakeSleepAssets: SleepAssetStoring {
    private(set) var statusValue: SleepAssetStatus
    private(set) var offline = false
    private var downloadedSet: Set<SleepSoundID>
    private var cachedSet: Set<SleepSoundID>
    private var downloadBytes: Int64
    private var cacheBytes: Int64
    private var playableFailures: [SleepSoundID: AppFailure] = [:]
    private var prefetchFailures: [SleepSoundID: AppFailure] = [:]
    private var downloadFailures: [SleepSoundID: AppFailure] = [:]
    private(set) var playableCalls: [SleepSoundID] = []
    private(set) var prefetchCalls: [[SleepSoundID]] = []
    private(set) var downloadCalls: [SleepSoundID] = []
    private(set) var downloadCategoryCalls: [SleepCategoryID] = []
    private(set) var removeDownloadCalls: [SleepSoundID] = []
    private(set) var removeAllDownloadsCalls = 0
    private(set) var clearCacheCalls = 0
    private(set) var refreshCalls = 0
    private var changeContinuation: AsyncStream<SleepAssetStatus>.Continuation?
    private var gatedPlayables: Set<SleepSoundID> = []
    private var preOpenedPlayableGates: Set<SleepSoundID> = []
    private var reachedPlayableGates: Set<SleepSoundID> = []
    private var playableGateContinuations: [SleepSoundID: CheckedContinuation<Void, Never>] = [:]
    private let oneMediaFileSize: Int64 = 1_048_576

    init(downloaded: Set<SleepSoundID> = [], cached: Set<SleepSoundID> = [],
         downloadBytes: Int64 = 0, cacheBytes: Int64 = 0) {
        self.downloadedSet = downloaded
        self.cachedSet = cached
        self.downloadBytes = downloadBytes
        self.cacheBytes = cacheBytes
        self.statusValue = SleepAssetStatus(downloaded: downloaded, downloading: [],
                                            downloadBytes: downloadBytes, cacheBytes: cacheBytes)
    }

    // MARK: 配置

    func setOffline(_ value: Bool) { offline = value }
    func failPlayable(_ id: SleepSoundID, _ failure: AppFailure) { playableFailures[id] = failure }
    func clearPlayableFailures() { playableFailures.removeAll() }
    func failPrefetch(_ id: SleepSoundID, _ failure: AppFailure) { prefetchFailures[id] = failure }
    func clearPrefetchFailures() { prefetchFailures.removeAll() }
    func failDownload(_ id: SleepSoundID, _ failure: AppFailure) { downloadFailures[id] = failure }
    func clearDownloadFailures() { downloadFailures.removeAll() }
    func emitStatus(_ status: SleepAssetStatus) {
        statusValue = status
        changeContinuation?.yield(status)
    }

    /// 下一次 playableFile 卡在闸门上（测试「取流 await 期间用户关层/让位」的取消路径）。
    func gateNextPlayable(_ id: SleepSoundID) {
        gatedPlayables.insert(id)
        preOpenedPlayableGates.remove(id)
        reachedPlayableGates.remove(id)
    }

    func isPlayableGateReached(_ id: SleepSoundID) -> Bool { reachedPlayableGates.contains(id) }

    func openPlayableGate(_ id: SleepSoundID) {
        if let continuation = playableGateContinuations.removeValue(forKey: id) {
            continuation.resume()
        } else {
            preOpenedPlayableGates.insert(id)
        }
    }

    private func rebuild() {
        statusValue = SleepAssetStatus(downloaded: downloadedSet, downloading: [],
                                       downloadBytes: downloadBytes, cacheBytes: cacheBytes)
        changeContinuation?.yield(statusValue)
    }

    // MARK: SleepAssetStoring

    func status() async -> SleepAssetStatus { statusValue }

    func refresh() async -> SleepAssetStatus {
        refreshCalls += 1
        changeContinuation?.yield(statusValue)
        return statusValue
    }

    func changes() async -> AsyncStream<SleepAssetStatus> {
        let current = statusValue
        return AsyncStream { continuation in
            self.changeContinuation = continuation
            continuation.yield(current)
        }
    }

    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        playableCalls.append(sound.id)
        if gatedPlayables.remove(sound.id) != nil {
            if preOpenedPlayableGates.remove(sound.id) == nil {
                reachedPlayableGates.insert(sound.id)
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    playableGateContinuations[sound.id] = continuation
                }
            }
        }
        if let failure = playableFailures[sound.id] { throw failure }
        if offline && !downloadedSet.contains(sound.id) && !cachedSet.contains(sound.id) {
            throw AppFailure.offline
        }
        return URL(fileURLWithPath: "/fake/sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }

    func prefetch(_ sounds: [SleepSound]) async -> [SleepSoundID: AppFailure] {
        prefetchCalls.append(sounds.map(\.id))
        var failures: [SleepSoundID: AppFailure] = [:]
        for sound in sounds {
            if let failure = prefetchFailures[sound.id] { failures[sound.id] = failure }
        }
        return failures
    }

    func download(_ sound: SleepSound) async -> Result<Void, AppFailure> {
        downloadCalls.append(sound.id)
        if let failure = downloadFailures[sound.id] { return .failure(failure) }
        if !downloadedSet.contains(sound.id) {
            downloadedSet.insert(sound.id)
            downloadBytes += oneMediaFileSize
            rebuild()
        }
        return .success(())
    }

    func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] {
        downloadCategoryCalls.append(category)
        var failures: [SleepSoundID: AppFailure] = [:]
        var changed = false
        for sound in SleepCatalog.sounds(in: category) {
            if downloadedSet.contains(sound.id) { continue }
            downloadCalls.append(sound.id)
            if let failure = downloadFailures[sound.id] {
                failures[sound.id] = failure
                continue
            }
            downloadedSet.insert(sound.id)
            downloadBytes += oneMediaFileSize
            changed = true
        }
        if changed { rebuild() }
        return failures
    }

    func removeDownload(_ id: SleepSoundID) async {
        removeDownloadCalls.append(id)
        guard downloadedSet.remove(id) != nil else { return }
        downloadBytes = max(0, downloadBytes - oneMediaFileSize)
        rebuild()
    }

    func removeAllDownloads() async {
        removeAllDownloadsCalls += 1
        downloadedSet.removeAll()
        downloadBytes = 0
        rebuild()
    }

    func clearCache() async {
        clearCacheCalls += 1
        cachedSet.removeAll()
        cacheBytes = 0
        rebuild()
    }
}

// MARK: - 组合存储假件

actor FakeSleepPresets: SleepPresetStoring {
    private(set) var stored: [SleepPreset]
    private(set) var loadCalls = 0
    private(set) var saveCalls: [[SleepPreset]] = []
    private var saveFailure: AppFailure?

    init(_ presets: [SleepPreset] = []) { self.stored = presets }

    func setSaveFailure(_ failure: AppFailure?) { saveFailure = failure }
    func seed(_ presets: [SleepPreset]) { stored = presets }

    func load() async -> [SleepPreset] {
        loadCalls += 1
        return stored
    }

    func save(_ presets: [SleepPreset]) async throws(AppFailure) {
        saveCalls.append(presets)
        if let saveFailure { throw saveFailure }
        stored = presets
    }
}

// MARK: - owner 仲裁假件

/// 记录 acquire/release/yield；注册的 yielder 在 owner 被抢占时恰好调用一次（与真实 arbiter 同序：先切 owner 再调旧 yielder）。
actor FakeSleepArbiter: AudioOwnerArbitrating {
    private(set) var owner: AudioOwner?
    private(set) var acquireCalls: [AudioOwner] = []
    private(set) var releaseCalls: [AudioOwner] = []
    private(set) var staleReleaseCalls: [AudioOwner] = []
    private(set) var eventLog: [String] = []
    private(set) var yieldCounts: [AudioOwner: Int] = [:]
    private var yielders: [AudioOwner: @Sendable () async -> Void] = [:]
    private var acquireGateActive = false
    private var acquireGateReached = false
    private var acquireGateWaiter: CheckedContinuation<Void, Never>?

    /// 测试辅助：下一次 acquire 卡在闸门上（验 turnOn 在 acquire await 期间的取消/重入）。
    func holdNextAcquire() {
        acquireGateActive = true
        acquireGateReached = false
        acquireGateWaiter = nil
    }

    func isAcquireGateReached() -> Bool { acquireGateReached }

    func releaseAcquireGate() {
        acquireGateActive = false
        let waiter = acquireGateWaiter
        acquireGateWaiter = nil
        waiter?.resume()
    }

    func acquire(_ newOwner: AudioOwner) async {
        acquireCalls.append(newOwner)
        eventLog.append("acquire:\(newOwner.rawValue)")
        if acquireGateActive {
            acquireGateActive = false
            acquireGateReached = true
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                acquireGateWaiter = continuation
            }
        }
        let previous = owner
        if previous == newOwner { return }
        owner = newOwner
        if let previous {
            eventLog.append("yield:\(previous.rawValue)->\(newOwner.rawValue)")
            yieldCounts[previous, default: 0] += 1
            if let yielder = yielders[previous] {
                await yielder()
            }
        }
    }

    func release(_ releasingOwner: AudioOwner) async {
        releaseCalls.append(releasingOwner)
        guard owner == releasingOwner else {
            staleReleaseCalls.append(releasingOwner)
            eventLog.append("stale-release:\(releasingOwner.rawValue)")
            return
        }
        owner = nil
        eventLog.append("release:\(releasingOwner.rawValue)")
    }

    func currentOwner() async -> AudioOwner? { owner }

    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async {
        yielders[owner] = handler
    }

    /// 测试辅助：直接设置 owner（不触发 yielder，用于模拟「外部已持 owner」的起点）。
    func setOwner(_ newOwner: AudioOwner?) { owner = newOwner }

    var yieldTotal: Int { yieldCounts.values.reduce(0, +) }
}

// MARK: - 锁屏假件

actor FakeSleepNowPlaying: NowPlayingPort {
    private(set) var updates: [NowPlayingItem] = []
    private(set) var clearCount = 0
    private(set) var eventLog: [String] = []
    private(set) var subscribed = false
    private var commandContinuation: AsyncStream<NowPlayingCommand>.Continuation?

    func update(_ item: NowPlayingItem) async {
        updates.append(item)
        eventLog.append(item.isPlaying ? "update:playing" : "update:paused")
    }

    func clear() async {
        clearCount += 1
        eventLog.append("clear")
    }

    func commands() async -> AsyncStream<NowPlayingCommand> {
        AsyncStream { continuation in
            self.commandContinuation = continuation
            self.subscribed = true
        }
    }

    func send(_ command: NowPlayingCommand) {
        commandContinuation?.yield(command)
    }

    var lastUpdate: NowPlayingItem? { updates.last }
}

// MARK: - 测试装配

/// 一个助眠引擎 + 全部假端口（可控时钟/调度、内存文件；不联网、不触真实 Documents、零真实等待）。
final class SleepTestRig: @unchecked Sendable {
    let files: SleepMemoryFiles
    let diagnostics: FakeSleepDiagnostics
    let clock: TestSleepClock
    let mixer: FakeSleepMixer
    let assets: FakeSleepAssets
    let presets: FakeSleepPresets
    let scheduler: ManualSleepScheduler
    let arbiter: FakeSleepArbiter
    let nowPlaying: FakeSleepNowPlaying
    let engine: SleepEngine

    init(customPresets: [SleepPreset] = [],
         downloaded: Set<SleepSoundID> = [],
         cached: Set<SleepSoundID> = [],
         now: Date = TestSleepClock.baseNow,
         registerYielder: Bool = true) async {
        let clock = TestSleepClock(now)
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let mixer = FakeSleepMixer()
        let assets = FakeSleepAssets(downloaded: downloaded, cached: cached)
        let presets = FakeSleepPresets(customPresets)
        let scheduler = ManualSleepScheduler(clock: clock)
        let arbiter = FakeSleepArbiter()
        let nowPlaying = FakeSleepNowPlaying()
        let engine = SleepEngine(mixer: mixer,
                                 assets: assets,
                                 presets: presets,
                                 scheduler: scheduler,
                                 arbiter: arbiter,
                                 nowPlaying: nowPlaying,
                                 diagnostics: diagnostics,
                                 clock: { clock.now() })
        if registerYielder {
            await arbiter.registerYielder(.sleep) { [weak engine] in
                await engine?.yieldToMusic()
            }
        }
        self.files = files
        self.diagnostics = diagnostics
        self.clock = clock
        self.mixer = mixer
        self.assets = assets
        self.presets = presets
        self.scheduler = scheduler
        self.arbiter = arbiter
        self.nowPlaying = nowPlaying
        self.engine = engine
    }

    /// 启动（幂等）：读预置 + 刷新资产 + 订阅事件。
    func start() async {
        await engine.start()
    }

    func snapshot() async -> SleepSnapshot {
        await engine.snapshot()
    }

    /// 时间前进并触发定时/节拍（真实调度语义）。
    func advance(_ interval: TimeInterval) async {
        await scheduler.advance(by: interval)
    }

    /// 仅推进时钟不触发调度（模拟后台挂起后回前台 `reconcile`）。
    func jumpClock(_ interval: TimeInterval) {
        clock.advance(by: interval)
    }

    /// 轮询等待异步事件（流订阅/命令消费）落地。
    func waitUntil(timeoutMs: Int = 3_000,
                   _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return true }
            await Task.yield()
            do {
                try await Task.sleep(for: .milliseconds(2))
            } catch {
                return false
            }
        }
        return await condition()
    }

    /// 给异步流任务一点调度时间（验证「不该发生的事」没发生）。
    func settle(_ milliseconds: Int = 60) async {
        do {
            try await Task.sleep(for: .milliseconds(milliseconds))
        } catch {
            return
        }
    }

    func snapshotLayers() async -> [SleepLayerState] {
        await engine.snapshot().layers
    }

    func currentPhase() async -> SleepPhase {
        await engine.snapshot().phase
    }
}

// MARK: - 夹具

enum SleepFixtures {
    static let soundNames = Dictionary(uniqueKeysWithValues: SleepCatalog.all.map { ($0.id, $0.name) })

    static func customPreset(_ id: String, name: String, mix: [SleepMixItem]) -> SleepPreset {
        SleepPreset(id: SleepPresetID(id), name: name,
                    caption: SleepPresetRules.caption(mix: mix, soundNames: soundNames),
                    mix: mix, isCustom: true)
    }

    static func mix(_ items: [(String, Float)]) -> [SleepMixItem] {
        items.map { SleepMixItem(soundID: SleepSoundID($0.0), volume: $0.1) }
    }

    static func expect(_ actual: Float, _ expected: Float, accuracy: Float = 0.002,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual, expected, accuracy: accuracy, file: file, line: line)
    }
}
