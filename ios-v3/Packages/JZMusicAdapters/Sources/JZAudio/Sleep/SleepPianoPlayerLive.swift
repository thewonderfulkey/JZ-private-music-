import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// T80 助眠钢琴播放器（JZAudio 实现）：单个 `AVPlayer` 播放一首、播完不循环、发结束/失败事件。
///
/// 边界（`SleepPianoPlayerPort` 契约）：
/// - 只做「装载一首 URL / 播放 / 暂停 / 恢复 / 音量 / 停止 / 结束与失败事件」；
/// - 不配置音频会话、不写 Now Playing（会话由 `AudioSessionLive`/`AudioSessionArbiter` 唯一负责，
///   锁屏由 `NowPlayingCenter` 唯一写；音量/淡出/定时由 `SleepEngine` 算好最终 `volume` 下发）；
/// - 非循环：播完交给引擎决定下一首/停层；`actionAtItemEnd = .pause` 不自动重播；
/// - URL 可为在线流（带 `ResolvedAudio.headers`）或播放缓存本地文件；取流/验真/缓存由唯一 `StreamEngine` 负责；
/// - 不使用定时器/不 sleep；结束/失败只来自 AVPlayer 通知与 item 状态。
@MainActor
public final class SleepPianoPlayerLive: SleepPianoPlayerPort, @unchecked Sendable {
    private let broadcaster = EventBroadcaster<SleepPianoPlayerEvent>()
    private let diagnostics: (any DiagnosticsPort)?
    private var player: AVPlayer?
    private var itemEndObserver: NSObjectProtocol?
    private var itemFailureObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var token = 0

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    // MARK: - SleepPianoPlayerPort（nonisolated 薄入口 → 主线程）

    nonisolated public func play(url: URL, headers: [String: String],
                                 volume: Float) async throws(AppFailure) {
        try await playOnMain(url: url, headers: headers, volume: volume)
    }

    nonisolated public func setVolume(_ volume: Float) async {
        await setVolumeOnMain(volume)
    }

    nonisolated public func pause() async {
        await pauseOnMain()
    }

    nonisolated public func resume() async throws(AppFailure) {
        try await resumeOnMain()
    }

    nonisolated public func stop() async {
        await stopOnMain()
    }

    nonisolated public func events() async -> AsyncStream<SleepPianoPlayerEvent> {
        broadcaster.stream()
    }

    // MARK: - 主线程实现

    private func playOnMain(url: URL, headers: [String: String], volume: Float) throws(AppFailure) {
        stopOnMain()
        var options: [String: Any]?
        if !headers.isEmpty {
            options = ["AVURLAssetHTTPHeaderFieldsKey": headers]
        }
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        player.volume = Self.clamp(volume)
        token &+= 1
        let currentToken = token

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emit(.itemEnded, token: currentToken)
            }
        }
        itemFailureObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emit(.itemFailed, token: currentToken)
            }
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            if observed.status == .failed {
                Task { @MainActor [weak self] in
                    self?.emit(.itemFailed, token: currentToken)
                }
            }
        }
        self.player = player
        diagnostics?.record("sleep.piano.player:play:\(url.lastPathComponent)", level: .info)
        player.play()
    }

    private func setVolumeOnMain(_ volume: Float) {
        player?.volume = Self.clamp(volume)
    }

    private func pauseOnMain() {
        player?.pause()
    }

    private func resumeOnMain() throws(AppFailure) {
        guard let player else {
            diagnostics?.record("sleep.piano.player:resume-missing", level: .warning)
            throw AppFailure.unknown("sleep-piano-player-missing")
        }
        player.play()
    }

    private func stopOnMain() {
        token &+= 1
        player?.pause()
        player = nil
        if let itemEndObserver {
            NotificationCenter.default.removeObserver(itemEndObserver)
            self.itemEndObserver = nil
        }
        if let itemFailureObserver {
            NotificationCenter.default.removeObserver(itemFailureObserver)
            self.itemFailureObserver = nil
        }
        statusObservation?.invalidate()
        statusObservation = nil
    }

    /// 只接受“当前这一首”的事件：换曲/停止后的迟到通知（旧 item）一律丢弃。
    private func emit(_ event: SleepPianoPlayerEvent, token eventToken: Int) {
        guard eventToken == token, player != nil else { return }
        diagnostics?.record("sleep.piano.player:\(event == .itemEnded ? "ended" : "failed")",
                            level: event == .itemEnded ? .info : .warning)
        broadcaster.emit(event)
    }

    private static func clamp(_ volume: Float) -> Float {
        let range = SleepPolicies.layerVolumeRange
        guard volume.isFinite else { return range.lowerBound }
        return min(max(volume, range.lowerBound), range.upperBound)
    }
}

#else

/// 非 Apple 平台占位（Linux 编译用；JZMusicAdapters 不参与 Linux 测试）。
public final class SleepPianoPlayerLive: SleepPianoPlayerPort, @unchecked Sendable {
    private let broadcaster = EventBroadcaster<SleepPianoPlayerEvent>()
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func play(url: URL, headers: [String: String], volume: Float) async throws(AppFailure) {
        diagnostics?.record("sleep.piano.player.unavailable-platform", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func setVolume(_ volume: Float) async {}
    public func pause() async {}
    public func resume() async throws(AppFailure) {
        throw AppFailure.unknown("avfoundation-unavailable")
    }
    public func stop() async {}
    public func events() async -> AsyncStream<SleepPianoPlayerEvent> { broadcaster.stream() }
}

#endif
