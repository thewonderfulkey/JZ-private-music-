import Foundation
import JZCore

/// 播放事件近似记录器（T7，不改播放核心）：订阅 `PlaybackControlling.updates()`，
/// 在当前曲关闭时把 `HeartbeatPlayEvent` 写入 `HeartbeatSignalStoring`（`Data/HeartbeatState.json`）。
///
/// 近似口径（计划 §0.2 T7 / §8.6）：
/// - 关闭时机：换曲 / 曲终后停住（`paused` 且到尾，即 `itemEnded` 的结尾态）/ `idle`（stop）/
///   `failed`；同一曲暂停恢复不关闭、不重开；同曲重新起播（如单曲循环 / 手动重播）视为上一事件结束、开新事件。
/// - `completed` = 曾到尾（ended）或 `position >= duration - playCompleteToleranceSeconds`
///   或 `duration > 0 && position / duration >= playCompletePositionRatio`。
/// - `listenedSeconds = max(0, position)`；`startedAt = clock()`（起播观察时刻）。
/// - 当前曲只留在内存 `open`，未关闭不进 `store.events()`（不进画像）；重启/新实例不保留 open event。
///
/// 约定：`PlaybackControlling.updates()` 首帧为当前状态（`PlaybackEngine` 既有实现）。
public actor HeartbeatPlayRecorder {
    private struct OpenEvent {
        let track: DisplayedTrack
        let startedAt: Date
        var lastPosition: TimeInterval
        var lastDuration: TimeInterval
        var reachedEnd: Bool
    }

    private let playback: any PlaybackControlling
    private let store: any HeartbeatSignalStoring
    private let clock: @Sendable () -> Date

    private var subscription: Task<Void, Never>?
    private var open: OpenEvent?
    private var started = false

    public init(playback: any PlaybackControlling,
                store: any HeartbeatSignalStoring,
                clock: @escaping @Sendable () -> Date = Date.init) {
        self.playback = playback
        self.store = store
        self.clock = clock
    }

    /// 开始记录（幂等）：先处理一次当前状态，再订阅后续更新。
    public func start() async {
        guard !started else { return }
        started = true
        let initial = await playback.snapshot()
        await handle(initial)
        let stream = await playback.updates()
        // stop 可能在 start 的 await 期间被调用：已停就不再挂订阅（否则 stop 后仍会被更新重新开事件）。
        guard started else { return }
        subscription = Task { [weak self] in
            for await state in stream {
                guard let self else { return }
                await self.handle(state)
            }
        }
    }

    /// 停止记录：取消订阅并关闭当前 open 事件（按未播完记）。
    public func stop() async {
        guard started else { return }
        started = false
        subscription?.cancel()
        subscription = nil
        await closeOpen(completed: false)
    }

    /// 测试观测点：当前是否有未关闭事件（不入 events）。
    var hasOpenEvent: Bool { open != nil }

    /// 测试观测点：当前 open 事件已记录到的收听位置（nil = 无 open）。
    var openPosition: TimeInterval? { open?.lastPosition }

    // MARK: - 状态折叠

    private func handle(_ state: PlaybackState) async {
        // 已 stop：取消订阅后仍可能有一条在途/缓冲的更新抵达——忽略，绝不在 stop 后重新开事件
        // （2026-12-18 CI logic macOS 实测：stop 与在途 handle 交错，open 被重新置回导致 hasOpenEvent 恒真）。
        guard started else { return }
        switch state.phase {
        case .idle, .failed:
            // 停止/失败：关闭当前事件（未播完）。
            await closeOpen(completed: false)
            return
        case .resolving, .loading, .playing, .paused:
            break
        }

        guard let current = state.currentItem else {
            await closeOpen(completed: false)
            return
        }
        let position = max(0, state.position)
        let duration = state.duration

        if var existing = open {
            if existing.track.id != current.id {
                // 换曲：按上一首的观测关闭，再为当前曲开新事件。
                await closeOpen(completed: Self.completion(of: existing))
                guard started else { return }
                open = Self.makeOpen(track: current, position: position, duration: duration,
                                     at: clock())
                return
            }
            if Self.isRestart(phase: state.phase, position: position, existing: existing) {
                // 同曲重新起播（单曲循环 / 手动重播）：上一事件结束，开新事件。
                await closeOpen(completed: Self.completion(of: existing))
                guard started else { return }
                open = Self.makeOpen(track: current, position: position, duration: duration,
                                     at: clock())
                return
            }
            existing.lastPosition = max(existing.lastPosition, position)
            if duration > 0 { existing.lastDuration = duration }
            if Self.isAtTail(position: position, duration: duration, reachedEnd: existing.reachedEnd) {
                existing.reachedEnd = true
            }
            open = existing
            if state.phase == .paused, existing.reachedEnd {
                // `itemEnded` 的结尾态（paused + position = duration）：关闭并记 completed。
                await closeOpen(completed: true)
                return
            }
            return
        }

        // 当前无 open 事件：仅真正开始/正在播放的曲开事件；已停住的结尾态不新开。
        switch state.phase {
        case .resolving, .loading, .playing:
            open = Self.makeOpen(track: current, position: position, duration: duration,
                                 at: clock())
        case .paused:
            if !Self.isAtTail(position: position, duration: duration, reachedEnd: false) {
                open = Self.makeOpen(track: current, position: position, duration: duration,
                                     at: clock())
            }
        case .idle, .failed:
            break
        }
    }

    private static func makeOpen(track: DisplayedTrack, position: TimeInterval,
                                 duration: TimeInterval, at date: Date) -> OpenEvent {
        OpenEvent(track: track, startedAt: date, lastPosition: position,
                  lastDuration: duration,
                  reachedEnd: isAtTail(position: position, duration: duration, reachedEnd: false))
    }

    private static func isAtTail(position: TimeInterval, duration: TimeInterval,
                                 reachedEnd: Bool) -> Bool {
        if reachedEnd { return true }
        guard duration > 0 else { return false }
        if position >= duration - HeartbeatPolicies.playCompleteToleranceSeconds { return true }
        return position / duration >= HeartbeatPolicies.playCompletePositionRatio
    }

    private static func isRestart(phase: PlaybackPhase, position: TimeInterval,
                                  existing: OpenEvent) -> Bool {
        guard position == 0, existing.lastPosition > 0 else { return false }
        switch phase {
        case .resolving, .loading: return true
        default: return false
        }
    }

    private static func completion(of event: OpenEvent) -> Bool {
        isAtTail(position: event.lastPosition, duration: event.lastDuration,
                 reachedEnd: event.reachedEnd)
    }

    // MARK: - 关闭与落盘

    private func closeOpen(completed: Bool) async {
        guard let event = open else { return }
        open = nil
        let playEvent = HeartbeatPlayEvent(track: event.track,
                                           startedAt: event.startedAt,
                                           listenedSeconds: max(0, event.lastPosition),
                                           completed: completed)
        await store.append(playEvent)
    }
}
