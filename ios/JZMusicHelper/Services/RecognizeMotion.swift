import Foundation
















enum RecognizeMotion {




    static let coreDiameter: Double = 136

    static let haloDiameter: Double = 160

    static let countdownDiameter: Double = 204

    static let stageHeight: Double = 236



    static let rippleCount = 3

    static let rippleCycle: Double = 1.5

    static let rippleStagger: Double = 0.42
    static let rippleMaxScale: Double = 1.55
    static let rippleStroke: Double = 2

    static let ripplePeakOpacity: Double = 0.32



    static let barCount = 24

    static let barBaseLength: Double = 3

    static let barMaxLength: Double = 15

    static let barRadius: Double = 80

    static let barWidth: Double = 3.0
    static let barPeakOpacity: Double = 0.75




    static let scanCycle: Double = 1.1

    static let scanSpan: Double = 0.18




    static let burstCycle: Double = 0.55
    static let burstMaxScale: Double = 1.55

    static let shakeDuration: Double = 0.36
    static let shakeAmplitude: Double = 6




    static let reduceFade: Double = 0.15




    static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }


    static func rippleProgress(elapsed: Double, index: Int) -> Double {
        guard elapsed.isFinite, index >= 0 else { return 0 }
        let cycle = max(rippleCycle, 0.001)
        var t = elapsed - Double(index) * rippleStagger
        t = t.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        return clamp01(t / cycle)
    }


    static func rippleScale(progress: Double) -> Double {
        let p = clamp01(progress)
        return 1 + (rippleMaxScale - 1) * p
    }


    static func rippleOpacity(progress: Double) -> Double {
        ripplePeakOpacity * (1 - clamp01(progress))
    }





    static func barLength(index: Int, level: Double, elapsed: Double) -> Double {
        let l = clamp01(level)
        let phase = Double(index) * 0.73 + elapsed * 2.3
        let wobble = 0.55 + 0.45 * abs(sin(phase))
        let span = max(barMaxLength - barBaseLength, 0)
        return barBaseLength + span * l * wobble
    }


    static func barOpacity(level: Double) -> Double {
        barPeakOpacity * (0.45 + 0.55 * clamp01(level))
    }


    static func countdownProgress(remaining: Double, total: Double) -> Double {
        guard total > 0, remaining.isFinite else { return 0 }
        return clamp01(1 - remaining / total)
    }


    static func scanRotation(elapsed: Double) -> Double {
        guard elapsed.isFinite else { return 0 }
        let cycle = max(scanCycle, 0.001)
        var t = elapsed.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        return clamp01(t / cycle)
    }


    static func burstScale(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(burstCycle, 0.001))
        let eased = 1 - pow(1 - p, 3)
        return 1 + (burstMaxScale - 1) * eased
    }

    static func burstOpacity(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(burstCycle, 0.001))
        return 0.55 * (1 - p)
    }


    static func shakeOffset(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(shakeDuration, 0.001))
        guard p < 1 else { return 0 }
        let envelope = 1 - p
        return shakeAmplitude * envelope * sin(p * .pi * 3)
    }
}
