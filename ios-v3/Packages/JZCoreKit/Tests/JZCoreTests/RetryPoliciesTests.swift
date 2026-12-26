import Foundation
import XCTest
@testable import JZCore

private actor AttemptCounter {
    private var count = 0

    func next() -> Int {
        count += 1
        return count
    }

    func value() -> Int { count }
}

private actor AttemptDeadlineProbe {
    private var values: [Duration] = []

    func record(_ remaining: Duration) { values.append(remaining) }

    func recorded() -> [Duration] { values }
}

final class RetryPoliciesTests: XCTestCase {
    // MARK: - 判定表

    func testRetryPoliciesClassifyTransientFailures() {
        let retryable: [AppFailure] = [
            .offline, .timeout, .decodeFailed,
            .httpStatus(408), .httpStatus(500), .httpStatus(503), .httpStatus(599),
            .unknown("urlsession"), .unknown("urlerror-1001"), .unknown("urlerror-1004"),
            .unknown("urlerror-1009"), .unknown("urlerror-1011"),
        ]
        for failure in retryable {
            XCTAssertTrue(RetryPolicies.isRetryable(failure), "瞬态失败应重试：\(failure)")
        }
        for status in [408, 500, 502, 503, 599] {
            XCTAssertTrue(RetryPolicies.isRetryable(status: status), "瞬态状态应重试：\(status)")
        }
    }

    func testRetryPoliciesNeverRetryForbiddenRateLimitOrCancelled() {
        let forbidden: [AppFailure] = [
            .httpStatus(403), .httpStatus(429), .httpStatus(400), .httpStatus(404),
            .cancelled, .noSource, .identityRejected, .placeholderRejected,
            .encryptedRejected, .fakeHTTP200, .verifyFailed, .interrupted,
            .unknown("bili-seed-unresolved"), .unknown("http-response-unavailable"),
        ]
        for failure in forbidden {
            XCTAssertFalse(RetryPolicies.isRetryable(failure), "严禁重试：\(failure)")
        }
        for status in [403, 429, 400, 404, 301] {
            XCTAssertFalse(RetryPolicies.isRetryable(status: status), "严禁重试状态：\(status)")
        }
        XCTAssertEqual(RetryPolicies.maxAutomaticRetries, 1, "最多自动重试 1 次")
    }

    // MARK: - RetryRunner

    func testRetryRunnerRetriesOnceAndSucceedsWithinDeadline() async {
        let counter = AttemptCounter()
        let clock = ContinuousClock()
        let started = clock.now
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(.seconds(2)),
            policy: RetryPolicies.policy()
        ) { _ in
            let attempt = await counter.next()
            if attempt == 1 { return .failure(.httpStatus(503)) }
            return .success("ok")
        }
        let elapsed = started.duration(to: clock.now)
        XCTAssertEqual(result, .success("ok"))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 2, "首次 503 后自动重试一次成功")
        XCTAssertLessThan(elapsed, .seconds(2), "重试必须在总 deadline 内完成")
    }

    func testRetryRunnerStopsAtMaxOneRetry() async {
        let counter = AttemptCounter()
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(.seconds(5)),
            policy: RetryPolicies.policy()
        ) { _ in
            _ = await counter.next()
            return .failure(.httpStatus(503))
        }
        XCTAssertEqual(result, .failure(.httpStatus(503)))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 2, "持续 503：只自动重试 1 次（总尝试 2）")
    }

    func testRetryRunnerDoesNotRetryForbiddenRateLimitOrCancelled() async {
        let forbidden: [AppFailure] = [
            .httpStatus(403), .httpStatus(429), .cancelled,
            .unknown("bili-seed-unresolved"), .identityRejected,
        ]
        for failure in forbidden {
            let counter = AttemptCounter()
            let result: Result<String, AppFailure> = await RetryRunner.run(
                before: Deadline.after(.seconds(5)),
                policy: RetryPolicies.policy()
            ) { _ in
                _ = await counter.next()
                return .failure(failure)
            }
            XCTAssertEqual(result, .failure(failure))
            let attempts = await counter.value()
            XCTAssertEqual(attempts, 1, "不重试：\(failure)")
        }
    }

    func testRetryRunnerDoesNotRetryWhenDeadlineTooShort() async {
        let counter = AttemptCounter()
        let clock = ContinuousClock()
        let started = clock.now
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(.milliseconds(100)),
            policy: RetryPolicies.policy()
        ) { _ in
            _ = await counter.next()
            return .failure(.httpStatus(503))
        }
        let elapsed = started.duration(to: clock.now)
        XCTAssertEqual(result, .failure(.httpStatus(503)))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 1, "剩余时间不够退避+最短重试预算 → 不发起第二次")
        XCTAssertLessThan(elapsed, .milliseconds(500))
    }

    func testRetryRunnerCapsEachAttemptByAttemptBudget() async {
        let counter = AttemptCounter()
        let probe = AttemptDeadlineProbe()
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(.seconds(2)),
            policy: RetryPolicy(maxRetries: 1, backoff: .milliseconds(20),
                                attemptBudget: .milliseconds(300))
        ) { attemptDeadline in
            let attempt = await counter.next()
            await probe.record(attemptDeadline.remaining)
            if attempt == 1 { return .failure(.timeout) }
            return .success("ok")
        }
        XCTAssertEqual(result, .success("ok"))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 2)
        let remaining = await probe.recorded()
        XCTAssertEqual(remaining.count, 2)
        for value in remaining {
            XCTAssertGreaterThan(value, .zero)
            XCTAssertLessThanOrEqual(value, .milliseconds(400),
                                     "单次尝试被 attemptBudget 封顶，给重试留出时间")
        }
    }

    // MARK: - 歌手页「显示更多」策略（T25）

    func testArtistMorePolicyAllowsTwoRetriesThenSucceeds() async {
        let counter = AttemptCounter()
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(TimeBudget.artistMoreRequest),
            policy: RetryPolicies.artistMorePolicy(attemptBudget: TimeBudget.artistMoreAttempt)
        ) { _ in
            let attempt = await counter.next()
            return attempt < 3 ? .failure(.httpStatus(503)) : .success("ok")
        }
        XCTAssertEqual(result, .success("ok"))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 3, "连续两次 503 后第 3 次成功")
    }

    func testArtistMorePolicyStopsAfterTwoRetries() async {
        let counter = AttemptCounter()
        let result: Result<String, AppFailure> = await RetryRunner.run(
            before: Deadline.after(TimeBudget.artistMoreRequest),
            policy: RetryPolicies.artistMorePolicy(attemptBudget: TimeBudget.artistMoreAttempt)
        ) { _ in
            _ = await counter.next()
            return .failure(.httpStatus(503))
        }
        XCTAssertEqual(result, .failure(.httpStatus(503)))
        let attempts = await counter.value()
        XCTAssertEqual(attempts, 3, "持续 503：最多自动重试 2 次（总尝试 3）")
    }

    func testArtistMorePolicyNeverRetriesForbiddenRateLimitOrCancelled() async {
        let forbidden: [AppFailure] = [.httpStatus(403), .httpStatus(429), .cancelled]
        for failure in forbidden {
            let counter = AttemptCounter()
            let result: Result<String, AppFailure> = await RetryRunner.run(
                before: Deadline.after(TimeBudget.artistMoreRequest),
                policy: RetryPolicies.artistMorePolicy(attemptBudget: TimeBudget.artistMoreAttempt)
            ) { _ in
                _ = await counter.next()
                return .failure(failure)
            }
            XCTAssertEqual(result, .failure(failure))
            let attempts = await counter.value()
            XCTAssertEqual(attempts, 1, "绝不重试：\(failure)")
        }
    }

    func testArtistMorePolicyLeavesGlobalDefaultAtOneRetryAndFitsBudget() {
        XCTAssertEqual(RetryPolicies.maxAutomaticRetries, 1, "默认策略上限不变")
        XCTAssertEqual(RetryPolicies.policy().maxRetries, 1)
        XCTAssertEqual(RetryPolicies.artistMoreRetries, 2)
        XCTAssertEqual(RetryPolicies.artistMorePolicy().maxRetries, 2)
        XCTAssertEqual(TimeBudget.artistMoreRequest, .seconds(10))
        XCTAssertEqual(TimeBudget.artistMoreAttempt, .seconds(3))
        XCTAssertEqual(RetryPolicies.artistMoreBackoff, .milliseconds(300))
        let worst = TimeBudget.artistMoreAttempt.timeInterval * 3
            + RetryPolicies.artistMoreBackoff.timeInterval * 2
        XCTAssertLessThanOrEqual(worst, TimeBudget.artistMoreRequest.timeInterval,
                                 "3 次尝试 + 2 次退避必须在 10s 恢复窗口内完成")
    }

    // MARK: - 歌手页「显示更多」失败可见窗口（T34）

    func testArtistMoreWindowKeepsFailureHiddenForTenSeconds() {
        XCTAssertEqual(ArtistMoreWindow.remaining(elapsed: .zero,
                                                  window: TimeBudget.artistMoreRequest),
                       .seconds(10))
        XCTAssertEqual(ArtistMoreWindow.remaining(elapsed: .seconds(3),
                                                  window: TimeBudget.artistMoreRequest),
                       .seconds(7))
        XCTAssertEqual(ArtistMoreWindow.remaining(elapsed: .seconds(10),
                                                  window: TimeBudget.artistMoreRequest),
                       .zero)
        XCTAssertEqual(ArtistMoreWindow.remaining(elapsed: .seconds(12),
                                                  window: TimeBudget.artistMoreRequest),
                       .zero, "超过窗口立即显示，不再额外等待")
    }
}
