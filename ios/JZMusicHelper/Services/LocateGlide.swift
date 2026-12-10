import Foundation


















enum LocateGlide {


    static let settleRows = 7




    static let prepMilliseconds = 24


    static let durationSeconds: Double = 0.38











    static func plan(target: Int, count: Int) -> (jump: Int?, animated: Bool) {
        guard count > 0 else { return (nil, false) }
        let clamped = min(max(target, 0), count - 1)
        let jump = max(0, clamped - settleRows)
        guard jump != clamped else { return (nil, false) }
        return (jump, true)
    }
}
