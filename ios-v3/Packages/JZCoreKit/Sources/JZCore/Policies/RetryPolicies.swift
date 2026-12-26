import Foundation

/// 瞬态网络失败自动重试的唯一策略（T18/T19）。
///
/// 只重试"过一会儿再试可能成功"的失败；**403/429/cancelled 永不重试**
/// （老板红线：遇限流/风控立即停，绝不换方法或再发一次）。
/// 所有时限/次数/退避都在这里与 `TimeBudget`，调用点不写数字（G01）。
public enum RetryPolicies {
    /// 自动重试次数上限：1 次（一次操作总尝试 ≤ 2）。
    public static let maxAutomaticRetries = 1
    /// 两次尝试之间的短退避。
    public static let backoff = Duration.milliseconds(200)
    /// 歌手页「显示更多」的自动重试次数上限（T34：重试 2 次 → 一次点击最多 3 次尝试）。
    /// 只用于歌手歌曲翻页这份可重入只读 GET；默认策略的 `maxAutomaticRetries = 1` 不变。
    public static let artistMoreRetries = 2
    /// 歌手页「显示更多」两次尝试之间的短退避（仍只重试瞬态；403/429/cancelled 永不重试）。
    public static let artistMoreBackoff = Duration.milliseconds(300)
    /// 剩余时间不足 `backoff + minimumAttempt` 时不再发起重试（发了也来不及）。
    public static let minimumAttempt = Duration.milliseconds(300)
    /// HTTP 408（请求超时）是唯一的可重试 4xx。
    public static let timeoutStatus = 408
    /// HTTP 5xx 服务端错误可重试。
    public static let serverErrorStatuses = 500...599

    /// 明确是 URLSession 网络层瞬态错误的 `unknown` 码（`URLSessionHTTPClient` 的映射）。
    /// 不是所有 `unknown` 都重试：业务码（如 `bili-seed-unresolved`）与风控码一律不重试。
    public static let transientUnknownCodes: Set<String> = [
        "urlsession",
        "urlerror-1001", // timedOut（已映射成 .timeout，保留兼容）
        "urlerror-1003", // cannotFindHost
        "urlerror-1004", // cannotConnectToHost
        "urlerror-1005", // networkConnectionLost
        "urlerror-1006", // dnsLookupFailed
        "urlerror-1009", // notConnectedToInternet
        "urlerror-1011", // badServerResponse
        "urlerror-1200", // secureConnectionFailed
    ]

    /// 该 HTTP 状态码是否属于瞬态失败（408 / 5xx）。
    public static func isRetryable(status: Int) -> Bool {
        status == timeoutStatus || serverErrorStatuses.contains(status)
    }

    /// 该失败是否属于瞬态失败（可自动重试）。
    public static func isRetryable(_ failure: AppFailure) -> Bool {
        switch failure {
        case .offline, .timeout, .decodeFailed:
            return true
        case .httpStatus(let status):
            return isRetryable(status: status)
        case .unknown(let code):
            return transientUnknownCodes.contains(code)
        default:
            // cancelled / 403 / 429 / noSource / 身份/占位/加密拒收 / 权限/磁盘/文件 等一律不重试。
            return false
        }
    }

    /// 生成自动重试策略：`attemptBudget` 为单次尝试的预算（总 deadline 内给重试留时间）。
    public static func policy(attemptBudget: Duration? = nil) -> RetryPolicy {
        RetryPolicy(maxRetries: maxAutomaticRetries, backoff: backoff,
                    attemptBudget: attemptBudget)
    }

    /// 歌手页「显示更多」策略（T34）：最多重试 2 次 + 短退避；只走唯一 `RetryRunner`，
    /// 403/429/cancelled 仍由 `isRetryable` 硬拒绝；总时长由调用方的 10s deadline 封顶。
    public static func artistMorePolicy(attemptBudget: Duration? = nil) -> RetryPolicy {
        RetryPolicy(maxRetries: artistMoreRetries, backoff: artistMoreBackoff,
                    attemptBudget: attemptBudget)
    }
}

/// 歌手页「显示更多」的失败可见窗口（T34）：点击后 10s 内不把手动重试摆给用户。
/// 瞬态失败由 `RetryRunner` 在同一个 `TimeBudget.artistMoreRequest` 窗口内自动重试；
/// 403/429 等不重试的硬失败也等窗口结束再显示，避免用户看到“点一下就好”的假象。
public enum ArtistMoreWindow {
    /// 距离失败文案可见还剩多久；已到/超过窗口返回 `.zero`。
    public static func remaining(elapsed: Duration,
                                 window: Duration = TimeBudget.artistMoreRequest) -> Duration {
        elapsed >= window ? .zero : window - elapsed
    }
}

/// 一次操作的重试配置（次数 / 退避 / 单次尝试预算）。
public struct RetryPolicy: Equatable, Sendable {
    public let maxRetries: Int
    public let backoff: Duration
    /// 每次尝试相对其开始时刻的预算；nil = 只受总 deadline 约束。
    public let attemptBudget: Duration?

    public init(maxRetries: Int, backoff: Duration, attemptBudget: Duration? = nil) {
        self.maxRetries = maxRetries
        self.backoff = backoff
        self.attemptBudget = attemptBudget
    }
}

/// 唯一共享的重试执行器：在总 deadline 内对瞬态失败自动重试（默认 1 次 + 短退避）。
public enum RetryRunner {
    /// 执行一次操作；只有 `RetryPolicies.isRetryable` 判为瞬态的失败才会在总 deadline 内重试。
    ///
    /// - Parameters:
    ///   - deadline: 整体绝对截止时刻；每次尝试与退避都受它约束。
    ///   - policy: 次数 / 退避 / 单次尝试预算。
    ///   - operation: 单次尝试；传入本次尝试的截止时刻（总 deadline 与 `attemptBudget` 取更早者）。
    /// - Returns: 第一次成功，或最后一次失败（含不重试的失败）。
    public static func run<T: Sendable>(
        before deadline: Deadline,
        policy: RetryPolicy,
        _ operation: @Sendable (Deadline) async -> Result<T, AppFailure>
    ) async -> Result<T, AppFailure> {
        var retries = 0
        var lastFailure: AppFailure?
        while true {
            let attemptDeadline = policy.attemptBudget
                .map { Deadline.after($0).capped(by: deadline) } ?? deadline
            guard attemptDeadline.remaining > .zero else {
                return .failure(lastFailure ?? .timeout)
            }
            let result = await operation(attemptDeadline)
            switch result {
            case .success:
                return result
            case .failure(let failure):
                lastFailure = failure
                guard retries < policy.maxRetries,
                      RetryPolicies.isRetryable(failure),
                      !Task.isCancelled,
                      deadline.remaining > policy.backoff + RetryPolicies.minimumAttempt
                else {
                    return result
                }
                retries += 1
                do {
                    try await ContinuousClock().sleep(for: policy.backoff)
                } catch {
                    return .failure(.cancelled)
                }
            }
        }
    }
}
