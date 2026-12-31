import Foundation

/// 快捷指令（App Intents）要 App 做的事（FR-SYS-004 / FR-APP-012）。
///
/// 只传意图值：不携带队列、模型、URL 或播放器指令；回前台后由 `AppIntentRouter` 统一消费。
public enum AppIntentRequest: Hashable, Sendable {
    case playFavorites
    case startRecognition
    /// T109/T110：小卡上的手动「重试 / 继续识别」按钮（不自动续轮；只在用户点下时开新一轮）。
    case retryRecognition
    /// T110：小卡 listening/resolving 的「取消识别」（后台停止本轮）。
    case cancelRecognition
    /// T110：小卡结果上的「播放」与「收藏/已收藏」（回 App 用唯一队列/收藏入口）。
    case playRecognized
    case toggleRecognizedFavorite
    case search(String)
    case openDownloads
}

/// 进程内 Intent 信箱（actor）：AppIntents 与回前台路由之间的唯一交接点（K4/K5）。
///
/// - `post` 先入队再唤醒等待者，等待者醒来后 `takeAll()` 一定拿得到；
/// - `takeAll` 在 actor 内一次取走并清空，并发调用不会重复拿到同一条；
/// - `wakeups` 只发「有新请求」信号（不携带值），`bufferingNewest(1)` 合并连续通知；
///   订阅前的请求不会丢，由订阅后的首轮 `takeAll()` 取走（先 post 后订阅不丢）。
public actor IntentInbox {
    public static let shared = IntentInbox() // singleton-ok 唯一持有者=App 进程：AppIntent.perform 与 SwiftUI 只能通过它交接；测试用新实例

    private var pending: [AppIntentRequest] = []
    private var continuations: [UUID: AsyncStream<Void>.Continuation] = [:]
    /// 后台 Intent 的「处理完再返回」等待者（按请求类型；postAndWaitForHandling 注册，acknowledge 唤醒）。
    private var handledWaiters: [AppIntentRequest: [CheckedContinuation<Void, Never>]] = [:]

    public init() {}

    /// 入队一条请求并唤醒所有当前订阅者。
    public func post(_ request: AppIntentRequest) {
        pending.append(request)
        for continuation in continuations.values {
            continuation.yield(())
        }
    }

    /// 入队并**等消费方处理完**再返回（后台小卡 Intent 用：T109/T110）。
    ///
    /// 为什么必须等：`openAppWhenRun = false` 的 AppIntent 一返回，iOS 就会再次挂起 App；
    /// 真机 r63 复现——重试 Intent 返回时新一轮只走到 `audio.owner:acquire:recognize`，
    /// 音频会话还没激活，剩下流程被挂到回前台才继续（22:33:27 起、22:34:06 才跑）。
    /// 让 Intent 的 `perform()` 挂到 AppIntentRouter 真正开始/结束动作再返回，系统便保持 App 运行。
    public func postAndWaitForHandling(_ request: AppIntentRequest) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            handledWaiters[request, default: []].append(continuation)
            pending.append(request)
            for wakeup in continuations.values {
                wakeup.yield(())
            }
        }
    }

    /// 消费方（`AppIntentRouter`）处理完一条请求后调用：唤醒等待该请求的后台 Intent。
    public func acknowledge(_ request: AppIntentRequest) {
        guard let waiters = handledWaiters.removeValue(forKey: request) else { return }
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// 原子取走并清空当前所有请求（FIFO）。
    public func takeAll() -> [AppIntentRequest] {
        let taken = pending
        pending.removeAll()
        return taken
    }

    public func clear() {
        pending.removeAll()
    }

    public func pendingCount() -> Int {
        pending.count
    }

    /// 订阅「有新请求」唤醒信号。流结束时自动注销 continuation（不泄漏）。
    public func wakeups() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(
            bufferingPolicy: .bufferingNewest(1))
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeWakeup(id) }
        }
        return stream
    }

    /// 当前仍有效的 wakeup 订阅数（只读；测试用来钉住 continuation 注销，不参与业务判断）。
    var wakeupSubscriberCount: Int {
        continuations.count
    }

    private func removeWakeup(_ id: UUID) {
        continuations[id] = nil
    }
}
