import Foundation

/// 车机/蓝牙接入时协调器要执行的动作（K6；FR-SYS-005）。
public enum CarAudioAction: Equatable, Sendable {
    case none
    case playCurrent
    case restore(PlaybackSnapshot)
    case playHot
}

/// 车机自动播放的纯规则（K6）：只决定「做什么」，不执行播放、不碰 I/O。
///
/// 复用既有单一来源，不写第二套阈值：
/// - 车机判定：`AudioRoute.isCarLike`（车机 + 蓝牙；USB/外放/耳机/AirPlay/unknown 不触发）；
/// - 断点可续：`PlaybackRestoreRules.shouldResume`（播过 ≥3s、离结尾 ≥8s、上轮非自然播完）；
/// - 阈值：`PlaybackPolicies.resumeMinPositionSeconds` / `resumeMinRemainingSeconds`。
public enum CarAudioRules {
    /// 决策顺序（K6）：
    /// 1. 开关关 / 非车机蓝牙 → `.none`；
    /// 2. 正在取源/加载/播放（`phase.isActive`）→ `.none`（不打断正在放的歌）；
    /// 3. 已有当前曲（暂停续播 / 失败重试）→ `.playCurrent`；
    /// 4. 断点快照可续 → `.restore(snapshot)`；
    /// 5. 其余 → `.playHot`（热门整列兜底，由协调器负责空/失败只记诊断）。
    public static func action(enabled: Bool, phase: PlaybackPhase, hasCurrentTrack: Bool,
                              route: AudioRoute, snapshot: PlaybackSnapshot?) -> CarAudioAction {
        guard enabled, route.isCarLike else { return .none }
        guard !phase.isActive else { return .none }
        if hasCurrentTrack { return .playCurrent }
        if let snapshot, canResume(snapshot) { return .restore(snapshot) }
        return .playHot
    }

    /// 快照是否可续：队列非空、index 合法、且满足 `PlaybackRestoreRules.shouldResume` 三条件。
    public static func canResume(_ snapshot: PlaybackSnapshot) -> Bool {
        guard !snapshot.items.isEmpty else { return false }
        guard snapshot.index >= 0, snapshot.index < snapshot.items.count else { return false }
        return PlaybackRestoreRules.shouldResume(position: snapshot.position,
                                                 duration: snapshot.duration,
                                                 completedNaturally: snapshot.completedNaturally)
    }
}
