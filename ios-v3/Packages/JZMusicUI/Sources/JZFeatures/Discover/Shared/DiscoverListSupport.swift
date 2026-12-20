import Foundation
import JZCore

/// 详情/列表页的统一阶段：页面模型只暴露这个，视图只按它渲染（三态 + 空态）。
public enum DiscoverListPhase: Equatable, Sendable {
    case loading
    case ready
    case empty
    case failed(AppFailure)
}

/// 本页搜索的过滤口径（唯一实现）：空关键词 = 原列；否则只走 `DiscoverListSearchPolicy`。
public enum DiscoverListFilter {
    public static func filter(_ tracks: [DisplayedTrack], query: String) -> [DisplayedTrack] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return tracks }
        return tracks.filter { DiscoverListSearchPolicy.matches(track: $0, query: trimmed) }
    }
}

/// 榜单官方名次：= 接口原序的原始序号（1 起）；本页搜索只过滤显示，不改这份映射。
public enum DiscoverTrackRanks {
    public static func official(_ tracks: [DisplayedTrack]) -> [TrackID: Int] {
        var ranks: [TrackID: Int] = [:]
        for (index, track) in tracks.enumerated() where ranks[track.id] == nil {
            ranks[track.id] = index + 1
        }
        return ranks
    }
}

