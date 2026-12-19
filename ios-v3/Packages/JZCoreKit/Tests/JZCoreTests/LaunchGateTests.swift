import XCTest
@testable import JZCore

private actor GateProbe {
    private(set) var resumed = 0

    func mark() { resumed += 1 }

    func value() -> Int { resumed }
}

private func waitUntilGate(timeout: Duration = .seconds(2),
                           _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    let deadline = ContinuousClock().now.advanced(by: timeout)
    while ContinuousClock().now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
}

/// M8-S1：启动就绪闸（FR-SYS-004 / FR-APP-012 冷启动）。
/// 钉住：先 mark 后 wait 立即返回；先 wait 后 mark 唤醒；多等待者全部唤醒；重复 mark 幂等；等待者不泄漏。
final class LaunchGateTests: XCTestCase {
    func testWaitAfterMarkReturnsImmediately() async {
        let gate = LaunchGate()
        await gate.markReady()
        let ready = await gate.isReady
        XCTAssertTrue(ready, "markReady 后 isReady 应为 true")

        let probe = GateProbe()
        let waiter = Task {
            await gate.waitUntilReady()
            await probe.mark()
        }
        await waiter.value
        let resumed = await probe.value()
        XCTAssertEqual(resumed, 1, "先 markReady 后 waitUntilReady 应立即返回（不挂起）")
    }

    func testWaitBeforeMarkSuspendsThenResumes() async {
        let gate = LaunchGate()
        let probe = GateProbe()
        let waiter = Task {
            await probe.mark()
            await gate.waitUntilReady()
            await probe.mark()
        }
        // 等 waiter 进入挂起（waiterCount == 1；此时只 mark 过一次 = 已开始等待）。
        let suspended = await waitUntilGate { await gate.waiterCount == 1 }
        XCTAssertTrue(suspended, "waitUntilReady 在未就绪时应挂起并登记等待者")
        let before = await probe.value()
        XCTAssertEqual(before, 1, "闸未打开前不应越过 waitUntilReady")

        await gate.markReady()
        await waiter.value
        let after = await probe.value()
        XCTAssertEqual(after, 2, "markReady 后等待者必须被唤醒并继续")
        let leaked = await gate.waiterCount
        XCTAssertEqual(leaked, 0, "唤醒后等待者应清空（不泄漏 continuation）")
    }

    func testMultipleWaitersAllResumeOnMark() async {
        let gate = LaunchGate()
        let probe = GateProbe()
        let waiters = (0..<5).map { _ in
            Task {
                await gate.waitUntilReady()
                await probe.mark()
            }
        }
        let allSuspended = await waitUntilGate { await gate.waiterCount == 5 }
        XCTAssertTrue(allSuspended, "5 个等待者都应登记")
        let none = await probe.value()
        XCTAssertEqual(none, 0, "闸未开时不应有等待者继续")

        await gate.markReady()
        for waiter in waiters { await waiter.value }
        let resumed = await probe.value()
        XCTAssertEqual(resumed, 5, "markReady 必须唤醒全部等待者")
        let leaked = await gate.waiterCount
        XCTAssertEqual(leaked, 0)
    }

    func testMarkReadyIsIdempotentAndLateWaitersStillReturn() async {
        let gate = LaunchGate()
        await gate.markReady()
        await gate.markReady()
        await gate.markReady()
        let probe = GateProbe()
        let w1 = Task { await gate.waitUntilReady(); await probe.mark() }
        let w2 = Task { await gate.waitUntilReady(); await probe.mark() }
        await w1.value
        await w2.value
        let resumed = await probe.value()
        XCTAssertEqual(resumed, 2, "重复 markReady 后再等待仍应立即返回")
        let ready = await gate.isReady
        XCTAssertTrue(ready)
        let leaked = await gate.waiterCount
        XCTAssertEqual(leaked, 0)
    }

    func testWaitersAreNotLostWhenMarkedConcurrently() async {
        let gate = LaunchGate()
        let probe = GateProbe()
        let total = 40
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<total {
                group.addTask {
                    await gate.waitUntilReady()
                    await probe.mark()
                }
            }
            group.addTask {
                // 与等待者并发打开闸：先让出几次，让部分等待者先挂起。
                for _ in 0..<8 { await Task.yield() }
                await gate.markReady()
            }
        }
        let resumed = await probe.value()
        XCTAssertEqual(resumed, total, "并发等待 + 并发 mark 时全部等待者都必须被唤醒")
        let leaked = await gate.waiterCount
        XCTAssertEqual(leaked, 0)
    }
}
