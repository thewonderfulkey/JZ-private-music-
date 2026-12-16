import Foundation
import JZCore

/// 采集前暂停本机播放：只有正在播（`phase.isActive`）才发 `.command(.pause)`；**不自动恢复**（FR-REC-002 / FR-PLAY-014）。
public struct PlaybackRecognizePauser: RecognizePlaybackPausing {
    private let playback: any PlaybackControlling

    public init(playback: any PlaybackControlling) {
        self.playback = playback
    }

    public func pauseForRecognition() async {
        let snapshot = await playback.snapshot()
        guard snapshot.phase.isActive else { return }
        await playback.send(.command(.pause))
    }
}
