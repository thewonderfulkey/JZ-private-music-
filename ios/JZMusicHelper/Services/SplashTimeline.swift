import Foundation





























enum SplashTimeline {


    struct Beat: Equatable {
        let start: Double
        let duration: Double

        var end: Double { start + duration }


        func progress(at time: Double) -> Double {
            guard duration > 0 else { return time >= start ? 1 : 0 }
            let raw = (time - start) / duration
            return raw < 0 ? 0 : (raw > 1 ? 1 : raw)
        }

        func isActive(at time: Double) -> Bool { time >= start && time < end }
    }




    static let bandDraw = Beat(start: 0.00, duration: 0.58)













    static let entrance = Beat(start: 0.00, duration: 0.62)




    static let cupLeft = Beat(start: 0.46, duration: 0.66)

    static let cupRight = Beat(start: 0.52, duration: 0.66)





    static let sound = Beat(start: 0.70, duration: 0.66)

    static let soundSecond = Beat(start: 0.98, duration: 0.38)

    static let thump = Beat(start: 0.74, duration: 0.36)

    static let exit = Beat(start: 1.22, duration: 0.42)

    static let markFade = Beat(start: 1.22, duration: 0.28)

    static let contentIn = Beat(start: 1.28, duration: 0.36)




    static let total: Double = exit.end







    static let startDelay: Double = 0.12







    static let still = Snapshot(band: 1, entrance: 1, cupLeft: 1, cupRight: 1,
                                wave1: 0, wave2: 0, thump: 0, exit: 0, markOpacity: 1)



    static let stillHold: Double = 0.60


    static var stillTotal: Double { startDelay + stillHold }


    static let reduceMotionHold: Double = 0.35
    static let reduceMotionFade: Double = 0.30
    static var reduceMotionTotal: Double { reduceMotionHold + reduceMotionFade }






    struct Snapshot: Equatable {

        var band: Double

        var entrance: Double

        var cupLeft: Double
        var cupRight: Double

        var wave1: Double
        var wave2: Double

        var thump: Double

        var exit: Double

        var markOpacity: Double
    }

    static func snapshot(at time: Double, reduceMotion: Bool = false) -> Snapshot {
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
            markOpacity: markOpacity(at: time, reduceMotion: false))
    }



    static func clamp01(_ v: Double) -> Double { v < 0 ? 0 : (v > 1 ? 1 : v) }

    static func easeOut(_ v: Double) -> Double {
        let m = 1 - clamp01(v)
        return 1 - m * m * m
    }





    static func smootherstep(_ v: Double) -> Double {
        let t = clamp01(v)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }



    static let cupSpringResponse: Double = 0.52
    static let cupSpringDamping: Double = 0.86


    static func cupProgress(at time: Double, left: Bool) -> Double {
        let start = left ? cupLeft.start : cupRight.start
        return spring(elapsed: time - start, response: cupSpringResponse, damping: cupSpringDamping)
    }






    static func bandCurve(_ v: Double) -> Double {
        let t = clamp01(v)
        return t * t * (1.9 - 0.9 * t)
    }


    static func spring(elapsed: Double, response: Double = 0.40, damping: Double = 0.72) -> Double {        guard elapsed > 0 else { return 0 }
        let w0 = 2 * Double.pi / response
        let wd = w0 * (1 - damping * damping).squareRoot()
        let decay = exp(-damping * w0 * elapsed)
        return 1 - decay * (cos(wd * elapsed) + (damping * w0 / wd) * sin(wd * elapsed))
    }


    static func thumpCurve(at time: Double) -> Double {
        let s = sin(Double.pi * thump.progress(at: time))
        return s * s
    }


    static func waveOpacity(progress p: Double) -> Double {
        p <= 0 ? 0 : 0.62 * pow(1 - clamp01(p), 1.1)
    }


    static func waveScale(progress p: Double) -> Double {
        0.86 + 0.30 * easeOut(clamp01(p))
    }

    static func exitProgress(at time: Double) -> Double { exit.progress(at: time) }

    static func markOpacity(at time: Double, reduceMotion: Bool) -> Double {
        if reduceMotion {
            let raw = (time - reduceMotionHold) / reduceMotionFade
            return 1 - (raw < 0 ? 0 : (raw > 1 ? 1 : raw))
        }
        return 1 - markFade.progress(at: time)
    }

    static func isFinished(at time: Double, reduceMotion: Bool) -> Bool {
        time >= (reduceMotion ? reduceMotionTotal : total)
    }




    static func waveEnergy(progress p: Double) -> Double {
        waveOpacity(progress: p) * waveScale(progress: p)
    }



    static func motionDelta(from a: Snapshot, to b: Snapshot) -> Double {
        abs(b.band - a.band) * 100
            + abs(b.entrance - a.entrance) * 80
            + abs(b.cupLeft - a.cupLeft) * 6
            + abs(b.cupRight - a.cupRight) * 6
            + abs(waveEnergy(progress: b.wave1) - waveEnergy(progress: a.wave1)) * 40
            + abs(waveEnergy(progress: b.wave2) - waveEnergy(progress: a.wave2)) * 40
            + abs(b.thump - a.thump) * 8
            + abs(b.exit - a.exit) * 100
            + abs(b.markOpacity - a.markOpacity) * 60
    }






    static func longestStillWindow(dt: Double = 1.0 / 120, threshold: Double = 0.25) -> Double {
        var longest = 0.0
        var run = 0.0
        var t = dt
        while t <= total + 1e-9 {
            let d = motionDelta(from: snapshot(at: t - dt), to: snapshot(at: t))
            if d < threshold {
                run += dt
                longest = max(longest, run)
            } else {
                run = 0
            }
            t += dt
        }
        return longest
    }
}
