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
        // 再点当前正在播/暂停且已加载的这一首：只换整列队列，不重新取流/加载（T32）。
        if await engine.snapshot().canAdoptQueue(for: tapped) {
            await engine.send(.adoptQueue(queue, index: index))
        } else {
            await engine.send(.startQueue(queue, index: index, intent: .userTap))
        }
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
        // 旧版 2.4.101 口径：随机连点排除当前曲（新一轮不以正在播的这首开局）。
        // 整列仍完整进队（一首不丢）；只在洗牌后当前曲恰好在第 0 位时改从首个不同曲起播。
        let current = await engine.snapshot().currentItem?.id
        var start = 0
        if let current, queue.count > 1, queue.items.first?.id == current,
           let different = queue.items.firstIndex(where: { $0.id != current }) {
            start = different
        }
        await engine.send(.command(.setMode(.shuffle)))
        await engine.send(.startQueue(queue, index: start, intent: .userTap))
    }

    /// 播放页/队列面板里点某一首（队列已经确定，只移动当前项）。
    public func playRow(_ index: Int) async {
        await engine.send(.userTappedRow(index))
    }
}
