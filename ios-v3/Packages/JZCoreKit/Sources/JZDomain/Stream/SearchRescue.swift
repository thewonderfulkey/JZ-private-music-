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
        let keyword = seed.artists.first.map { "\(seed.title) \($0)" } ?? seed.title
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // 自动补搜不是用户搜索：不写搜索历史（S2 E7；S1 真机发现播放后历史里多出「如愿 王菲」）。
        let request = SearchRequest(text: trimmed, scope: .all, page: 1, limit: limit,
                                    recordHistory: false)
        let outcome = await search.search(request)
        let expected = seed.recordingRef
        var out: [PlaybackTarget] = []
        for song in outcome.songs where song.platform != seed.platform {
            let verdict = IdentityEngine.verdict(expected, song.recordingRef,
                                                 tolerance: DurationTolerance.crossPlatformRescue)
            guard verdict.isSame else { continue }
            out.append(PlaybackTarget(display: song))
        }
        return out
    }
}
