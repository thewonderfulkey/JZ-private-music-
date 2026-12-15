import Foundation

public struct Deadline: Comparable, Sendable {
    public let instant: ContinuousClock.Instant

    public init(instant: ContinuousClock.Instant) {
        self.instant = instant
    }

    public static func after(_ budget: Duration) -> Deadline {
        Deadline(instant: ContinuousClock().now.advanced(by: budget))
    }

    public var remaining: Duration {
        ContinuousClock().now.duration(to: instant)
    }

    public func capped(by other: Deadline) -> Deadline {
        self < other ? self : other
    }

    public func check() throws(AppFailure) {
        guard remaining > .zero else { throw AppFailure.timeout }
    }

    public static func < (lhs: Deadline, rhs: Deadline) -> Bool {
        lhs.instant < rhs.instant
    }
}

public enum TimeBudget {
    public static let searchAllPlatforms = Duration.seconds(8)
    public static let firstAudio = Duration.seconds(8)
    public static let streamPerBackend = Duration.seconds(3)
    public static let crossPlatformRescue = Duration.seconds(4)
    /// 外部榜单行（B 站榜）取流种子解析子预算：从 `firstAudio` 里切出，给取流/验真留时间（FR-SRC-002）。
    public static let externalSeedResolve = Duration.seconds(4)
    public static let lyrics = Duration.seconds(8)
    public static let suggestion = Duration.milliseconds(2500)
    public static let image = Duration.seconds(10)
    public static let streamSniff = Duration.seconds(2)
    public static let recognizeChannel = Duration.seconds(6)
    public static let download = Duration.seconds(120)
    public static let discoverRequest = Duration.seconds(20)
}

public extension Duration {
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}
