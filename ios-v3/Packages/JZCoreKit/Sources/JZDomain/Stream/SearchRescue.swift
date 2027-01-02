import Foundation
import JZCore

/// 跨平台补源：本平台全失败时，用同一个身份去其它平台找"同一条录音"。
/// 补源也必须过身份闸 + 时长差 ≤12s（D-01），不过闸的候选一律不进队列。
public struct SearchRescue: CrossPlatformRescuing {
    private let search: any SearchServing
    private let limit: Int

    public init(search: any SearchServing, limit: Int = SearchPagingPolicy.pageSize) {
        self.search = search
        self.limit = limit
    }

    public func rescueTargets(for seed: TrackSeed, before deadline: Deadline) async -> [PlaybackTarget] {
        guard deadline.remaining > .zero else { return [] }
        let keyword = seed.artists.first.map { "\(seed.title) \($0)" } ?? seed.title
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // 自动补搜不是用户搜索：不写搜索历史（S2 E7；S1 真机发现播放后历史里多出「如愿 王菲」）。
        let request = SearchRequest(text: trimmed, scope: .all, page: 1, limit: limit,
                                    recordHistory: false)
        guard let outcome = await outcome(for: request, before: deadline) else { return [] }
        let expected = seed.recordingRef
        // SearchMerge 会把同歌其它平台版本折叠进 alternates：合并 songs + alternates，
        // 否则保留行是 seed 平台时（如酷我《花海》）补源候选为 0。
        let alternates = outcome.alternates.keys.sorted { $0.key < $1.key }
            .flatMap { outcome.alternates[$0] ?? [] }
        var seen = Set<String>()
        var ranked: [(song: DisplayedTrack, order: Int, durationDelta: TimeInterval?, evidence: Int)] = []
        var order = 0
        for song in outcome.songs + alternates where song.platform != seed.platform {
            guard seen.insert(song.id.key).inserted else { continue }
            order += 1
            let candidate = song.recordingRef
            let verdict = IdentityEngine.verdict(expected, candidate,
                                                 tolerance: DurationTolerance.crossPlatformRescue)
            // T124（第二轮）：补源要两个方向都确认同一录音。源是 live、候选是 studio 时单向 verdict
            // 会放行（识曲找原唱候选的口径），但补源/缓存/下载不能拿 studio 顶 live。
            let reverse = IdentityEngine.verdict(candidate, expected,
                                                 tolerance: DurationTolerance.crossPlatformRescue)
            guard case .same(let evidence) = verdict, reverse.isSame else { continue }
            let delta: TimeInterval?
            if let want = expected.duration, let got = candidate.duration, want > 0, got > 0 {
                delta = abs(want - got)
            } else {
                delta = nil
            }
            let evidenceRank: Int
            switch evidence {
            case .exactTitle: evidenceRank = 0
            case .albumDuration: evidenceRank = 1
            case .containedTitle: evidenceRank = 2
            case .similarTitle: evidenceRank = 3
            }
            ranked.append((song, order, delta, evidenceRank))
        }
        // T47：补源候选不能只取搜索顺序第一个。先看真实时长最接近目标的（4:15 伴奏 vs 4:19.4 原曲
        // 同过 12s 闸时优先 0s 差的）；没有时长的排最后；再看身份证据强度，最后保持原顺序稳定。
        ranked.sort { lhs, rhs in
            switch (lhs.durationDelta, rhs.durationDelta) {
            case let (l?, r?) where l != r:
                return l < r
            case (nil, .some):
                return false
            case (.some, nil):
                return true
            default:
                break
            }
            if lhs.evidence != rhs.evidence { return lhs.evidence < rhs.evidence }
            return lhs.order < rhs.order
        }
        return ranked.map { PlaybackTarget(display: $0.song) }
    }

    /// 补源搜索是自动行为：受传入 deadline 约束；到点返回 nil 并取消在途搜索。
    private func outcome(for request: SearchRequest,
                         before deadline: Deadline) async -> SearchOutcome? {
        let search = self.search
        return await withTaskGroup(of: SearchOutcome?.self) { group in
            group.addTask { await search.search(request) }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return nil
                }
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
