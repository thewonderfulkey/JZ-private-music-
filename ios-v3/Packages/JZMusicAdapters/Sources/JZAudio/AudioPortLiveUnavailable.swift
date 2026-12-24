import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if !canImport(AVFoundation)

/// 非 Apple 平台的占位实现：只为让 SwiftPM 依赖图在 Linux 上可编译、可跑 Domain 断言。
public final class AudioPortLive: AudioPlayerPort, @unchecked Sendable {
    private let broadcaster = EventBroadcaster<AudioPlayerEvent>()
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func load(_ url: URL, at position: TimeInterval) async throws(AppFailure) {
        diagnostics?.record("audio.unavailable-platform", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func play() async {}
    public func pause() async {}
    public func stop() async {}

    public func seek(to position: TimeInterval) async -> TimeInterval { position }

    public func duration() async -> TimeInterval { 0 }

    public func events() async -> AsyncStream<AudioPlayerEvent> {
        broadcaster.stream()
    }
}

#endif
