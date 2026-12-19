import Foundation

/// 车机/蓝牙接入时协调器要执行的动作（K6；FR-SYS-005）。
public enum CarAudioAction: Equatable, Sendable {
    case none
    case playCurrent
    case restore(PlaybackSnapshot)
    case playHot
}

/// 车机自动播放的纯规则（K6，M8-S1 r2）：只决定「做什么」，不执行播放、不碰 I/O。
///
/// 复用既有单一来源，不写第二套门槛：
/// - 车机判定：`AudioRoute.isCarLike`（车机 + 蓝牙；USB/外放/耳机/AirPlay/unknown 不触发）；
/// - 当前曲记忆：`PlaybackMemoryRules.isRestorable`（只要起播过，队列/下标有效就记住，不再看进度门槛）。
public enum CarAudioRules {
    /// 决策顺序（K6）：
    /// 1. 开关关 / 非车机蓝牙 → `.none`；
    /// 2. 正在取源/加载/播放（`phase.isActive`）→ `.none`（不打断正在放的歌）；
    /// 3. 已有当前曲（含暂停/失败/重开恢复的暂停曲）→ `.playCurrent`；
    /// 4. 无当前曲但有有效记忆快照 → `.restore(snapshot)`（协调器恢复后接着播）；
    /// 5. 无任何历史 → `.playHot`（热门整列兜底，由协调器负责空/失败只记诊断）。
    public static func action(enabled: Bool, phase: PlaybackPhase, hasCurrentTrack: Bool,
                              route: AudioRoute, snapshot: PlaybackSnapshot?) -> CarAudioAction {
        guard enabled, route.isCarLike else { return .none }
        guard !phase.isActive else { return .none }
        if hasCurrentTrack { return .playCurrent }
        if let snapshot, canRestore(snapshot) { return .restore(snapshot) }
        return .playHot
    }

    /// 快照是否可恢复：队列非空、index 合法（`PlaybackMemoryRules.isRestorable` 唯一口径）。
    public static func canRestore(_ snapshot: PlaybackSnapshot) -> Bool {
        PlaybackMemoryRules.isRestorable(snapshot)
    }
}
