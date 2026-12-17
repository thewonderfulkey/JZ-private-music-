import Foundation
import JZCore

/// 心动候选试流/预取桥（M7-S2）：把 `DisplayedTrack` 接到唯一取流入口 `StreamServing.resolve`。
/// 只走播放意图 `.heartbeat`：取流成功后由 `StreamEngine` 按播放链整首写播放缓存；
/// 不升档、不另建缓存目录（D-06），也不绕过 `StreamEngine` 自建取流路径。
public struct HeartbeatStreamResolver: HeartbeatStreamResolving {
    private let streams: any StreamServing

    public init(streams: any StreamServing) {
        self.streams = streams
    }

    public func resolve(_ track: DisplayedTrack, before deadline: Deadline) async -> StreamResolution {
        await streams.resolve(PlaybackTarget(display: track), intent: .heartbeat, before: deadline)
    }
}
