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
    func testPacingGateSpacesConsecutiveTurnsByMinInterval() async throws {
        let clock = PacingTestClock()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in clock.recordAndAdvance(duration) },
            now: { clock.now() })

        let first = try await gate.waitTurn()
        let second = try await gate.waitTurn()
        let third = try await gate.waitTurn()

        XCTAssertEqual(first, .zero, "首个请求不等待")
        XCTAssertEqual(second, .seconds(2), "第二个请求排队到最小间隔槽位")
        XCTAssertEqual(third, .seconds(2), "第三个请求再隔一个最小间隔")
        let sleeps = clock.recordedSleeps()
        XCTAssertEqual(sleeps, [.seconds(2), .seconds(2)], "每个实际等待都走可注入 sleeper")
    }

    func testPacingGateDoesNotWaitAfterIdleGap() async throws {
        let clock = PacingTestClock()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in clock.recordAndAdvance(duration) },
            now: { clock.now() })

        _ = try await gate.waitTurn()
        clock.advance(.seconds(5))
        let waited = try await gate.waitTurn()

        XCTAssertEqual(waited, .zero, "空闲超过间隔后无需等待")
        let sleeps = clock.recordedSleeps()
        XCTAssertTrue(sleeps.isEmpty)
    }

    func testPacingGateQueuesConcurrentCallersInOrder() async throws {
        let recorder = PacingSleepRecorder()
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { duration in await recorder.record(duration) })

        async let a = gate.waitTurn()
        async let b = gate.waitTurn()
        async let c = gate.waitTurn()
        _ = try await (a, b, c)

        let sleeps = await recorder.recorded().sorted()
        XCTAssertEqual(sleeps.count, 2, "并发调用按槽位排队：只有后两个需要等")
        XCTAssertEqual(sleeps.first?.timeInterval ?? 0, 2, accuracy: 0.05,
                       "第二个槽位 2s")
        XCTAssertEqual(sleeps.last?.timeInterval ?? 0, 4, accuracy: 0.05,
                       "第三个槽位 4s（不会同时发出）")
    }

    /// G03 回归：等待被取消时必须把错误抛回调用方（不能吞掉后照常发请求）。
    func testPacingGatePropagatesCancellation() async throws {
        let gate = RequestPacingGate(
            minInterval: .seconds(2),
            sleeper: { _ in throw CancellationError() })

        let first = try await gate.waitTurn()
        XCTAssertEqual(first, .zero, "首个槽位不等待，也不会被取消影响")
        do {
            _ = try await gate.waitTurn()
            XCTFail("第二个槽位等待被取消时必须抛出")
        } catch {
            XCTAssertTrue(error is CancellationError, "取消错误应原样抛回")
        }
    }
}

private actor PacingSleepRecorder {
    private var sleeps: [Duration] = []
    func record(_ duration: Duration) { sleeps.append(duration) }
    func recorded() -> [Duration] { sleeps }
}
