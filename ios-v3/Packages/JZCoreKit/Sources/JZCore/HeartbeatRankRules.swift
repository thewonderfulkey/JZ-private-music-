import Foundation

/// 心动模式排序纯规则（FR-HB-003/004/008；T4/T6/T9）：
/// 七项打分 + 理由优先级、统一惩罚、MMR 多样性、候选池过滤、热榜官方名次、新旧混合与冷启动。
///
/// 纪律：无 I/O、不读系统当前时间、不吞错；全部系数/阈值引用 `HeartbeatPolicies`；
/// 身份/版本只用 `IdentityEngine`/`TextFold`（G09）；热榜池只接收调用方给的官方原序（T9）。
public enum HeartbeatRanker {
    // MARK: - 打分（七项）+ 理由

    /// 七项打分：content 0.34 / seed 0.06 / artist 0.26 / known 0.12 / prior 0.08 / fresh 0.08 / searchHit 0.06。
    /// `chartRank != nil` 表示热榜池候选（理由 `.hot`，detail 为官方原序名次）。
    public static func score(track: DisplayedTrack, profile: HeartbeatProfile, seed: DisplayedTrack?,
                             downloaded: Bool, favorited: Bool, playlistName: String?,
                             priorIndex: Int, chartRank: Int? = nil) -> HeartbeatScored {
        let trackFeatures = HeartbeatProfileRules.features(track)
        let content = HeartbeatProfileRules.cosine(profile.vec, trackFeatures) * 100
        let seedSim = seed.map {
            HeartbeatProfileRules.cosine(HeartbeatProfileRules.features($0), trackFeatures) * 100
        } ?? 0
        let singer = HeartbeatProfileRules.primarySinger(track)
        let artistAffinity = min(1.0, profile.artist[singer] ?? 0) * 100

        let known: Double
        if downloaded {
            known = HeartbeatPolicies.knownDownload
        } else if favorited {
            known = HeartbeatPolicies.knownFavorite
        } else if hasPlaylistName(playlistName) {
            known = HeartbeatPolicies.knownPlaylist
        } else {
            known = 0
        }
        let prior = max(0, HeartbeatPolicies.priorBase
            - Double(max(0, priorIndex)) * HeartbeatPolicies.priorStep)
        let fresh = profile.lastPlayed[track.id] == nil ? HeartbeatPolicies.freshUnplayed : 0
        let hint = HeartbeatProfileRules.bestSearchHint(track, hints: profile.searchHints)
        let searchHit = min(1, (hint?.weight ?? 0) * HeartbeatPolicies.searchHitMultiplier) * 100

        let total = HeartbeatPolicies.weightContent * content
            + HeartbeatPolicies.weightSeed * seedSim
            + HeartbeatPolicies.weightArtist * artistAffinity
            + HeartbeatPolicies.weightKnown * known
            + HeartbeatPolicies.weightPrior * prior
            + HeartbeatPolicies.weightFresh * fresh
            + HeartbeatPolicies.weightSearchHit * searchHit
        let (reason, detail) = reason(for: track, profile: profile, seed: seed,
                                      downloaded: downloaded, favorited: favorited,
                                      playlistName: playlistName, chartRank: chartRank)
        return HeartbeatScored(track: track, score: total, reason: reason, detail: detail)
    }

    /// 理由取最强证据：热榜池（`chartRank != nil`）→ hot（官方原序名次）；
    /// 否则 download > favorite > playlist > search(≥0.12) > artist(≥35) > seed(≥70) > explore。
    public static func reason(for track: DisplayedTrack, profile: HeartbeatProfile,
                              seed: DisplayedTrack?, downloaded: Bool, favorited: Bool,
                              playlistName: String?,
                              chartRank: Int? = nil) -> (reason: RecommendationReason, detail: String) {
        if let chartRank { return (.hot, String(chartRank)) }
        let singer = HeartbeatProfileRules.primarySinger(track)
        if downloaded { return (.download, singer) }
        if favorited { return (.favorite, singer) }
        if let playlistName, !playlistName.isEmpty { return (.playlist, playlistName) }
        if let hint = HeartbeatProfileRules.bestSearchHint(track, hints: profile.searchHints),
           hint.weight >= HeartbeatPolicies.reasonSearchHintThreshold {
            return (.search, hint.keyword)
        }
        let artistAffinity = min(1.0, profile.artist[singer] ?? 0) * 100
        if artistAffinity >= HeartbeatPolicies.reasonArtistAffinityThreshold {
            return (.artist, singer)
        }
        if let seed {
            let seedSim = HeartbeatProfileRules.cosine(
                HeartbeatProfileRules.features(seed),
                HeartbeatProfileRules.features(track)
            ) * 100
            if seedSim >= HeartbeatPolicies.reasonSeedSimilarityThreshold {
                return (.seed, seed.title)
            }
        }
        return (.explore, "")
    }

    // MARK: - 惩罚（T4：全部候选通道统一应用）

    /// 乘性惩罚；0 即硬排除。
    /// - 硬 0：本会话已播 `sessionPlayed` / 已在队列 `queuedIDs` / 不感兴趣歌曲 `dislikedSongs`；
    /// - 主歌手（`context.recentArtists` 最新在最后，取 suffix(20)）：
    ///   窗口内出现 ≥3 → 0；最近 2 首都是该歌手 → 0（保证不连 3 首同歌手）；仅最近 1 首是 → ×0.30；
    /// - 不感兴趣歌手 ×0.15；近 7 天听过 ×0.15；与最近 5 首标签完全不相交 ×0.55（空 recentTags 不罚）。
    public static func penalty(track: DisplayedTrack, context: HeartbeatRankContext) -> Double {
        if context.sessionPlayed.contains(track.id) { return 0 }
        if context.queuedIDs.contains(track.id) { return 0 }
        if context.dislikedSongs.contains(track.id) { return 0 }

        let singer = HeartbeatProfileRules.primarySinger(track)
        var factor = 1.0
        if !singer.isEmpty {
            let window = Array(context.recentArtists.suffix(HeartbeatPolicies.artistWindowSize))
            let occurrences = window.filter { $0 == singer }.count
            if occurrences >= HeartbeatPolicies.sameArtistWindowLimit { return 0 }
            let tail = Array(context.recentArtists.suffix(HeartbeatPolicies.sameArtistRecentWindow))
            if tail.count == HeartbeatPolicies.sameArtistRecentWindow,
               tail.allSatisfy({ $0 == singer }) {
                return 0
            }
            if let last = context.recentArtists.last, last == singer {
                factor *= HeartbeatPolicies.sameArtistLastFactor
            }
            if context.dislikedArtists.contains(singer) {
                factor *= HeartbeatPolicies.dislikedArtistFactor
            }
        }
        if context.seen7d.contains(track.id) {
            factor *= HeartbeatPolicies.seen7dFactor
        }
        if !context.recentTags.isEmpty,
           HeartbeatProfileRules.tags(track).isDisjoint(with: context.recentTags) {
            factor *= HeartbeatPolicies.tagBreakFactor
        }
        return factor
    }

    // MARK: - 排序 / MMR 多样性

    /// 按 score 降序；同分保留原池顺序（确定性 tie-break；供 shortlist prefix(14) 前使用）。
    public static func sortedByScore(_ scored: [HeartbeatScored]) -> [HeartbeatScored] {
        scored.enumerated().sorted { lhs, rhs in
            if lhs.element.score != rhs.element.score {
                return lhs.element.score > rhs.element.score
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// MMR 多样性：逐次取 `score - 22 × max cosine(features(cand), features(recent 最近 5 首))` 最大者；
    /// 返回原 `HeartbeatScored`（不改 score）。
    public static func diversify(_ scored: [HeartbeatScored], limit: Int,
                                 recent: [DisplayedTrack]) -> [HeartbeatScored] {
        guard limit > 0 else { return [] }
        let recentFeatures = recent.suffix(HeartbeatPolicies.mmrRecentWindow)
            .map { HeartbeatProfileRules.features($0) }
        var pool = sortedByScore(scored)
        var picked: [HeartbeatScored] = []
        while picked.count < limit, !pool.isEmpty {
            var bestIndex = 0
            var bestValue = -Double.greatestFiniteMagnitude
            for (index, candidate) in pool.enumerated() {
                let candidateFeatures = HeartbeatProfileRules.features(candidate.track)
                let similarity = recentFeatures
                    .map { HeartbeatProfileRules.cosine(candidateFeatures, $0) }
                    .max() ?? 0
                let value = candidate.score - similarity * HeartbeatPolicies.mmrPenaltyPerSim
                if value > bestValue {
                    bestValue = value
                    bestIndex = index
                }
            }
            picked.append(pool.remove(at: bestIndex))
        }
        return picked
    }

    // MARK: - 候选池过滤（recall 池：studio + 同歌手上限 2 + 不邻接 + limit）

    /// 召回池过滤：只留 `IdentityEngine.classifyVersion == .studio`；同一主歌手最多 2 首且输出不邻接；保持原序。
    /// 不做 `isPlayableCandidate`/去重（调用方随后仍要过可播判定与惩罚）。
    public static func poolFilter(_ pool: [DisplayedTrack], limit: Int) -> [DisplayedTrack] {
        guard limit > 0 else { return [] }
        let ranked = pool.enumerated().map { (track: $1, rank: $0 + 1) }
        return filteredCandidates(ranked, limit: limit).map(\.track)
    }

    // MARK: - 热榜池（T9：官方原序名次，过滤前算 rank）

    /// 输入官方原序榜单：取前 `hotSourceSize`(60)，studio + 同歌手上限 2 + 不邻接；
    /// `rank` = 原输入下标 + 1（过滤前）；截断 `hotPoolLimit`(20)。
    public static func hotPool(_ chart: [DisplayedTrack]) -> [HeartbeatHotEntry] {
        let ranked = chart.prefix(HeartbeatPolicies.hotSourceSize).enumerated().map {
            (track: $1, rank: $0 + 1)
        }
        return filteredCandidates(ranked, limit: HeartbeatPolicies.hotPoolLimit).map {
            HeartbeatHotEntry(track: $0.track, rank: $0.rank)
        }
    }

    // MARK: - 旧爱池新鲜度（48h）

    /// 旧爱池资格：从未播放，或距上次播放 ≥ `oldChannelFreshnessHours`(48h)；未来时间按刚听过（不合格）。
    public static func isEligibleForOldLove(lastPlayed: Date?, now: Date) -> Bool {
        guard let lastPlayed else { return true }
        let ageHours = now.timeIntervalSince(lastPlayed) / HeartbeatPolicies.secondsPerHour
        return ageHours >= HeartbeatPolicies.oldChannelFreshnessHours
    }

    // MARK: - 私有

    private static func hasPlaylistName(_ playlistName: String?) -> Bool {
        guard let playlistName else { return false }
        return !playlistName.isEmpty
    }

    private static func filteredCandidates(_ ranked: [(track: DisplayedTrack, rank: Int)], limit: Int)
        -> [(track: DisplayedTrack, rank: Int)] {
        guard limit > 0 else { return [] }
        var picked: [(track: DisplayedTrack, rank: Int)] = []
        var singerCount: [String: Int] = [:]
        for entry in ranked {
            if picked.count >= limit { break }
            guard IdentityEngine.classifyVersion(entry.track.title) == .studio else { continue }
            let singer = HeartbeatProfileRules.primarySinger(entry.track)
            if !singer.isEmpty {
                let count = singerCount[singer, default: 0]
                if count >= HeartbeatPolicies.candidatePerArtistLimit { continue }
                if let last = picked.last,
                   HeartbeatProfileRules.primarySinger(last.track) == singer { continue }
                singerCount[singer] = count + 1
            }
            picked.append(entry)
        }
        return picked
    }
}

/// 新旧混合调度（T5：`oldShare=1/3` =「约 3 首里 1 首旧」；Bresenham，第 1 首永远新）。
public enum HeartbeatMix {
    /// 钳到设置滑杆范围（`SettingsPolicies.heartbeatOldShareRange` = 0...0.6）。
    public static func clampOldShare(_ value: Double) -> Double {
        let range = SettingsPolicies.heartbeatOldShareRange
        return min(range.upperBound, max(range.lowerBound, value))
    }

    /// 第 `position` 首（从 1 起）是否走旧爱通道：`floor(position*share) > floor((position-1)*share)`。
    public static func wantsOld(position: Int, oldShare: Double) -> Bool {
        guard position > 0 else { return false }
        let share = clampOldShare(oldShare)
        guard share > 0 else { return false }
        let before = Int((Double(position - 1) * share).rounded(.down))
        let after = Int((Double(position) * share).rounded(.down))
        return after > before
    }

    /// 前 `count` 首的新旧图案（position 1...count；测试/诊断可观测）。
    public static func oldShareSchedule(count: Int, oldShare: Double) -> [Bool] {
        guard count > 0 else { return [] }
        return (1...count).map { wantsOld(position: $0, oldShare: oldShare) }
    }
}

/// 冷启动判定（T3）：无收藏/下载/导入/有效搜索 且 已关闭播放事件 < 3 → 先热歌榜。
public enum HeartbeatColdStart {
    public static func isColdStart(_ signals: HeartbeatSignals) -> Bool {
        if !signals.downloads.isEmpty || !signals.favorites.isEmpty || !signals.imports.isEmpty {
            return false
        }
        let hasSearch = signals.searches.contains {
            !$0.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if hasSearch { return false }
        return signals.plays.count < HeartbeatPolicies.coldStartPlayThreshold
    }
}
