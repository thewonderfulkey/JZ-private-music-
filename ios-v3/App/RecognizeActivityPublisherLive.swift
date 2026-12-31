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
    /// 上一次发布的阶段：T115 只在「刚到 result」这一次更新带提醒（自动弹出灵动岛），不重复响。
    private var lastPublishedPhase: RecognizeActivityPhase?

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
            lastPublishedPhase = nil
            return
        }
        let alert = alertConfiguration(for: snapshot)
        lastPublishedPhase = snapshot.phase
        if let activity = currentActivity() {
            if let alert {
                await activity.update(content(for: snapshot), alertConfiguration: alert)
            } else {
                await activity.update(content(for: snapshot))
            }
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

    /// T115：识别出结果的那一次更新带 `AlertConfiguration`，让系统自动把灵动岛弹开显示歌名
    /// （老板：不能要求长按——点灵动岛会回 App 打断别的 App 播放）。只在「刚到 result」时提醒一次。
    private func alertConfiguration(for snapshot: RecognizeActivitySnapshot) -> AlertConfiguration? {
        guard snapshot.phase == .result, lastPublishedPhase != .result else { return nil }
        let bodyText: String
        if snapshot.title.isEmpty {
            bodyText = RecognizeCopy.resultTitle
        } else if snapshot.artist.isEmpty {
            bodyText = snapshot.title
        } else {
            bodyText = "\(snapshot.title) · \(snapshot.artist)"
        }
        return AlertConfiguration(
            title: LocalizedStringResource(stringLiteral: RecognizeCopy.resultTitle),
            body: LocalizedStringResource(stringLiteral: bodyText),
            sound: .default)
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
