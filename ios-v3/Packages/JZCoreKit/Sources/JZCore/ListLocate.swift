import Foundation

/// 列表「定位当前播放」的统一解析（U53；全项目一套，页面不再各写一份）。
/// 与旧版 `SongLocator.locateCore` 同口径：空列表 →「列表还是空的」；无当前曲 →「还没有在播放的歌」；
/// 当前曲不在可见列 →「《X》不在这个列表里」；在可见列 → 返回要滚到的曲目。
public enum ListLocateResult: Equatable, Sendable {
    case scroll(TrackID)
    case message(String)
}

public enum ListLocate {
    public static func resolve(all: [DisplayedTrack],
                               visible: [DisplayedTrack],
                               current: DisplayedTrack?) -> ListLocateResult {
        guard !all.isEmpty else { return .message(DiscoverCopy.listEmpty) }
        guard let current else { return .message(DiscoverCopy.noNowPlaying) }
        if let index = index(of: current, in: visible) {
            return .scroll(visible[index].id)
        }
        return .message(DiscoverCopy.locatedElsewhere(current.title))
    }

    /// 当前曲在列里的位置：先按 TrackID 精确匹配；没有再按「同一录音」判断
    /// （走 `IdentityEngine.verdict` 唯一口径，旧版 `ListLocate.sameRecording` 同款，不另写歌名包含）。
    public static func index(of current: DisplayedTrack, in tracks: [DisplayedTrack]) -> Int? {
        if let exact = tracks.firstIndex(where: { $0.id == current.id }) {
            return exact
        }
        return tracks.firstIndex { track in
            guard track.id != current.id else { return false }
            let verdict = IdentityEngine.verdict(current.recordingRef, track.recordingRef)
            guard let evidence = verdict.evidence else { return false }
            // 只认「标题有证据」的同录音；同专辑+同时长（albumDuration）不能拿来定位——否则同专辑的
            // 另一首歌（单测里 晴天/稻香 同专辑同时长）会被误判成当前曲，定位跳错行。
            return evidence != .albumDuration
        }
    }

    /// 长列表定位的滑行计划（旧版 `LocateGlide.plan`）：先跳到「目标前 7 行」，24ms 后再平滑滚到目标；
    /// 目标就在前 7 行时只需要一步。`count == 0` 或无目标可跳时 `jump == nil`。
    public static func glidePlan(target: Int, count: Int) -> (jump: Int?, animated: Bool) {
        guard count > 0 else { return (nil, false) }
        let clamped = min(max(target, 0), count - 1)
        let jump = max(0, clamped - MotionPolicies.locateSettleRows)
        guard jump != clamped else { return (nil, false) }
        return (jump, true)
    }
}
