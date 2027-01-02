import Foundation
import JZCore

public enum SearchMerge {
    public struct Merged: Equatable, Sendable {
        public let songs: [DisplayedTrack]
        public let alternates: [TrackID: [DisplayedTrack]]
        public let mergedCount: Int
        public let dedupedCount: Int
        /// 展示用跨源封面回填（T42）；只给缺封面的保留行，不改 `songs` 里的记录。
        public let displayCoverURLs: [TrackID: String]

        public init(songs: [DisplayedTrack], alternates: [TrackID: [DisplayedTrack]],
                    mergedCount: Int, dedupedCount: Int,
                    displayCoverURLs: [TrackID: String] = [:]) {
            self.songs = songs
            self.alternates = alternates
            self.mergedCount = mergedCount
            self.dedupedCount = dedupedCount
            self.displayCoverURLs = displayCoverURLs
        }
    }

    public static func merge(results: [PlatformSearchResult], keyword: String,
                             scope: SearchScope) -> Merged {
        var candidates: [SearchCandidate] = []
        var seenIdentity = Set<String>()
        for result in results {
            for candidate in result.candidates {
                let identity = "\(candidate.platform.rawValue)_\(candidate.platformID)"
                guard seenIdentity.insert(identity).inserted else { continue }
                candidates.append(candidate)
            }
        }
        let mergedCount = candidates.count

        let filtered = candidates.filter { candidate in
            SearchScopeFilter.matches(title: candidate.title, artists: candidate.artists,
                                      album: candidate.album, scope: scope, keyword: keyword)
        }

        let inputs = filtered.map { candidate in
            SearchRankInput(title: candidate.title, artists: candidate.artists,
                            album: candidate.album, platform: candidate.platform,
                            platformIndex: candidate.platformRank)
        }
        let order = SearchRanker.sortedIndices(inputs, keyword: keyword)

        // T95：同一首歌跨平台去重时保留信息最完整的一条（有可用封面 > 有专辑 > 有时长 > 有歌手），
        // 同等完整度保持排序在前者；组的位置仍按该组排名最高的候选决定，不改变整页顺序。
        // T124（第二轮）：分组不再用自拼的 title|artist|version 字符串，逐对走唯一身份引擎；
        // 同一歌手日语/英文写法要并成一条，studio/live（含 album 现场标记）与不同歌手必须保留两条。
        // 先按歌名核心分桶（严格同录音要求歌名核心完全相等），再做身份比较，避免 O(n²) 全量转写。
        var groups: [[SearchCandidate]] = []
        var groupsByTitle: [String: [Int]] = [:]
        for index in order {
            let candidate = filtered[index]
            let ref = candidate.displayedTrack.recordingRef
            let titleKey = IdentityEngine.identityKey(ref)
            let groupIndex = groupsByTitle[titleKey]?.first { candidateGroup in
                groups[candidateGroup].contains { member in
                    SearchDedupePolicy.sameRecording(member.displayedTrack.recordingRef, ref)
                }
            }
            if let groupIndex {
                groups[groupIndex].append(candidate)
            } else {
                groups.append([candidate])
                groupsByTitle[titleKey, default: []].append(groups.count - 1)
            }
        }

        var songs: [DisplayedTrack] = []
        var alternates: [TrackID: [DisplayedTrack]] = [:]
        for members in groups {
            var bestIndex = 0
            var bestScore = completeness(members[0])
            for (index, member) in members.enumerated() where index > 0 {
                let score = completeness(member)
                if score > bestScore {
                    bestIndex = index
                    bestScore = score
                }
            }
            let kept = members[bestIndex].displayedTrack
            songs.append(kept)
            for (index, member) in members.enumerated() where index != bestIndex {
                alternates[kept.id, default: []].append(member.displayedTrack)
            }
        }

        // T42：手头已有其它平台同曲的封面，先回填给缺封面行（零额外请求；复用 CoverMatch 身份闸）。
        let displayCovers = SearchCoverBackfill.covers(songs: songs, alternates: alternates)
        return Merged(songs: songs, alternates: alternates,
                      mergedCount: mergedCount, dedupedCount: filtered.count - songs.count,
                      displayCoverURLs: displayCovers)
    }

    /// 搜索候选的信息完整度（T95）：封面、专辑、时长、歌手。
    /// 用来在同一首录音的跨平台重复行中保留更完整的一条；不猜质量、不发请求。
    private static func completeness(_ candidate: SearchCandidate) -> Int {
        var score = 0
        if CoverMatch.acceptableRemoteURL(candidate.coverURL) != nil { score += 4 }
        if !candidate.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { score += 2 }
        if candidate.duration > 0 { score += 1 }
        if candidate.artists.contains(where: {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) { score += 1 }
        return score
    }
}

public actor SearchEngine: SearchServing {
    private let adapters: [any SearchAdapting]
    private let history: (any SearchHistoryRecording)?
    private let budget: Duration

    public init(adapters: [any SearchAdapting],
                history: (any SearchHistoryRecording)? = nil,
                budget: Duration = TimeBudget.searchAllPlatforms) {
        self.adapters = adapters
        self.history = history
        self.budget = budget
    }

    public func search(_ request: SearchRequest) async -> SearchOutcome {
        let trimmed = request.trimmedText
        guard !trimmed.isEmpty, !adapters.isEmpty else {
            return emptyOutcome(for: request)
        }
        let normalized = SearchRequest(text: trimmed, scope: request.scope,
                                       page: request.page, limit: request.limit,
                                       recordHistory: request.recordHistory)
        let deadline = Deadline.after(budget)
        let results = await gather(normalized, deadline: deadline, budget: budget)
        let merged = SearchMerge.merge(results: results, keyword: trimmed, scope: request.scope)
        let statuses = orderedStatuses(results)
        // 自动补搜 / 榜单种子解析不得污染用户搜索历史（S2 E7）：只有用户主动搜索才写。
        if request.page == 1, request.recordHistory {
            await history?.recordSearch(trimmed)
        }
        let maxPage = SearchPagingPolicy.maxResults / SearchPagingPolicy.pageSize
        let hasMore = merged.songs.count >= request.limit && request.page < maxPage
        return SearchOutcome(request: normalized, songs: merged.songs,
                             platformStatus: statuses, mergedCount: merged.mergedCount,
                             dedupedCount: merged.dedupedCount, hasMore: hasMore,
                             alternates: merged.alternates,
                             displayCoverURLs: merged.displayCoverURLs)
    }

    public func suggest(_ prefix: String) async -> [Suggestion] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        // 门槛唯一源：CJK≥1 / 拉丁≥2；单拉丁字符与空白不发请求（旧版 SearchSuggestRules）。
        guard SearchSuggestionPolicy.shouldSuggest(trimmed), !adapters.isEmpty else { return [] }
        let budget = TimeBudget.suggestion
        let request = SearchRequest(text: trimmed, scope: .all, page: 1,
                                    limit: SearchPagingPolicy.suggestionLimit * 2)
        let deadline = Deadline.after(budget)
        let results = await gather(request, deadline: deadline, budget: budget)
        var seen = Set<String>()
        var out: [Suggestion] = []
        for result in results where result.failure == nil {
            for candidate in result.candidates {
                let key = IdentityEngine.identityKey(title: candidate.title)
                guard seen.insert(key).inserted else { continue }
                out.append(Suggestion(text: candidate.title,
                                      platform: candidate.platform,
                                      artistLine: candidate.artists.joined(separator: "/")))
                if out.count >= SearchPagingPolicy.suggestionLimit { return out }
            }
        }
        return out
    }

    private func emptyOutcome(for request: SearchRequest) -> SearchOutcome {
        SearchOutcome(request: request, songs: [], platformStatus: [],
                      mergedCount: 0, dedupedCount: 0, hasMore: false, alternates: [:])
    }

    private func gather(_ request: SearchRequest, deadline: Deadline,
                        budget: Duration) async -> [PlatformSearchResult] {
        await withTaskGroup(of: PlatformSearchResult.self) { group in
            for adapter in adapters {
                group.addTask {
                    await SearchEngine.race(adapter, request: request, deadline: deadline, budget: budget)
                }
            }
            var out: [PlatformSearchResult] = []
            for await result in group { out.append(result) }
            return out
        }
    }

    private static func race(_ adapter: any SearchAdapting, request: SearchRequest,
                             deadline: Deadline, budget: Duration) async -> PlatformSearchResult {
        let started = ContinuousClock().now
        let first = await withTaskGroup(of: PlatformSearchResult?.self) { group -> PlatformSearchResult? in
            group.addTask { await adapter.search(request, before: deadline) }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return nil
                }
                return nil
            }
            let winner = await group.next() ?? nil
            group.cancelAll()
            return winner
        }
        let elapsed = started.duration(to: ContinuousClock().now)
        if let first { return first }
        return PlatformSearchResult(platform: adapter.platform, candidates: [],
                                    failure: .timeout, elapsed: elapsed)
    }

    private func orderedStatuses(_ results: [PlatformSearchResult]) -> [PlatformStatus] {
        results.map { result in
            PlatformStatus(platform: result.platform,
                           resultCount: result.failure == nil ? result.candidates.count : nil,
                           failure: result.failure, elapsed: result.elapsed)
        }.sorted { lhs, rhs in order(of: lhs.platform) < order(of: rhs.platform) }
    }

    private func order(of platform: MusicPlatform) -> Int {
        switch platform {
        case .qq: return 0
        case .netease: return 1
        case .kuwo: return 2
        case .kugou: return 3
        case .local: return 4
        }
    }
}
