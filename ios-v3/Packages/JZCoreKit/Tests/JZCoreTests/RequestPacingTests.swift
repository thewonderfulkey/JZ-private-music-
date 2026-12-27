import Foundation
import XCTest
@testable import JZCore

/// 可控时钟 + 记录 sleeper：`waitTurn` 的 sleeper 会推进虚拟时钟，测试无需真实等待。
private final class PacingTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: ContinuousClock.Instant
    private(set) var sleeps: [Duration] = []

    init(start: ContinuousClock.Instant = ContinuousClock.now) {
        self.current = start
    }

    func now() -> ContinuousClock.Instant {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func recordAndAdvance(_ duration: Duration) {
        lock.lock()
        sleeps.append(duration)
        current = current.advanced(by: duration)
        lock.unlock()
    }

    func advance(_ duration: Duration) {
        lock.lock()
        current = current.advanced(by: duration)
        lock.unlock()
    }

    func recordedSleeps() -> [Duration] {
        lock.lock(); defer { lock.unlock() }
        return sleeps
    }
}

final class RequestPacingTests: XCTestCase {
    func testPacingGateSpacesConsecutiveTurnsByMinInterval() async {
        let clock = PacingTestClock()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in clock.recordAndAdvance(duration) },
            now: { clock.now() })

        let first = await gate.waitTurn()
        let second = await gate.waitTurn()
        let third = await gate.waitTurn()

        XCTAssertEqual(first, .zero, "首个请求不等待")
        XCTAssertEqual(second, .seconds(2), "第二个请求排队到最小间隔槽位")
        XCTAssertEqual(third, .seconds(2), "第三个请求再隔一个最小间隔")
        let sleeps = clock.recordedSleeps()
        XCTAssertEqual(sleeps, [.seconds(2), .seconds(2)], "每个实际等待都走可注入 sleeper")
    }

    func testPacingGateDoesNotWaitAfterIdleGap() async {
        let clock = PacingTestClock()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in clock.recordAndAdvance(duration) },
            now: { clock.now() })

        _ = await gate.waitTurn()
        clock.advance(.seconds(5))
        let waited = await gate.waitTurn()

        XCTAssertEqual(waited, .zero, "空闲超过间隔后无需等待")
        let sleeps = clock.recordedSleeps()
        XCTAssertTrue(sleeps.isEmpty)
    }

    func testPacingGateQueuesConcurrentCallersInOrder() async {
        let recorder = PacingSleepRecorder()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in await recorder.record(duration) })

        async let a = gate.waitTurn()
        async let b = gate.waitTurn()
        async let c = gate.waitTurn()
        _ = await (a, b, c)

        let sleeps = await recorder.recorded().sorted()
        XCTAssertEqual(sleeps.count, 2, "并发调用按槽位排队：只有后两个需要等")
        XCTAssertEqual(sleeps.first?.timeInterval ?? 0, 2, accuracy: 0.05,
                       "第二个槽位 2s")
        XCTAssertEqual(sleeps.last?.timeInterval ?? 0, 4, accuracy: 0.05,
                       "第三个槽位 4s（不会同时发出）")
    }
}

private actor PacingSleepRecorder {
    private var sleeps: [Duration] = []
    func record(_ duration: Duration) { sleeps.append(duration) }
    func recorded() -> [Duration] { sleeps }
}
