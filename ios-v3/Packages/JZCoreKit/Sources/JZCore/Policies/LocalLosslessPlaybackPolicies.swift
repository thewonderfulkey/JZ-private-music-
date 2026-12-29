import Foundation

/// 本地无损（FLAC）播放后端判定与采样帧换算（T78 / KB-0041）。
///
/// AVPlayer/CoreMedia 播 FLAC 会忽略 SEEKTABLE、按码率估算落点，`currentTime` 不是真实播放位置
/// （真机受控复测见 `evidence/v3-M8-23/t78-seek/controlled-2026-12-29.md`）。
/// 因此本地 FLAC 走 `AVAudioFile` + `AVAudioPlayerNode` 的采样帧后端；在线流与 MP3/M4A 仍走 AVPlayer。
/// 本类型是帧/秒换算的唯一口径：`AudioPortLive` 与单测共用，不在调用点另写一份取整/夹紧。
public enum LocalLosslessPlaybackPolicy {
    /// 只有本地 FLAC 文件走帧精确后端；在线 URL、MP3/M4A 等仍走 AVPlayer。
    public static func usesFrameAccurateBackend(url: URL) -> Bool {
        guard url.isFileURL else { return false }
        return url.pathExtension.lowercased() == AudioContainer.flac.fileExtension
    }

    /// 请求秒数 → 采样帧：先夹到 `[0, 总时长]`，再四舍五入到最近一帧。
    public static func frame(for position: TimeInterval, sampleRate: Double,
                             frameCount: Int64) -> Int64 {
        guard sampleRate > 0, frameCount > 0, position.isFinite else { return 0 }
        let totalSeconds = seconds(forFrame: frameCount, sampleRate: sampleRate)
        let clamped = min(max(position, 0), totalSeconds)
        let rounded = (clamped * sampleRate).rounded()
        return min(max(Int64(rounded), 0), frameCount)
    }

    /// 采样帧 → 秒。
    public static func seconds(forFrame frame: Int64, sampleRate: Double) -> TimeInterval {
        guard sampleRate > 0, frame > 0 else { return 0 }
        return Double(frame) / sampleRate
    }

    /// 播放中的真实位置：段起点 + `playerTime` 已播采样帧（夹到 `[0, 总帧数]`）。
    public static func position(segmentStartFrame: Int64, playedFrames: Int64,
                                frameCount: Int64, sampleRate: Double) -> TimeInterval {
        let frame = clampedFrame(segmentStartFrame + playedFrames, frameCount: frameCount)
        return seconds(forFrame: frame, sampleRate: sampleRate)
    }

    /// 从某帧到文件末尾还剩余的可排程帧数。
    public static func remainingFrames(from frame: Int64, frameCount: Int64) -> Int64 {
        let clamped = clampedFrame(frame, frameCount: frameCount)
        return frameCount - clamped
    }

    /// 把采样帧夹到 `[0, frameCount]`（播放时钟可能短暂越界）。
    public static func clampedFrame(_ frame: Int64, frameCount: Int64) -> Int64 {
        min(max(frame, 0), max(frameCount, 0))
    }
}
