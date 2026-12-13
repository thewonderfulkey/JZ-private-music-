import Foundation
import JZCore

/// 播放引擎对 Feature 暴露的最小接口：只给命令与状态快照，不给可变状态。
public protocol PlaybackControlling: Sendable {
    func snapshot() async -> PlaybackState
    func send(_ event: PlaybackEvent) async
    func updates() async -> AsyncStream<PlaybackState>
}

/// 断点快照存储（FR-PLAY-012）。
public protocol PlaybackSnapshotStoring: Sendable {
    func load() async -> PlaybackSnapshot?
    func save(_ snapshot: PlaybackSnapshot) async
    func clear() async
}

/// 播放模式持久化（FR-PLAY-002）。
public protocol PlaybackSettingsReading: Sendable {
    func playbackMode() async -> PlaybackMode
    func savePlaybackMode(_ mode: PlaybackMode) async
}
