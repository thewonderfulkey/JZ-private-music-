import Foundation
import JZCore

/// 候选池（与 `HeartbeatChannel` 一一对应；诊断/测试按池判通道）。
enum CandidatePool: String, Sendable {
    case recall
    case oldLove
    case playlist
    case hot
    case library

    var channel: HeartbeatChannel {
        switch self {
        case .recall: return .recall
        case .oldLove: return .oldLove
        case .playlist: return .playlist
        case .hot: return .hot
        case .library: return .library
        }
    }
}

// 心动引擎：五个候选池的统一构建（全部过 isPlayableCandidate + 硬排除 + penalty，T4 全通道）。
extension HeartbeatEngine {
    /// 按池生成候选：硬排除（会话已播 ∪ 队列 ∪ 不感兴趣 ∪ upcoming）→ 可播/新鲜度 → score + penalty → 降序。
    func candidates(for pool: CandidatePool, profile: HeartbeatProfile, signals: HeartbeatSignals,
                    now: Date, excluded: Set<TrackID>, context: HeartbeatRankContext,
                    deadline: Deadline, generation: UInt64) async -> [HeartbeatScored] {
        switch pool {
        case .recall:
            return await recallCandidates(profile: profile, signals: signals, excluded: excluded,
                                          context: context, deadline: deadline,
                                          generation: generation)
        case .oldLove:
            return oldLoveCandidates(profile: profile, signals: signals, now: now,
                                     excluded: excluded, context: context)
        case .playlist:
            return playlistCandidates(profile: profile, signals: signals, now: now,
                                      excluded: excluded, context: context)
        case .hot:
            return await hotCandidates(profile: profile, signals: signals, now: now,
                                       excluded: excluded, context: context,
                                       generation: generation)
        case .library:
            return libraryCandidates(profile: profile, signals: signals,
                                     excluded: excluded, context: context)
        }
    }

    /// 统一打分 + 全通道惩罚（T4）：候选自身 downloaded/favorited/playlist 命中一律按 TrackID（见 `HeartbeatSignals`）。
    /// `score` 已含七项与理由；`bonus` 只给旧爱池的 staleness；`factor` 为 `penalty`（0 = 硬排除）。
    func ranked(_ track: DisplayedTrack, profile: HeartbeatProfile, signals: HeartbeatSignals,
                playlistName: String?, priorIndex: Int, chartRank: Int? = nil,
                context: HeartbeatRankContext, bonus: Double = 0) -> HeartbeatScored? {
        guard HeartbeatProfileRules.isPlayableCandidate(track) else { return nil }
        let base = HeartbeatRanker.score(track: track, profile: profile, seed: seed,
                                         downloaded: signals.downloadedIDs.contains(track.id),
                                         favorited: signals.favoriteIDs.contains(track.id),
                                         playlistName: playlistName,
                                         priorIndex: priorIndex, chartRank: chartRank)
        let factor = HeartbeatRanker.penalty(track: track, context: context)
        guard factor > 0 else { return nil }
        return HeartbeatScored(track: track, score: (base.score + bonus) * factor,
                               reason: base.reason, detail: base.detail)
    }

    // MARK: - recall（画像召回：topArtists + 种子歌手 + 搜索词，并发查询按查询顺序收池）

    func recallCandidates(profile: HeartbeatProfile, signals: HeartbeatSignals,
                          excluded: Set<TrackID>, context: HeartbeatRankContext,
                          deadline: Deadline, generation: UInt64) async -> [HeartbeatScored] {
        let queries = recallQueries(profile: profile, signals: signals)
        guard !queries.isEmpty else { return [] }
        let search = self.search
        var results = [[DisplayedTrack]](repeating: [], count: queries.count)
        await withTaskGroup(of: (Int, [DisplayedTrack]).self) { group in
            for (index, query) in queries.enumerated() {
                group.addTask {
                    let request = SearchRequest(text: query, scope: .all, page: 1,
                                                limit: HeartbeatPolicies.recallSearchLimit,
                                                recordHistory: false)
                    let outcome = await search.search(request)
                    return (index, outcome.songs)
                }
            }
            for await (index, songs) in group {
                if index >= 0, index < results.count { results[index] = songs }
            }
        }
        guard isActive, planGeneration == generation, !Task.isCancelled else { return [] }
        let raw = results.flatMap { $0 }
        guard !raw.isEmpty else { return [] }
        // 版本/同歌手上限/不邻接由纯逻辑 poolFilter 唯一负责；收集顺序按查询顺序固定，priorIndex 确定。
        let filtered = HeartbeatRanker.poolFilter(raw, limit: HeartbeatPolicies.recallPoolLimit)
        var scored: [HeartbeatScored] = []
        for (index, track) in filtered.enumerated() {
            guard !excluded.contains(track.id) else { continue }
            if let item = ranked(track, profile: profile, signals: signals, playlistName: nil,
                                 priorIndex: index, context: context) {
                scored.append(item)
            }
        }
        return HeartbeatRanker.sortedByScore(scored)
    }

    /// 召回查询词：topArtists（≤4；为空且有 seed 时先加 seed 主歌手）+ 搜索历史第一条 2..12 无空白；
    /// 去重后取前 3（`recallQueryLimit`）。
    func recallQueries(profile: HeartbeatProfile, signals: HeartbeatSignals) -> [String] {
        var queries: [String] = []
        if profile.topArtists.isEmpty, let seed {
            let singer = HeartbeatProfileRules.primarySinger(seed)
            if !singer.isEmpty { queries.append(singer) }
        }
        queries.append(contentsOf: profile.topArtists.prefix(HeartbeatPolicies.topArtistLimit))
        if let hint = signals.searches.first(where: { entry in
            let trimmed = entry.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= HeartbeatPolicies.keywordMinLength,
                  trimmed.count <= HeartbeatPolicies.keywordMaxLength else { return false }
            return trimmed.rangeOfCharacter(from: .whitespaces) == nil
        }) {
            queries.append(hint.keyword.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        var unique: [String] = []
        for query in queries {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !unique.contains(trimmed) else { continue }
            unique.append(trimmed)
        }
        return Array(unique.prefix(HeartbeatPolicies.recallQueryLimit))
    }

    // MARK: - oldLove（收藏 ∪ 下载；48h 内听过跳过；staleness 加分）

    func oldLoveCandidates(profile: HeartbeatProfile, signals: HeartbeatSignals, now: Date,
                           excluded: Set<TrackID>, context: HeartbeatRankContext) -> [HeartbeatScored] {
        var seen = Set<TrackID>()
        var scored: [HeartbeatScored] = []
        for dated in signals.favorites + signals.downloads {
            let track = dated.track
            guard seen.insert(track.id).inserted else { continue }
            guard !excluded.contains(track.id) else { continue }
            let lastPlayed = profile.lastPlayed[track.id]
            guard HeartbeatRanker.isEligibleForOldLove(lastPlayed: lastPlayed, now: now) else { continue }
            let bonus = HeartbeatProfileRules.stalenessBonus(lastPlayed: lastPlayed, now: now)
            if let item = ranked(track, profile: profile, signals: signals, playlistName: nil,
                                 priorIndex: 0, context: context, bonus: bonus) {
                scored.append(item)
            }
        }
        return HeartbeatRanker.sortedByScore(scored)
    }

    // MARK: - playlist（导入歌单；跨歌单按 TrackID 去重，首见歌单名保留；48h 内听过跳过）

    func playlistCandidates(profile: HeartbeatProfile, signals: HeartbeatSignals, now: Date,
                            excluded: Set<TrackID>, context: HeartbeatRankContext) -> [HeartbeatScored] {
        var seen = Set<TrackID>()
        var scored: [HeartbeatScored] = []
        for imported in signals.imports {
            let track = imported.track
            guard seen.insert(track.id).inserted else { continue }
            guard !excluded.contains(track.id) else { continue }
            let lastPlayed = profile.lastPlayed[track.id]
            guard HeartbeatRanker.isEligibleForOldLove(lastPlayed: lastPlayed, now: now) else { continue }
            if let item = ranked(track, profile: profile, signals: signals,
                                 playlistName: imported.playlistName, priorIndex: 0,
                                 context: context) {
                scored.append(item)
            }
        }
        return HeartbeatRanker.sortedByScore(scored)
    }

    // MARK: - hot（热歌榜：官方原序名次 T9；7 天内听过跳过；只经 loadChartSongs(force:false)）

    func hotCandidates(profile: HeartbeatProfile, signals: HeartbeatSignals, now: Date,
                       excluded: Set<TrackID>, context: HeartbeatRankContext,
                       generation: UInt64) async -> [HeartbeatScored] {
        let chart: [DisplayedTrack]
        switch await hot.loadChartSongs(force: false) {
        case .success(let songs):
            chart = songs
        case .failure:
            return []
        }
        guard isActive, planGeneration == generation, !Task.isCancelled else { return [] }
        guard !chart.isEmpty else { return [] }
        let entries = HeartbeatRanker.hotPool(chart)
        var scored: [HeartbeatScored] = []
        for entry in entries {
            let track = entry.track
            guard !excluded.contains(track.id) else { continue }
            // 热榜：7 天内听过跳过（D-05 口径；不硬排除永久听过）。
            if let last = profile.lastPlayed[track.id],
               now.timeIntervalSince(last) < HeartbeatPolicies.hotFreshnessDays * HeartbeatPolicies.secondsPerDay {
                continue
            }
            if let item = ranked(track, profile: profile, signals: signals, playlistName: nil,
                                 priorIndex: entry.rank - 1, chartRank: entry.rank,
                                 context: context) {
                scored.append(item)
            }
        }
        return HeartbeatRanker.sortedByScore(scored)
    }

    // MARK: - library（兜底：收藏 ∪ 下载 ∪ 本会话最近；允许重播听过的）

    /// 资料库兜底：排除 current/queue/disliked/session（`excluded`）；不按 48h/7d 跳过（可重播听过的）。
    /// 顺序：最久没听的在前（从未听过视为最久）；统一 `score` + `penalty`（T4 全通道，理由诚实）。
    func libraryCandidates(profile: HeartbeatProfile, signals: HeartbeatSignals,
                           excluded: Set<TrackID>, context: HeartbeatRankContext) -> [HeartbeatScored] {
        var seen = Set<TrackID>()
        var pool: [DisplayedTrack] = []
        let candidates = signals.favorites.map(\.track) + signals.downloads.map(\.track) + recentTracks
        for track in candidates {
            guard seen.insert(track.id).inserted else { continue }
            guard !excluded.contains(track.id) else { continue }
            guard HeartbeatProfileRules.isPlayableCandidate(track) else { continue }
            pool.append(track)
        }
        guard !pool.isEmpty else { return [] }
        let ordered = pool.enumerated().sorted { lhs, rhs in
            let left = profile.lastPlayed[lhs.element.id] ?? .distantPast
            let right = profile.lastPlayed[rhs.element.id] ?? .distantPast
            if left != right { return left < right }
            return lhs.offset < rhs.offset
        }.map(\.element)
        var scored: [HeartbeatScored] = []
        for (index, track) in ordered.enumerated() {
            if let item = ranked(track, profile: profile, signals: signals, playlistName: nil,
                                 priorIndex: index, context: context) {
                scored.append(item)
            }
        }
        return HeartbeatRanker.sortedByScore(scored)
    }
}
