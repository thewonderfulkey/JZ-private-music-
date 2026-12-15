import Foundation
import JZCore

/// 把「真的开始播」的歌写进最近播放（FR-FAV-004）。
/// 只认 `.playing` 且同一首连续播放不重复写；暂停再继续不算新记录。
public actor RecentPlayRecorder {
    private let playback: any PlaybackControlling
    private let store: any RecentPlayRecording
    private let onRecorded: (@Sendable () -> Void)?
    private var running = false
    private var lastRecorded: TrackID?

    /// `onRecorded`：在 `recordPlay` 落盘**之后**回调（M6：通知发现页最近模块重读；不轮询）。
    public init(playback: any PlaybackControlling, store: any RecentPlayRecording,
                onRecorded: (@Sendable () -> Void)? = nil) {
        self.playback = playback
        self.store = store
        self.onRecorded = onRecorded
    }

    public func start() async {
        guard !running else { return }
        running = true
        for await state in await playback.updates() {
            await handle(state)
        }
    }

    private func handle(_ state: PlaybackState) async {
        guard state.phase == .playing, let track = state.currentItem else { return }
        guard track.id != lastRecorded else { return }
        lastRecorded = track.id
        await store.recordPlay(track)
        onRecorded?()
    }
}
