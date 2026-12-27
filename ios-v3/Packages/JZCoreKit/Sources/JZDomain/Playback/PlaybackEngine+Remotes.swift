import Foundation
import JZCore

extension PlaybackEngine {
    /// 先解析取流种子（普通记录即时；B 站榜行经 `TrackSeedProviding` 解析四平台 seed），
    /// 再以同一总截止时刻取流。**展示身份 `display` 原样进 `PlaybackTarget`，解析结果只进 seed**
    /// （FR-HOME-009：歌名/歌手/封面永远不会被解析结果覆盖）。
    static func resolveTarget(display: DisplayedTrack, seeds: any TrackSeedProviding,
                              streams: any StreamServing, intent: UserIntentKind,
                              deadline: Deadline) async -> StreamResolution {
        let seedResult = await seeds.seed(for: display, before: deadline)
        guard !Task.isCancelled else { return .failed(.cancelled) }
        switch seedResult {
        case .failure(let failure):
            return .failed(failure)
        case .success(let seed):
            return await streams.resolve(PlaybackTarget(display: display, seed: seed),
                                         intent: intent, before: deadline)
        }
    }

    func failure(from error: Error) -> AppFailure {
        if let failure = error as? AppFailure { return failure }
        return .unknown("audio-load")
    }

    func handleRemote(_ command: NowPlayingCommand) async {
        switch command {
        case .play: await send(.command(.play))
        case .pause: await send(.command(.pause))
        case .toggle: await send(.command(.toggle))
        case .next: await send(.command(.next))
        case .previous: await send(.command(.previous))
        case .seek(let position): await send(.command(.seek(position)))
        }
    }
}
