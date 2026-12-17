import Foundation

/// 恢复条件（FR-PLAY-012）：播过 ≥3s、离结尾 ≥8s、上轮非自然播完。
public enum PlaybackRestoreRules {
    public static func shouldResume(position: TimeInterval, duration: TimeInterval,
                                    completedNaturally: Bool) -> Bool {
        guard !completedNaturally else { return false }
        guard position >= PlaybackPolicies.resumeMinPositionSeconds else { return false }
        guard duration > 0 else { return false }
        return duration - position >= PlaybackPolicies.resumeMinRemainingSeconds
    }
}

/// 确定性随机（同一种子 → 同一顺序），让随机模式可被测试钉住。
public struct SplitMix64 {
    private var state: UInt64

    public init(seed: UInt64) { self.state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}

/// 随机模式：整列打乱，一首不丢（FR-PLAY-004）；重洗不从刚播完的那首开始（FR-PLAY-005）。
public enum PlaybackShuffle {
    public static func shuffled(_ items: [DisplayedTrack], seed: UInt64) -> [DisplayedTrack] {
        let order = self.order(count: items.count, current: -1, seed: seed)
        return order.map { items[$0] }
    }

    public static func order(count: Int, current: Int, seed: UInt64) -> [Int] {
        guard count > 0 else { return [] }
        var indices = Array(0..<count)
        guard count > 1 else { return indices }
        var random = SplitMix64(seed: seed)
        for slot in stride(from: count - 1, through: 1, by: -1) {
            let pick = Int(random.next() % UInt64(slot + 1))
            indices.swapAt(slot, pick)
        }
        // 新一轮不要以刚播完的那首开局（否则听起来像卡住）
        if current >= 0, indices.first == current, count > 1 {
            indices.swapAt(0, 1)
        }
        return indices
    }
}

/// 推进规则（FR-PLAY-005）：单曲重播 / 列表取模 / 随机 / 心动末尾不回。
public enum PlaybackAdvance {
    public static func nextIndex(count: Int, current: Int, mode: PlaybackMode) -> Int? {
        guard count > 0 else { return nil }
        switch mode {
        case .repeatOne:
            return clamp(current, count: count)
        case .repeatAll:
            guard current >= 0 else { return 0 }
            return (current + 1) % count
        case .shuffle:
            return clamp(current, count: count)
        case .heartbeat:
            let next = current + 1
            return next < count ? next : nil
        }
    }

    public static func previousIndex(count: Int, current: Int, mode: PlaybackMode) -> Int? {
        guard count > 0 else { return nil }
        switch mode {
        case .repeatOne:
            return clamp(current, count: count)
        case .repeatAll:
            guard current >= 0 else { return count - 1 }
            return (current - 1 + count) % count
        case .shuffle:
            return clamp(current, count: count)
        case .heartbeat:
            let previous = current - 1
            return previous >= 0 ? previous : nil
        }
    }

    private static func clamp(_ value: Int, count: Int) -> Int {
        min(max(value, 0), count - 1)
    }
}

/// 预取窗口判定（FR-PLAY-007）：通用预取只在列表循环 / 随机触发；
/// 心动由心动引擎自己预取、单曲循环没有下一首可预取。
public enum PrefetchRules {
    public static func shouldPrefetch(remaining: TimeInterval, index: Int,
                                      queueCount: Int, mode: PlaybackMode) -> Bool {
        switch mode {
        case .repeatAll, .shuffle:
            break
        case .repeatOne, .heartbeat:
            return false
        }
        guard index + 1 < queueCount else { return false }
        return PlaybackPolicies.prefetchWindowSeconds.contains(remaining)
    }
}
