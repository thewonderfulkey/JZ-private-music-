import Foundation
import JZCore

/// 起播唯一入口（D4）：Feature 层只能调它，`tapped` 不在可见列里就返回 false，
/// 绝不退回"只播这一首"（FR-PLAY-003 三次复发的根因）。
public actor QueueStarter: QueueStarting {
    private let engine: any PlaybackControlling
    private var shuffleSeed: UInt64 = 0

    public init(engine: any PlaybackControlling) {
        self.engine = engine
    }

    @discardableResult
    public func play(from visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) async -> Bool {
        guard let queue = QueueFactory.make(visible: visible, tapped: tapped, origin: origin),
              let index = queue.index(of: tapped) else { return false }
        await engine.send(.startQueue(queue, index: index, intent: .userTap))
        return true
    }

    public func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        guard let queue = QueueFactory.all(visible, origin: origin) else { return }
        await engine.send(.startQueue(queue, index: 0, intent: .userTap))
    }

    public func shuffleAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        shuffleSeed &+= 1
        guard let queue = QueueFactory.shuffled(visible, origin: origin, seed: shuffleSeed) else {
            return
        }
        await engine.send(.command(.setMode(.shuffle)))
        await engine.send(.startQueue(queue, index: 0, intent: .userTap))
    }

    /// 播放页/队列面板里点某一首（队列已经确定，只移动当前项）。
    public func playRow(_ index: Int) async {
        await engine.send(.userTappedRow(index))
    }

    public func append(_ items: [DisplayedTrack]) async {
        let state = await engine.snapshot()
        guard let queue = state.queue else { return }
        let merged = QueueFactory.appended(queue, with: items)
        await engine.send(.startQueue(merged, index: state.index, intent: state.startIntent))
    }
}
