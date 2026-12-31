import ActivityKit
import Foundation
import JZCore
import JZDomain

/// 识曲实时活动适配器（T107；ActivityKit 的唯一使用点，App 目标内）。
///
/// - 唯一状态源：`RecognizeModel` 把 `RecognizeState` 映射成 `RecognizeActivitySnapshot`，
///   本适配器只负责把它写进 `Activity<RecognizeActivityAttributes>`（不另算识别状态/文案）；
/// - 已有活动 → update；没有 → request；nil → end 并清空；启动时清理残留活动；
/// - 只传文字/秒数，不带封面图；不用 App Group（App 与 Widget 编译同一份属性类型）；
/// - request 失败（系统关闭实时活动等）只记诊断，不打断识别；后续状态变化会再试。
@MainActor
final class RecognizeActivityPublisherLive: RecognitionActivityPublishing {
    private let diagnostics: (any DiagnosticsPort)?
    private let cleanup: Task<Void, Never>

    init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        cleanup = Task { @MainActor in
            for activity in Activity<RecognizeActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func publish(_ snapshot: RecognizeActivitySnapshot?) async {
        await cleanup.value
        guard let snapshot else {
            await endAll()
            return
        }
        if let activity = currentActivity() {
            await activity.update(content(for: snapshot))
            diagnostics?.record("recognize.activity:update", level: .info)
            return
        }
        do {
            let content = content(for: snapshot)
            _ = try Activity<RecognizeActivityAttributes>.request(
                attributes: RecognizeActivityAttributes(),
                content: content,
                pushType: nil)
            diagnostics?.record("recognize.activity:request", level: .info)
        } catch {
            diagnostics?.record("recognize.activity:request-failed", level: .warning)
        }
    }

    /// 实时活动内容：iOS 18+ 带 `relevanceScore`——系统在多个 App 的实时活动间排先后时优先
    /// 让「正在识曲」的卡展示（Apple 只提供排序手段，App 不能结束/踢掉别的 App 的活动）。
    private func content(for snapshot: RecognizeActivitySnapshot) -> ActivityContent<RecognizeActivitySnapshot> {
        if #available(iOS 18.0, *) {
            return ActivityContent(state: snapshot, staleDate: nil,
                                   relevanceScore: RecognizeActivityPolicy.relevanceScore(for: snapshot.phase))
        }
        return ActivityContent(state: snapshot, staleDate: nil)
    }

    /// 当前活动（同一属性类型的 live activities；通常 0 或 1 个）。
    private func currentActivity() -> Activity<RecognizeActivityAttributes>? {
        Activity<RecognizeActivityAttributes>.activities.first
    }

    private func endAll() async {
        let activities = Activity<RecognizeActivityAttributes>.activities
        guard !activities.isEmpty else { return }
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        diagnostics?.record("recognize.activity:end", level: .info)
    }
}
