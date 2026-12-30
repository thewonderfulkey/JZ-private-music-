import Foundation

/// T80 钢琴播放模式。
public enum SleepPianoMode: String, Codable, Sendable, Equatable, CaseIterable {
    /// 按歌单顺序播。
    case sequential
    /// 随机顺序播（整份队列洗牌一次；不立即重复当前曲）。
    case shuffle
}

/// T80 钢琴曲目过滤与队列（纯规则，唯一实现；JZDomain/UI 只调用，不另写第二份）。
public enum SleepPianoRules {
    // MARK: - 过滤

    /// 合规性：有效平台 id/曲名 + 时长窗口 + 无负关键词；非精选源还须含正关键词。
    /// 只看元数据（不猜、不做音频分析）。
    public static func isEligible(_ track: Track, curated: Bool) -> Bool {
        let title = track.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !track.platformID.isEmpty else { return false }
        guard track.duration >= SleepPianoPolicies.minDurationSeconds,
              track.duration <= SleepPianoPolicies.maxDurationSeconds else { return false }
        let haystack = [track.name, track.singer, track.album]
        guard !haystack.contains(where: { text in
            SleepPianoPolicies.negativeKeywords.contains { containsKeyword(text, $0) }
        }) else { return false }
        if curated { return true }
        return haystack.contains { text in
            SleepPianoPolicies.positiveKeywords.contains { containsKeyword(text, $0) }
        }
    }

    /// 过滤 + 按 TrackID 去重 + 保序截断到 `SleepPianoPolicies.maxTracks`。
    public static func filter(_ tracks: [Track], curated: Bool) -> [Track] {
        var seen = Set<TrackID>()
        var out: [Track] = []
        for track in tracks where isEligible(track, curated: curated) {
            guard seen.insert(track.id).inserted else { continue }
            out.append(track)
            if out.count >= SleepPianoPolicies.maxTracks { break }
        }
        return out
    }

    /// 多源合并：按源轮询交错（各源都有机会进入快照）→ 按 TrackID + 录音身份去重
    /// （录音身份只走唯一 `IdentityEngine`，不另写相似度）→ 截断到 `SleepPianoPolicies.maxTracks`。
    public static func merge(_ groups: [[Track]]) -> [Track] {
        let limit = SleepPianoPolicies.maxTracks
        var out: [Track] = []
        var seenIDs = Set<TrackID>()
        var seenIdentities: [String: [RecordingRef]] = [:]
        var index = 0
        while out.count < limit {
            var advanced = false
            for group in groups where index < group.count {
                advanced = true
                let track = group[index]
                guard seenIDs.insert(track.id).inserted else { continue }
                let ref = RecordingRef(title: track.name, artists: [track.singer],
                                       album: track.album, duration: track.duration)
                let key = IdentityEngine.identityKey(ref)
                if let refs = seenIdentities[key],
                   refs.contains(where: { IdentityEngine.verdict($0, ref).isSame }) {
                    continue
                }
                seenIdentities[key, default: []].append(ref)
                out.append(track)
                if out.count >= limit { break }
            }
            guard advanced else { break }
            index += 1
        }
        return out
    }

    /// 关键词匹配：ASCII 关键词按整词匹配（活/现场等中文关键词按字面子串）。
    static func containsKeyword(_ text: String, _ keyword: String) -> Bool {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX")).lowercased()
        let key = keyword.lowercased()
        if key.unicodeScalars.allSatisfy({ $0.value < 128 }) {
            let tokens = folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
            return tokens.contains(key)
        }
        return folded.contains(key)
    }
}

/// T80/T86 钢琴播放队列：顺序/随机；列表循环（末尾回到开头，不单曲循环；
/// 只有用户手动关闭或定时结束才停钢琴层）。
public struct SleepPianoQueue: Equatable, Sendable {
    public let tracks: [Track]
    public private(set) var order: [Int]
    /// 指向 `order` 的当前下标；空队列为 0（`current == nil`）。
    public private(set) var position: Int
    public private(set) var mode: SleepPianoMode

    public init(tracks: [Track], mode: SleepPianoMode = .sequential,
                seed: UInt64 = SleepPianoPolicies.shuffleSeed) {
        self.tracks = tracks
        self.mode = mode
        let count = tracks.count
        switch mode {
        case .sequential:
            self.order = Array(0..<count)
        case .shuffle:
            self.order = SleepPianoQueue.shuffledOrder(count: count, seed: seed, excluding: nil)
        }
        self.position = 0
    }

    /// 当前曲目；空队列为 nil（列表循环下播完也会回绕到开头）。
    public var current: Track? {
        guard position >= 0, position < order.count, order[position] < tracks.count else { return nil }
        return tracks[order[position]]
    }

    /// 下一首（预取用）：列表循环，末尾的下一首是开头；空队列为 nil。
    public var next: Track? {
        guard current != nil, !order.isEmpty else { return nil }
        let nextPosition = (position + 1) % order.count
        guard order[nextPosition] < tracks.count else { return nil }
        return tracks[order[nextPosition]]
    }

    /// 前进一步；列表循环，末尾回绕到开头。空队列返回 false（引擎据此停钢琴层）。
    @discardableResult
    public mutating func advance() -> Bool {
        guard current != nil, !order.isEmpty else { return false }
        position = (position + 1) % order.count
        return current != nil
    }

    /// 「换一批」：在当前队列顺序内跳到下一批开头（批大小 `size`，批末回到开头）；
    /// 池不足两批时退化为下一首；空队列/单曲返回 false（不触发任何网络请求）。
    @discardableResult
    public mutating func nextBatch(size: Int = SleepPianoPolicies.batchSize) -> Bool {
        guard current != nil, !order.isEmpty else { return false }
        let bucket = max(1, size)
        if order.count <= bucket {
            guard order.count > 1 else { return false }
            return advance()
        }
        let nextStart = (position / bucket + 1) * bucket
        position = nextStart < order.count ? nextStart : 0
        return current != nil
    }

    /// 切模式：当前曲保持在队首，其余剩余曲目按新模式重排（随机不会立即重复当前曲）。
    public mutating func setMode(_ newMode: SleepPianoMode, seed: UInt64 = SleepPianoPolicies.shuffleSeed) {
        guard current != nil else {
            mode = newMode
            let count = tracks.count
            order = newMode == .shuffle
                ? SleepPianoQueue.shuffledOrder(count: count, seed: seed, excluding: nil)
                : Array(0..<count)
            position = 0
            return
        }
        let currentIndex = order[position]
        let remaining = (0..<tracks.count).filter { $0 != currentIndex }
        let reordered: [Int]
        switch newMode {
        case .sequential:
            reordered = remaining
        case .shuffle:
            reordered = SleepPianoQueue.shuffledOrder(indices: remaining, seed: seed, excluding: currentIndex)
        }
        mode = newMode
        order = [currentIndex] + reordered
        position = 0
    }

    /// 洗牌：确定性 LCG（同 seed 可复现）；可选排除当前下标以保证不立即重复。
    static func shuffledOrder(count: Int, seed: UInt64, excluding: Int?) -> [Int] {
        shuffledOrder(indices: Array(0..<count), seed: seed, excluding: excluding)
    }

    static func shuffledOrder(indices: [Int], seed: UInt64, excluding: Int?) -> [Int] {
        var order = indices
        guard order.count > 1 else { return order }
        var state = seed == 0 ? SleepPianoPolicies.shuffleSeed : seed
        for index in stride(from: order.count - 1, through: 1, by: -1) {
            state = state &* SleepPianoPolicies.lcgMultiplier &+ SleepPianoPolicies.lcgIncrement
            let pick = Int(state % UInt64(index + 1))
            order.swapAt(index, pick)
        }
        if let excluding, let first = order.first, first == excluding {
            order.swapAt(0, order.count - 1)
        }
        return order
    }
}
