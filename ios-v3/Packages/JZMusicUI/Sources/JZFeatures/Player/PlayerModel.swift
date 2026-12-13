import Foundation
import Observation
import JZCore
import JZDomain

/// 迷你播放器/播放页共用的只读状态投影：状态只来自 engine，命令只转成 engine.send。
@MainActor
@Observable
public final class PlayerModel {
    public private(set) var state: PlaybackState

    private let engine: any PlaybackControlling
    private let starter: any QueueStarting
    @ObservationIgnored private var observation: Task<Void, Never>?

    public init(engine: any PlaybackControlling, starter: any QueueStarting) {
        self.engine = engine
        self.starter = starter
        self.state = .idle()
    }

    public var current: DisplayedTrack? { state.currentItem }

    public var isPlaying: Bool { state.phase == .playing }

    public var mode: PlaybackMode { state.mode }

    public var progress: Double {
        guard state.duration > 0 else { return 0 }
        return min(max(state.position / state.duration, 0), 1)
    }

    public var positionText: String { Self.timeText(state.position) }

    public var durationText: String { Self.timeText(state.duration) }

    /// 订阅 engine 的更新流；重复调用不会重复订阅。
    public func observe() async {
        guard observation == nil else { return }
        state = await engine.snapshot()
        let updates = await engine.updates()
        observation = Task { [weak self] in
            for await next in updates {
                guard let self else { return }
                self.state = next
            }
        }
    }

    public func toggle() async {
        await engine.send(.command(.toggle))
    }

    public func next() async {
        await engine.send(.command(.next))
    }

    public func previous() async {
        await engine.send(.command(.previous))
    }

    public func seek(to position: Double) async {
        await engine.send(.command(.seek(position)))
    }

    public func cycleMode() async {
        await engine.send(.command(.setMode(state.mode.cycled)))
    }

    @discardableResult
    public func play(from visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) async -> Bool {
        await starter.play(from: visible, tapped: tapped, origin: origin)
    }

    private static func timeText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
