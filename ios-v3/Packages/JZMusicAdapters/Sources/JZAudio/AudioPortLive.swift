import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

enum AudioEnginePolicy {
    /// CMTime 时间刻度（毫秒级定位基准，非业务阈值）
    static let playerTimeScale: CMTimeScale = 600 // gate-g01-ok
}

/// AVPlayer 唯一入口：装载 + 一次性定位走同一条路径（FR-PLAY-013），系统回调只转成事件。
public final class AudioPortLive: AudioPlayerPort, @unchecked Sendable {
    private let broadcaster: EventBroadcaster<AudioPlayerEvent>
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private let sessionObserver: AudioSessionObserver

    private enum Backend {
        case none
        case avPlayer
        case localLossless
    }

    private var backend: Backend = .none
    private var losslessPlayer: LocalLosslessAudioPlayer?
    private var player: AVPlayer?
    private var item: AVPlayerItem?
    private var itemObservations: [NSKeyValueObservation] = []
    private var itemNotifications: [NSObjectProtocol] = []
    private var timeObserver: Any?
    private var durationValue: TimeInterval = 0
    private var loadToken = UUID()
    private var ready = false
    private var readyFailure: AppFailure?
    private var readyEmitted = false
    private var failureEmitted = false
    private var readyWaiters: [UUID: CheckedContinuation<Result<Void, AppFailure>, Never>] = [:]
    private var readyTimeoutTasks: [UUID: Task<Void, Never>] = [:]

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        let broadcaster = EventBroadcaster<AudioPlayerEvent>()
        self.broadcaster = broadcaster
        self.diagnostics = diagnostics
        self.sessionObserver = AudioSessionObserver(events: broadcaster)
    }

    deinit {
        detachPlayback()
    }

    // MARK: - AudioPlayerPort

    public func load(_ url: URL, at position: TimeInterval) async throws(AppFailure) {
        guard url.scheme != nil else { throw AppFailure.decodeFailed }
        detachPlayback(failingWaitersWith: .cancelled)
        if LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(url: url) {
            loadLocalLossless(url: url, at: position)
            return
        }

        let newItem = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: newItem)
        let token = UUID()
        lock.withLock {
            loadToken = token
            backend = .avPlayer
            player = newPlayer
            item = newItem
            ready = false
            readyFailure = nil
            readyEmitted = false
            failureEmitted = false
            durationValue = 0
        }

        let observations = makeObservations(for: newItem)
        let notifications = makeNotifications(for: newItem)
        let observer = installTimeObserver(on: newPlayer)
        lock.withLock {
            itemObservations = observations
            itemNotifications = notifications
            timeObserver = observer
        }

        let readiness = await waitForReadiness()
        switch readiness {
        case .success:
            if position > 0 {
                await applyInitialPosition(position, on: newPlayer, item: newItem)
            }
            let terminalFailure = lock.withLock { readyFailure }
            if let terminalFailure {
                emitFailure(ifToken: token, failure: terminalFailure)
                detachPlayback(ifToken: token)
            } else {
                completeReady(ifToken: token)
            }
        case .failure(.cancelled):
            detachPlayback(ifToken: token)
        case .failure(let failure):
            emitFailure(ifToken: token, failure: failure)
            detachPlayback(ifToken: token)
        }
    }

    public func play() async {
        let (player, local) = lock.withLock { (self.player, self.losslessPlayer) }
        if let local {
            local.play()
            return
        }
        player?.play()
    }

    public func pause() async {
        let (player, local) = lock.withLock { (self.player, self.losslessPlayer) }
        if let local {
            local.pause()
            return
        }
        player?.pause()
    }

    public func stop() async {
        detachPlayback()
    }

    public func seek(to position: TimeInterval) async -> TimeInterval {
        let (player, local) = lock.withLock { (self.player, self.losslessPlayer) }
        if let local {
            return local.seek(to: position)
        }
        guard let player else { return position }
        var current = CMTimeGetSeconds(player.currentTime())
        for _ in 0...PlaybackPolicies.seekRetryLimit {
            await seek(player, to: position, exactly: false)
            current = CMTimeGetSeconds(player.currentTime())
            if current.isFinite, abs(current - position) <= PlaybackPolicies.seekToleranceSeconds {
                return current
            }
        }
        diagnostics?.record("audio.seek-imprecise", level: .warning)
        return current.isFinite ? current : position
    }

    public func duration() async -> TimeInterval {
        lock.withLock { durationValue }
    }

    public func events() async -> AsyncStream<AudioPlayerEvent> {
        broadcaster.stream()
    }

    // MARK: - 系统回调

    private func makeObservations(for observed: AVPlayerItem) -> [NSKeyValueObservation] {
        let status = observed.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            self?.handleStatus(item)
        }
        let duration = observed.observe(\.duration, options: [.new, .initial]) { [weak self] item, _ in
            self?.handleDuration(item)
        }
        return [status, duration]
    }

    private func makeNotifications(for observed: AVPlayerItem) -> [NSObjectProtocol] {
        let center = NotificationCenter.default
        let ended = center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                       object: observed, queue: nil) { [weak self] note in
            guard let item = note.object as? AVPlayerItem else { return }
            self?.handleEnded(item)
        }
        let failed = center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification,
                                        object: observed, queue: nil) { [weak self] note in
            guard let item = note.object as? AVPlayerItem else { return }
            self?.handleFailedToPlayToEnd(item)
        }
        return [ended, failed]
    }

    private func installTimeObserver(on player: AVPlayer) -> Any {
        player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: PlaybackPolicies.tickIntervalSeconds,
                                preferredTimescale: AudioEnginePolicy.playerTimeScale),
            queue: nil
        ) { [weak self] _ in
            self?.emitTick()
        }
    }

    private func handleStatus(_ observed: AVPlayerItem) {
        lock.lock()
        guard item === observed else {
            lock.unlock()
            return
        }
        let status = observed.status
        let seconds = CMTimeGetSeconds(observed.duration)
        if seconds.isFinite, seconds > 0 {
            durationValue = seconds
        }
        var waiters: [CheckedContinuation<Result<Void, AppFailure>, Never>] = []
        var timeoutTasks: [Task<Void, Never>] = []
        var failureEvent: AppFailure?
        switch status {
        case .readyToPlay:
            if !ready {
                ready = true
                waiters = Array(readyWaiters.values)
                timeoutTasks = Array(readyTimeoutTasks.values)
                readyWaiters = [:]
                readyTimeoutTasks = [:]
            }
        case .failed:
            readyFailure = .decodeFailed
            waiters = Array(readyWaiters.values)
            timeoutTasks = Array(readyTimeoutTasks.values)
            readyWaiters = [:]
            readyTimeoutTasks = [:]
            if readyEmitted, !failureEmitted {
                failureEmitted = true
                failureEvent = .decodeFailed
            }
        default:
            break
        }
        if let failureEvent {
            broadcaster.emit(.failed(failureEvent))
        }
        lock.unlock()

        for task in timeoutTasks { task.cancel() }
        switch status {
        case .readyToPlay:
            for waiter in waiters { waiter.resume(returning: .success(())) }
        case .failed:
            diagnostics?.record("audio.item-failed", level: .error)
            for waiter in waiters { waiter.resume(returning: .failure(.decodeFailed)) }
        default:
            break
        }
    }

    private func handleDuration(_ observed: AVPlayerItem) {
        let seconds = CMTimeGetSeconds(observed.duration)
        guard seconds.isFinite, seconds > 0 else { return }
        lock.lock()
        guard item === observed else {
            lock.unlock()
            return
        }
        durationValue = seconds
        lock.unlock()
    }

    private func handleEnded(_ observed: AVPlayerItem) {
        lock.lock()
        guard item === observed else {
            lock.unlock()
            return
        }
        broadcaster.emit(.ended)
        lock.unlock()
    }

    private func handleFailedToPlayToEnd(_ observed: AVPlayerItem) {
        lock.lock()
        guard item === observed, readyEmitted, !failureEmitted else {
            lock.unlock()
            return
        }
        failureEmitted = true
        broadcaster.emit(.failed(.decodeFailed))
        lock.unlock()
        diagnostics?.record("audio.failed-to-play-to-end", level: .error)
    }

    private func emitTick() {
        lock.lock()
        guard let player = self.player, let item = self.item else {
            lock.unlock()
            return
        }
        let position = CMTimeGetSeconds(player.currentTime())
        let itemDuration = CMTimeGetSeconds(item.duration)
        var currentDuration = durationValue
        if itemDuration.isFinite, itemDuration > 0 {
            currentDuration = itemDuration
        }
        guard position.isFinite, position >= 0, currentDuration >= 0 else {
            lock.unlock()
            return
        }
        broadcaster.emit(.tick(position: position, duration: currentDuration))
        lock.unlock()
    }

    // MARK: - 拆卸

    private func detachPlayback(ifToken token: UUID? = nil, failingWaitersWith failure: AppFailure = .cancelled) {
        lock.lock()
        if let token, loadToken != token {
            lock.unlock()
            return
        }
        let currentPlayer = player
        let localPlayer = losslessPlayer
        let observations = itemObservations
        let notifications = itemNotifications
        let observer = timeObserver
        let waiters = readyWaiters
        let timeoutTasks = readyTimeoutTasks
        backend = .none
        losslessPlayer = nil
        player = nil
        item = nil
        itemObservations = []
        itemNotifications = []
        timeObserver = nil
        readyWaiters = [:]
        readyTimeoutTasks = [:]
        ready = false
        readyFailure = nil
        readyEmitted = false
        failureEmitted = false
        durationValue = 0
        loadToken = UUID()
        lock.unlock()

        for observation in observations { observation.invalidate() }
        let center = NotificationCenter.default
        for notification in notifications { center.removeObserver(notification) }
        if let observer, let currentPlayer {
            currentPlayer.removeTimeObserver(observer)
        }
        for task in timeoutTasks.values { task.cancel() }
        currentPlayer?.pause()
        localPlayer?.detach()
        for waiter in waiters.values { waiter.resume(returning: .failure(failure)) }
    }
}

private extension AudioPortLive {
    // MARK: - 装载与就绪（AVPlayer 分支）

    func waitForReadiness() async -> Result<Void, AppFailure> {
        await withCheckedContinuation { (continuation: CheckedContinuation<Result<Void, AppFailure>, Never>) in
            let id = UUID()
            lock.lock()
            if let failure = readyFailure {
                lock.unlock()
                continuation.resume(returning: .failure(failure))
                return
            }
            if ready {
                lock.unlock()
                continuation.resume(returning: .success(()))
                return
            }
            readyWaiters[id] = continuation
            lock.unlock()

            let timeout = Task { [weak self] in
                do {
                    try await Task.sleep(for: TimeBudget.firstAudio)
                } catch {
                    return
                }
                self?.timeoutReadiness(id)
            }
            lock.lock()
            if readyWaiters[id] != nil {
                readyTimeoutTasks[id] = timeout
            } else {
                timeout.cancel()
            }
            lock.unlock()
        }
    }

    func timeoutReadiness(_ id: UUID) {
        lock.lock()
        let waiter = readyWaiters.removeValue(forKey: id)
        readyTimeoutTasks[id] = nil
        lock.unlock()
        waiter?.resume(returning: .failure(.timeout))
    }

    func completeReady(ifToken token: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard loadToken == token, ready, readyFailure == nil, !readyEmitted else { return }
        readyEmitted = true
        broadcaster.emit(.ready(duration: durationValue))
    }

    func emitFailure(ifToken token: UUID, failure: AppFailure) {
        lock.lock()
        defer { lock.unlock() }
        guard loadToken == token, !failureEmitted else { return }
        failureEmitted = true
        broadcaster.emit(.failed(failure))
    }

    func applyInitialPosition(_ position: TimeInterval, on player: AVPlayer, item: AVPlayerItem) async {
        for _ in 0...PlaybackPolicies.seekRetryLimit {
            await seek(player, to: position, exactly: true)
            let stillCurrent = lock.withLock {
                self.player === player && self.item === item
            }
            guard stillCurrent else { return }
            let current = CMTimeGetSeconds(player.currentTime())
            if current.isFinite, abs(current - position) <= PlaybackPolicies.seekToleranceSeconds {
                return
            }
        }
        diagnostics?.record("audio.initial-seek-imprecise", level: .warning)
    }

    func seek(_ player: AVPlayer, to position: TimeInterval, exactly: Bool) async {
        let time = CMTime(seconds: position, preferredTimescale: AudioEnginePolicy.playerTimeScale)
        let tolerance = exactly
            ? CMTime.zero
            : CMTime(seconds: PlaybackPolicies.seekToleranceSeconds,
                     preferredTimescale: AudioEnginePolicy.playerTimeScale)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance) { _ in
                continuation.resume()
            }
        }
    }

    /// 本地 FLAC：装载走 AVAudioFile 采样帧后端，事件仍从本类型的同一个 broadcaster 出。
    func loadLocalLossless(url: URL, at position: TimeInterval) {
        let token = UUID()
        lock.withLock {
            loadToken = token
            backend = .localLossless
            ready = false
            readyFailure = nil
            readyEmitted = false
            failureEmitted = false
            durationValue = 0
        }
        do {
            let local = try LocalLosslessAudioPlayer(
                url: url, startAt: position, diagnostics: diagnostics,
                onEvent: { [weak self] event in
                    self?.handleLocalEvent(event, token: token)
                })
            let accepted = lock.withLock { () -> Bool in
                guard loadToken == token else { return false }
                losslessPlayer = local
                durationValue = local.durationSeconds
                ready = true
                return true
            }
            if accepted {
                completeReady(ifToken: token)
            } else {
                local.detach()
            }
        } catch {
            emitFailure(ifToken: token, failure: .decodeFailed)
            detachPlayback(ifToken: token)
        }
    }

    func handleLocalEvent(_ event: AudioPlayerEvent, token: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard loadToken == token, backend == .localLossless else { return }
        switch event {
        case .tick(let position, let duration):
            broadcaster.emit(.tick(position: position, duration: duration))
        case .ended:
            broadcaster.emit(.ended)
        case .failed(let failure):
            guard !failureEmitted else { return }
            failureEmitted = true
            broadcaster.emit(.failed(failure))
        default:
            break
        }
    }
}

#endif
