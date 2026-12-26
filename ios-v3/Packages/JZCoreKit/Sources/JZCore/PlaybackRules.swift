import Foundation

/// 当前曲记忆（M8-S1 r2；FR-APP-008 / FR-PLAY-012 / FR-SYS-005）。
/// - 只要起播过就记住当前曲/队列/进度/模式；重开恢复为暂停态（不自动播）。
/// - 任何进度（不足 3 秒、接近结尾、自然播完）都算可恢复；只有队列/下标无效才算没有记忆。
/// - 自然播完的记忆从 0 秒开始；热门只在没有任何有效记忆时兜底。
public enum PlaybackMemoryRules {
    public static func isRestorable(_ snapshot: PlaybackSnapshot) -> Bool {
        guard !snapshot.items.isEmpty else { return false }
        return snapshot.index >= 0 && snapshot.index < snapshot.items.count
    }

    public static func restoredPosition(_ snapshot: PlaybackSnapshot) -> TimeInterval {
        let duration = max(snapshot.duration, 0)
        if snapshot.completedNaturally { return 0 }
        if duration > 0, snapshot.position >= duration { return 0 }
        return max(0, min(snapshot.position, duration > 0 ? duration : snapshot.position))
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
/// 列表循环/随机只要队列不止一首就一定有下一首（含列表回绕、随机重洗）。
public enum PrefetchRules {
    public static func shouldPrefetch(remaining: TimeInterval, index: Int,
                                      queueCount: Int, mode: PlaybackMode) -> Bool {
        switch mode {
        case .repeatAll, .shuffle:
            break
        case .repeatOne, .heartbeat:
            return false
        }
        guard queueCount > 1, index >= 0, index < queueCount else { return false }
        return PlaybackPolicies.prefetchWindowSeconds.contains(remaining)
    }
}
