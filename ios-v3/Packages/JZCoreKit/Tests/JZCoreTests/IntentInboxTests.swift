import XCTest
@testable import JZCore

/// 线程安全布尔盒：判断后台 Intent 的 Task 是否已经返回（postAndWaitForHandling 的放行时机）。
private final class FlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false

    func set() {
        lock.lock()
        stored = true
        lock.unlock()
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}

private actor SignalProbe {
    private(set) var count = 0

    func increment() { count += 1 }

    func value() -> Int { count }
}

private func waitUntil(timeout: Duration = .seconds(2),
                       _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    let deadline = ContinuousClock().now.advanced(by: timeout)
    while ContinuousClock().now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
}

final class IntentInboxTests: XCTestCase {
    private func waitForSubscribers(_ inbox: IntentInbox, count: Int) async -> Bool {
        await waitUntil { await inbox.wakeupSubscriberCount == count }
    }

    // MARK: - 基础队列语义

    func testPostAppendsInFIFOOrderAndTakeAllEmptiesAtomically() async {
        let inbox = IntentInbox()
        let initiallyEmpty = await inbox.takeAll()
        XCTAssertTrue(initiallyEmpty.isEmpty, "新信箱应为空")

        await inbox.post(.playFavorites)
        await inbox.post(.startRecognition)
        await inbox.post(.search("晴天"))
        await inbox.post(.openDownloads)

        let before = await inbox.pendingCount()
        XCTAssertEqual(before, 4, "post 后 pendingCount 应为 4")

        let taken = await inbox.takeAll()
        XCTAssertEqual(taken, [.playFavorites, .startRecognition, .search("晴天"), .openDownloads],
                       "takeAll 必须按 FIFO 返回全部请求")
        let after = await inbox.pendingCount()
        XCTAssertEqual(after, 0, "takeAll 必须清空")
        let second = await inbox.takeAll()
        XCTAssertTrue(second.isEmpty, "takeAll 第二次应为空，不重复给")
    }

    func testClearDropsPendingRequestsButKeepsInboxUsable() async {
        let inbox = IntentInbox()
        await inbox.post(.playFavorites)
        await inbox.post(.search("稻香"))
        let before = await inbox.pendingCount()
        XCTAssertEqual(before, 2)

        await inbox.clear()
        let afterClear = await inbox.pendingCount()
        XCTAssertEqual(afterClear, 0, "clear 后 pendingCount 应为 0")
        let taken = await inbox.takeAll()
        XCTAssertTrue(taken.isEmpty, "clear 后 takeAll 应为空")

        await inbox.post(.openDownloads)
        let takenAfter = await inbox.takeAll()
        XCTAssertEqual(takenAfter, [.openDownloads], "clear 后信箱仍应可用")
    }

    func testRequestPayloadsAndEquality() {
        XCTAssertEqual(AppIntentRequest.search("晴天"), .search("晴天"))
        XCTAssertNotEqual(AppIntentRequest.search("晴天"), .search("稻香"))
        XCTAssertNotEqual(AppIntentRequest.playFavorites, .openDownloads)
        XCTAssertNotEqual(AppIntentRequest.startRecognition, .openDownloads)
    }

    // MARK: - wakeups

    func testPostWakesSubscriberAndTakeAllDeliversRequest() async {
        let inbox = IntentInbox()
        let stream = await inbox.wakeups()
        let probe = SignalProbe()
        let consumer = Task {
            for await _ in stream {
                await probe.increment()
                break
            }
        }
        await inbox.post(.search("晴天"))
        let woke = await waitUntil { await probe.value() == 1 }
        XCTAssertTrue(woke, "post 后应唤醒 wakeup 订阅者")

        let taken = await inbox.takeAll()
        XCTAssertEqual(taken, [.search("晴天")], "被唤醒后 takeAll 应拿到刚 post 的请求")
        consumer.cancel()
        await consumer.value
    }

    func testPostBeforeSubscribeIsNotLostByFirstTakeAll() async {
        let inbox = IntentInbox()
        await inbox.post(.playFavorites)
        await inbox.post(.search("晴天"))

        // 先 post 后订阅：历史请求由首轮 takeAll 取走（wakeup 只发新信号，不补发历史）。
        let stream = await inbox.wakeups()
        let taken = await inbox.takeAll()
        XCTAssertEqual(taken, [.playFavorites, .search("晴天")],
                       "先 post 后订阅时 takeAll 必须取到全部请求")

        let probe = SignalProbe()
        let consumer = Task {
            for await _ in stream {
                await probe.increment()
                break
            }
        }
        await inbox.post(.openDownloads)
        let woke = await waitUntil { await probe.value() == 1 }
        XCTAssertTrue(woke, "订阅后的新请求必须触发 wakeup")
        let later = await inbox.takeAll()
        XCTAssertEqual(later, [.openDownloads])
        consumer.cancel()
        await consumer.value
    }

    func testEverySubscriberReceivesWakeupAndCancellationUnregisters() async {
        let inbox = IntentInbox()
        let streamA = await inbox.wakeups()
        let streamB = await inbox.wakeups()
        let subscribers = await inbox.wakeupSubscriberCount
        XCTAssertEqual(subscribers, 2, "两个订阅应登记两个 continuation")

        let probeA = SignalProbe()
        let probeB = SignalProbe()
        let taskA = Task { for await _ in streamA { await probeA.increment() } }
        let taskB = Task { for await _ in streamB { await probeB.increment() } }

        await inbox.post(.startRecognition)
        let wokeA = await waitUntil { await probeA.value() == 1 }
        let wokeB = await waitUntil { await probeB.value() == 1 }
        XCTAssertTrue(wokeA, "订阅者 A 应收到 wakeup")
        XCTAssertTrue(wokeB, "订阅者 B 应收到 wakeup")

        taskA.cancel()
        taskB.cancel()
        await taskA.value
        await taskB.value
        let released = await waitForSubscribers(inbox, count: 0)
        XCTAssertTrue(released, "取消订阅后 wakeup continuation 必须注销（不泄漏）")
    }

    func testWakeupContinuationIsReleasedWhenConsumerCancels() async {
        let inbox = IntentInbox()
        let stream = await inbox.wakeups()
        let created = await inbox.wakeupSubscriberCount
        XCTAssertEqual(created, 1)

        let probe = SignalProbe()
        let consumer = Task {
            await probe.increment()
            for await _ in stream { await probe.increment() }
        }
        let started = await waitUntil { await probe.value() == 1 }
        XCTAssertTrue(started, "订阅者任务应启动")
        await inbox.post(.openDownloads)
        let received = await waitUntil { await probe.value() == 2 }
        XCTAssertTrue(received, "消费中的订阅者应收到 wakeup")

        consumer.cancel()
        await consumer.value
        let released = await waitForSubscribers(inbox, count: 0)
        XCTAssertTrue(released, "wakeup 流被取消后 continuation 未注销（泄漏）")
    }

    // MARK: - 并发

    func testPostAndWaitForHandlingReturnsOnlyAfterAcknowledge() async {
        let inbox = IntentInbox()
        let flag = FlagBox()
        let waiter = Task {
            await inbox.postAndWaitForHandling(.retryRecognition)
            flag.set()
        }
        // 50ms 内必须仍未返回（未 acknowledge），且请求已入队。
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertFalse(flag.value, "acknowledge 之前后台 Intent 不得返回")
        let pendingBefore = await inbox.pendingCount()
        XCTAssertEqual(pendingBefore, 1, "postAndWaitForHandling 也要把请求入队")
        let taken = await inbox.takeAll()
        XCTAssertEqual(taken, [.retryRecognition])
        // 后台 Intent 在消费方 acknowledge 之前不得返回（否则系统挂起 App，音频会话来不及激活）。
        await inbox.acknowledge(.retryRecognition)
        await waiter.value
        XCTAssertTrue(flag.value, "acknowledge 后后台 Intent 才返回")
        let pendingAfter = await inbox.pendingCount()
        XCTAssertEqual(pendingAfter, 0)
    }

    func testAcknowledgeWithoutWaiterIsNoOp() async {
        let inbox = IntentInbox()
        await inbox.post(.retryRecognition)
        await inbox.acknowledge(.retryRecognition)
        await inbox.acknowledge(.cancelRecognition)
        let taken = await inbox.takeAll()
        XCTAssertEqual(taken, [.retryRecognition])
        let pending = await inbox.pendingCount()
        XCTAssertEqual(pending, 0)
    }

    func testConcurrentPostsAreAllDeliveredExactlyOnce() async {
        let inbox = IntentInbox()
        let total = 120
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<total {
                group.addTask {
                    await inbox.post(.search("歌\(index)"))
                }
            }
        }
        let taken = await inbox.takeAll()
        XCTAssertEqual(taken.count, total, "并发 post 不应丢请求")
        let keywords = taken.compactMap { request -> String? in
            if case .search(let keyword) = request { return keyword }
            return nil
        }
        XCTAssertEqual(keywords.count, total, "并发 post 的请求应全是 search")
        XCTAssertEqual(Set(keywords).count, total, "并发 post 不应重复")
        let pending = await inbox.pendingCount()
        XCTAssertEqual(pending, 0)
    }

    func testConcurrentTakeAllIsAtomicAndNeverDuplicates() async {
        let inbox = IntentInbox()
        let total = 80
        for index in 0..<total {
            await inbox.post(.search("歌\(index)"))
        }
        let batches = await withTaskGroup(of: [AppIntentRequest].self) { group -> [[AppIntentRequest]] in
            for _ in 0..<8 {
                group.addTask { await inbox.takeAll() }
            }
            var collected: [[AppIntentRequest]] = []
            for await batch in group {
                collected.append(batch)
            }
            return collected
        }
        let all = batches.flatMap { $0 }
        XCTAssertEqual(all.count, total, "并发 takeAll 合计应恰好取走全部请求（不丢不重）")
        let keywords = all.compactMap { request -> String? in
            if case .search(let keyword) = request { return keyword }
            return nil
        }
        XCTAssertEqual(Set(keywords).count, total, "并发 takeAll 不应把同一条给两个调用方")
        let pending = await inbox.pendingCount()
        XCTAssertEqual(pending, 0)
    }

    func testConcurrentPostAndTakeAllLoseNothing() async {
        let inbox = IntentInbox()
        let total = 60
        let taken = await withTaskGroup(of: [AppIntentRequest].self) { group -> [AppIntentRequest] in
            for index in 0..<total {
                group.addTask {
                    await inbox.post(.search("并发\(index)"))
                    return []
                }
            }
            for _ in 0..<3 {
                group.addTask {
                    await inbox.takeAll()
                }
            }
            var collected: [AppIntentRequest] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }
        let remaining = await inbox.takeAll()
        let all = taken + remaining
        XCTAssertEqual(all.count, total, "并发 post 与 takeAll 交错时不应丢请求")
        let keywords = all.compactMap { request -> String? in
            if case .search(let keyword) = request { return keyword }
            return nil
        }
        XCTAssertEqual(Set(keywords).count, total, "并发 post 与 takeAll 交错时不应重复")
    }
}
