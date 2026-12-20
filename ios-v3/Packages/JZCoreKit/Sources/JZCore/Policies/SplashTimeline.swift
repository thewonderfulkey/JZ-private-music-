import Foundation

/// 开屏三拍时间轴（旧版动画版 `SplashTimeline` 的 v3 纯函数移植；老板拍板 P3-A）。
///
/// 三拍：**落笔**（头梁沿弧长出来，0–0.55s）→ **戴上**（两只耳罩自下弹入，0.42s / 0.48s 起）
/// → **出声**（两道朱砂声波 0.64s / 0.90s 起，图标轻顶一下）→ 退场（1.16–1.50s，纸底圆孔揭开 + 图标淡出）。
/// 总时长 1.50s（+ 起拍前 0.08s 空拍 = 1.58s）；冷启动一次、点即跳过、固定浅色；
/// Reduce Motion 时不做落笔/弹入/声波/位移，完整图标停 0.35s 后 0.30s 淡出（总计 0.65s）。
/// LaunchScreen 为首帧同图（空白纸底），所以第一拍从「空白纸」起笔、不会先出现整只耳机再消失。
public enum SplashTimeline {
    public struct Beat: Equatable, Sendable {
        public let start: Double
        public let duration: Double

        public init(start: Double, duration: Double) {
            self.start = start
            self.duration = duration
        }

        public var end: Double { start + duration }

        public func progress(at time: Double) -> Double {
            guard duration > 0 else { return time >= start ? 1 : 0 }
            let raw = (time - start) / duration
            return raw < 0 ? 0 : (raw > 1 ? 1 : raw)
        }

        public func isActive(at time: Double) -> Bool { time >= start && time < end }
    }

    // MARK: 分镜拍点（与旧版动画版同一曲线，整体压缩到 1.50s）

    public static let bandDraw = Beat(start: 0.00, duration: 0.55)
    public static let entrance = Beat(start: 0.00, duration: 0.58)
    public static let cupLeft = Beat(start: 0.42, duration: 0.62)
    public static let cupRight = Beat(start: 0.48, duration: 0.62)
    public static let sound = Beat(start: 0.64, duration: 0.62)
    public static let soundSecond = Beat(start: 0.90, duration: 0.38)
    public static let thump = Beat(start: 0.70, duration: 0.34)
    public static let exit = Beat(start: 1.16, duration: 0.34)
    public static let markFade = Beat(start: 1.16, duration: 0.26)
    public static let contentIn = Beat(start: 1.20, duration: 0.30)

    /// 三拍 + 退场总时长（不含 `startDelay`）。
    public static let total: Double = exit.end
    /// 起笔前空拍：把启动第一帧的抖动藏进「还没落笔」。
    public static let startDelay: Double = 0.08
    /// 退场圆孔揭开（与 `exit` 同拍）。
    public static let revealStart: Double = exit.start
    public static let revealDuration: Double = exit.duration

    public static let reduceMotionHold: Double = 0.35
    public static let reduceMotionFade: Double = 0.30
    public static var reduceMotionTotal: Double { reduceMotionHold + reduceMotionFade }

    // MARK: 每帧快照

    public struct Snapshot: Equatable, Sendable {
        public var band: Double
        public var entrance: Double
        public var cupLeft: Double
        public var cupRight: Double
        public var wave1: Double
        public var wave2: Double
        public var thump: Double
        public var exit: Double
        public var markOpacity: Double

        public init(band: Double, entrance: Double, cupLeft: Double, cupRight: Double,
                    wave1: Double, wave2: Double, thump: Double, exit: Double,
                    markOpacity: Double) {
            self.band = band
            self.entrance = entrance
            self.cupLeft = cupLeft
            self.cupRight = cupRight
            self.wave1 = wave1
            self.wave2 = wave2
            self.thump = thump
            self.exit = exit
            self.markOpacity = markOpacity
        }
    }

    public static let still = Snapshot(band: 1, entrance: 1, cupLeft: 1, cupRight: 1,
                                       wave1: 0, wave2: 0, thump: 0, exit: 0, markOpacity: 1)

    public static func snapshot(at time: Double, reduceMotion: Bool = false) -> Snapshot {
        if reduceMotion {
            return Snapshot(band: 1, entrance: 1, cupLeft: 1, cupRight: 1, wave1: 0, wave2: 0,
                            thump: 0, exit: 0,
                            markOpacity: markOpacity(at: time, reduceMotion: true))
        }
        return Snapshot(
            band: bandCurve(bandDraw.progress(at: time)),
            entrance: smootherstep(entrance.progress(at: time)),
            cupLeft: spring(elapsed: time - cupLeft.start,
                            response: cupSpringResponse, damping: cupSpringDamping),
            cupRight: spring(elapsed: time - cupRight.start,
                             response: cupSpringResponse, damping: cupSpringDamping),
            wave1: sound.progress(at: time),
            wave2: soundSecond.progress(at: time),
            thump: thumpCurve(at: time),
            exit: exit.progress(at: time),
            markOpacity: markOpacity(at: time, reduceMotion: false)
        )
    }

    // MARK: 曲线（旧版同一组函数）

    public static let cupSpringResponse: Double = 0.52
    public static let cupSpringDamping: Double = 0.86

    public static func clamp01(_ value: Double) -> Double {
        value < 0 ? 0 : (value > 1 ? 1 : value)
    }

    public static func easeOut(_ value: Double) -> Double {
        let remaining = 1 - clamp01(value)
        return 1 - remaining * remaining * remaining
    }

    public static func smootherstep(_ value: Double) -> Double {
        let t = clamp01(value)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    public static func bandCurve(_ value: Double) -> Double {
        let t = clamp01(value)
        return t * t * (1.9 - 0.9 * t)
    }

    public static func spring(elapsed: Double, response: Double = 0.40, damping: Double = 0.72) -> Double {
        guard elapsed > 0 else { return 0 }
        let w0 = 2 * Double.pi / response
        let wd = w0 * (1 - damping * damping).squareRoot()
        let decay = exp(-damping * w0 * elapsed)
        return 1 - decay * (cos(wd * elapsed) + (damping * w0 / wd) * sin(wd * elapsed))
    }

    public static func thumpCurve(at time: Double) -> Double {
        let s = sin(Double.pi * thump.progress(at: time))
        return s * s
    }

    public static func waveOpacity(progress: Double) -> Double {
        progress <= 0 ? 0 : 0.62 * pow(1 - clamp01(progress), 1.1)
    }

    public static func waveScale(progress: Double) -> Double {
        0.86 + 0.30 * easeOut(clamp01(progress))
    }

    public static func exitProgress(at time: Double) -> Double { exit.progress(at: time) }

    public static func markOpacity(at time: Double, reduceMotion: Bool) -> Double {
        if reduceMotion {
            let raw = (time - reduceMotionHold) / reduceMotionFade
            return 1 - (raw < 0 ? 0 : (raw > 1 ? 1 : raw))
        }
        return 1 - markFade.progress(at: time)
    }

    public static func isFinished(at time: Double, reduceMotion: Bool) -> Bool {
        time >= (reduceMotion ? reduceMotionTotal : total)
    }

    /// 退场圆孔进度（0→1）；用于「纸底中间挖圆」揭开首页。
    public static func revealProgress(at time: Double) -> Double {
        exit.progress(at: time)
    }
}
