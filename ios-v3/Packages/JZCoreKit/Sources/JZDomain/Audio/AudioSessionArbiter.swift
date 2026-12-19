import Foundation
import JZCore

/// 三 owner 音频会话仲裁（FR-PLAY-014 / FR-SLEEP-006 / FR-REC-002；架构 §5.12；D3）。
///
/// 唯一裁判：任意时刻最多一个 owner（music / sleep / recognize）。不用 `isSleeping` 之类跨模块标志。
/// - `acquire` 切 owner 顺序固定：先置新 owner → 清旧锁屏 → 旧 owner yielder 恰好一次 →
///   新 owner 为 `.music`/`.sleep` 时才 `session.activateForPlayback()`（`.recognize` 由采集会话自己激活）。
///   切换途中绝不 `deactivate`（旧 2.4.111：不能刚点火就拔油管）；被抢占的 music/sleep 只停声/保留状态，
///   不自行 release。
/// - `release(owner)` 只在 owner 匹配时生效（否则记 `audio.owner:stale-release:<owner>` 并 no-op）：
///   owner=nil → 清锁屏 → `session.deactivate()`。旧 owner 迟到释放不会撤掉新 owner 的会话/锁屏。
/// - 锁屏/远程命令经 `nowPlayingPort(for:)` 的 owner 作用域视图路由（见 `AudioSessionArbiter+NowPlaying.swift`）。
public actor AudioSessionArbiter: AudioSessionPort, RecognitionCaptureSessionPort,
                                 AudioOwnerArbitrating, AudioOwnerRouting {
    private let session: any AudioSessionPort
    private let capture: any RecognitionCaptureSessionPort
    private let nowPlaying: any NowPlayingPort
    private let diagnostics: any DiagnosticsPort

    /// 当前唯一 owner；nil = 空闲（无任何引擎持有会话）。
    private var owner: AudioOwner?
    /// 每个 owner 的让位回调（后注册替换同 owner 旧回调，避免重复接线导致 yielder 多调）。
    private var yielders: [AudioOwner: @Sendable () async -> Void] = [:]

    // MARK: 锁屏命令路由状态（唯一底层订阅 + 按当前 owner 分发）

    private struct CommandSubscriber {
        let owner: AudioOwner
        let continuation: AsyncStream<NowPlayingCommand>.Continuation
    }

    private var commandSubscribers: [UUID: CommandSubscriber] = [:]
    private var commandPump: Task<Void, Never>?
    private var commandPumpReady = false
    private var commandPumpWaiters: [CheckedContinuation<Void, Never>] = []

    public init(session: any AudioSessionPort,
                capture: any RecognitionCaptureSessionPort,
                nowPlaying: any NowPlayingPort,
                diagnostics: any DiagnosticsPort) {
        self.session = session
        self.capture = capture
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
    }

    // MARK: - AudioOwnerArbitrating

    public func acquire(_ newOwner: AudioOwner) async {
        let previous = owner
        note("audio.owner:acquire:\(newOwner.rawValue)")
        if previous == newOwner {
            // 同 owner 幂等：不重复清锁屏、不调 yielder；music/sleep 重新激活会话（暂停后点播放等路径）。
            if Self.activatesPlaybackSession(newOwner) {
                await session.activateForPlayback()
            }
            return
        }
        owner = newOwner
        if let previous {
            // 置新 owner 之后才清旧锁屏/调旧 yielder：旧 owner 迟到写入与重入收尾都会看到新 owner。
            await nowPlaying.clear()
            guard owner == newOwner else { return }
            note("audio.owner:yield:\(previous.rawValue)->\(newOwner.rawValue)")
            if let yielder = yielders[previous] {
                await yielder()
            }
        }
        // 让位途中若又被别的 owner 抢走：newOwner 已被替换，不替它激活会话。
        guard owner == newOwner else { return }
        if Self.activatesPlaybackSession(newOwner) {
            await session.activateForPlayback()
        }
    }

    public func release(_ releasingOwner: AudioOwner) async {
        guard owner == releasingOwner else {
            note("audio.owner:stale-release:\(releasingOwner.rawValue)", level: .warning)
            return
        }
        owner = nil
        note("audio.owner:release:\(releasingOwner.rawValue)")
        await nowPlaying.clear()
        // 清锁屏期间若有新 owner 抢到：会话归新 owner，不能把它撤掉。
        guard owner == nil else { return }
        await session.deactivate()
        note("audio.session:deactivate")
    }

    public func currentOwner() async -> AudioOwner? { owner }

    public func registerYielder(_ owner: AudioOwner,
                                 _ handler: @escaping @Sendable () async -> Void) async {
        yielders[owner] = handler
    }

    // MARK: - AudioSessionPort（音乐侧；PlaybackEngine 的 session 注入本 actor）

    /// `activateForPlayback()` = `acquire(.music)`（`.load` 与 `.play` effect 都会调）。
    public func activateForPlayback() async { await acquire(.music) }

    /// `deactivate()` = `release(.music)`：仅当当前 owner 是 music 时生效，否则 stale no-op。
    public func deactivate() async { await release(.music) }

    /// 透传平台（识曲用）；不改变 owner。
    public func allowMixing(_ allowed: Bool) async {
        await session.allowMixing(allowed)
    }

    /// 车机/蓝牙路由观察（r2）：透传混音激活，不改变 owner/锁屏。
    /// App 启动时调用，保证重开后停在暂停记忆也能收到 `.newDeviceAvailable`；
    /// 真正起播时 `activateForPlayback()` 会把会话重新配成独占（不保留混音）。
    public func activateForRouteObservation() async {
        await session.activateForRouteObservation()
    }

    // MARK: - RecognitionCaptureSessionPort（识曲采集；RecognizeAudioCaptureLive 的 session 注入本 actor）

    /// acquire(.recognize) 后启动采集会话；启动失败则 release(.recognize)（清锁屏 + deactivate）并原样 rethrow。
    public func beginRecognitionCapture() async throws(AppFailure) {
        await acquire(.recognize)
        // 切 owner 途中若被别的 owner 抢走（如用户同时点了播放）：不再开采集会话，按取消失败返回；
        // 采集层 catch 里的 endRecognitionCapture 会因 owner 不匹配而安全 no-op。
        guard owner == .recognize else { throw AppFailure.cancelled }
        do {
            try await capture.beginRecognitionCapture()
        } catch {
            // 若 owner 已被抢，release(.recognize) 自动变 stale no-op，不会误撤新 owner。
            await release(.recognize)
            throw error
        }
    }

    /// `owner == .recognize`：capture.end + release(.recognize)（清锁屏 + deactivate）；
    /// `owner == nil`：只 capture.end（不重复撤会话/清屏）；
    /// `owner` 为 music/sleep：不碰 capture/session（音乐/助眠已抢回会话，采集收尾不得把会话配置盖回去）。
    public func endRecognitionCapture() async {
        switch owner {
        case .recognize:
            await capture.endRecognitionCapture()
            await release(.recognize)
        case nil:
            await capture.endRecognitionCapture()
        case .music, .sleep:
            return
        }
    }

    // MARK: - 锁屏写入 / 清除与命令路由（ScopedNowPlayingPort 的内部入口；见 +NowPlaying.swift）

    func forwardNowPlayingUpdate(_ item: NowPlayingItem, from source: AudioOwner) async {
        // 旧 owner 迟到写入（含切换途中）：owner 已不是它 → 丢弃，不覆盖新 owner。
        guard owner == source else { return }
        await nowPlaying.update(item)
    }

    func forwardNowPlayingClear(from source: AudioOwner) async {
        guard owner == source else { return }
        await nowPlaying.clear()
    }

    /// 每个 scoped 端口拿到一条过滤流；底层 `commands()` 只订阅一次（唯一泵），按当前 owner 分发。
    func commands(for subscriberOwner: AudioOwner) async -> AsyncStream<NowPlayingCommand> {
        let id = UUID()
        let stream = AsyncStream<NowPlayingCommand> { continuation in
            commandSubscribers[id] = CommandSubscriber(owner: subscriberOwner,
                                                       continuation: continuation)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeCommandSubscriber(id) }
            }
        }
        await ensureCommandPump()
        return stream
    }

    private func ensureCommandPump() async {
        if commandPumpReady { return }
        if commandPump == nil {
            commandPump = Task { [weak self] in
                guard let self else { return }
                let underlying = await self.nowPlaying.commands()
                await self.markCommandPumpReady()
                for await command in underlying {
                    await self.dispatchCommand(command)
                }
            }
        }
        // 等底层命令流订阅建立后再把 scoped 流交给调用方：返回后紧接着发出的命令不会丢。
        await withCheckedContinuation { continuation in
            commandPumpWaiters.append(continuation)
        }
    }

    private func markCommandPumpReady() {
        commandPumpReady = true
        let waiters = commandPumpWaiters
        commandPumpWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    private func removeCommandSubscriber(_ id: UUID) {
        commandSubscribers[id] = nil
    }

    private func dispatchCommand(_ command: NowPlayingCommand) {
        guard let current = owner else { return }
        guard Self.allows(command, for: current) else { return }
        for subscriber in commandSubscribers.values where subscriber.owner == current {
            subscriber.continuation.yield(command)
        }
    }

    /// 命令白名单：music 全收；sleep 只收 play/pause/toggle（忽略 next/prev/seek）；recognize 不消费锁屏命令。
    static func allows(_ command: NowPlayingCommand, for owner: AudioOwner) -> Bool {
        switch owner {
        case .music:
            return true
        case .sleep:
            switch command {
            case .play, .pause, .toggle: return true
            case .next, .previous, .seek: return false
            }
        case .recognize:
            return false
        }
    }

    // MARK: - 辅助

    /// music/sleep 用播放会话激活；recognize 由采集会话（`capture.beginRecognitionCapture`）负责。
    private static func activatesPlaybackSession(_ owner: AudioOwner) -> Bool {
        owner == .music || owner == .sleep
    }

    private func note(_ event: String, level: DiagnosticLevel = .info) {
        diagnostics.record(event, level: level)
    }
}
