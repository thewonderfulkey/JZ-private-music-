import Foundation

/// 识曲实时活动「何时发布、发布什么」的唯一策略（T107/T109/T131；纯函数，可测）。
///
/// 口径（T131：只在后台识别进行中显示，一轮结束就收）：
/// - App 在前台（active）一律不发（`nil`）→ App 内不显示小卡；回到 App 立即收掉活动；
/// - `idle` → `nil`；
/// - `listening/resolving` → 发布（后台识别进行中）；
/// - `result` → 发布（成功结果保留到回 App / 点播放 / 点继续识别；成功不保活麦克风）；
/// - `noMatch/failed` → **只在 45 秒后台重试窗口内发布**（`retryWindowOpen`）；窗口到期/释放后 → `nil`
///   （窗口外已经不能再后台重试，灵动岛必须收起）；T109 仍不自动续轮，窗口内由用户手动点「重试」；
/// - result 的标题/歌手与结果卡同源：有 `main` 取 `main`，没有 `main` 用 `heard` 兜底，和
///   `RecognizeResultCard` 一致。
public enum RecognizeActivityPolicy {
    public static func snapshot(for state: RecognizeActivityState,
                                appActive: Bool,
                                isFavorite: Bool = false,
                                listeningEndsAt: Double? = nil,
                                retryWindowOpen: Bool = false) -> RecognizeActivitySnapshot? {
        guard !appActive else { return nil }
        switch state {
        case .idle:
            return nil
        case .listening(let remainingSeconds, let totalSeconds):
            let total = max(0, totalSeconds)
            let remaining = min(max(0, remainingSeconds), total)
            return RecognizeActivitySnapshot(phase: .listening,
                                             remainingSeconds: remaining,
                                             totalSeconds: total,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "",
                                             listeningEndsAt: listeningEndsAt)
        case .resolving:
            return RecognizeActivitySnapshot(phase: .resolving,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "")
        case .result(let result):
            let main = result.main
            return RecognizeActivitySnapshot(phase: .result,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: main?.title ?? result.heard.title,
                                             artist: main?.artistLine ?? result.heard.artistLine,
                                             failureTitle: "",
                                             failureDetail: "",
                                             isFavorite: isFavorite)
        case .noMatch:
            guard retryWindowOpen else { return nil }
            return RecognizeActivitySnapshot(phase: .noMatch,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "")
        case .failed(let title, let detail):
            guard retryWindowOpen else { return nil }
            return RecognizeActivitySnapshot(phase: .failed,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: title,
                                             failureDetail: detail)
        }
    }

    /// 实时活动排序权重（iOS 18+ `ActivityContent.relevanceScore`）：系统在多个 App 的实时活动
    /// 之间排先后时参考它。识曲进行中（listening/resolving）最高、结果次之、停住的状态最低——
    /// 让「正在识曲」尽量压过别的 App 挂着的静态/已完成卡（Apple 不允许 App 踢掉别的 App 的活动，
    /// 只提供这个排序手段）。
    public static func relevanceScore(for phase: RecognizeActivityPhase) -> Double {
        switch phase {
        case .listening, .resolving: return 100
        case .result: return 90
        case .noMatch, .failed: return 70
        }
    }

    /// 两次快照是否属于同一份「活动内容」（决定要不要再 `Activity.update`）。
    /// listening：只看 `totalSeconds` + `listeningEndsAt`——每秒变动的 `remainingSeconds`
    /// 不算内容变化（倒计时由 Widget 的 `Text(timerInterval:)` 原生走，App 不每秒 update，
    /// 否则灵动岛每秒重绘会闪，老板 2026-12-31 报）。其它阶段整份快照相等才算没变。
    public static func hasSamePublishedContent(_ lhs: RecognizeActivitySnapshot,
                                               _ rhs: RecognizeActivitySnapshot) -> Bool {
        if lhs.phase == .listening && rhs.phase == .listening {
            return lhs.totalSeconds == rhs.totalSeconds
                && lhs.listeningEndsAt == rhs.listeningEndsAt
        }
        return lhs == rhs
    }
}

/// T131：失败/没听出后的后台重试窗口（R1）唯一规则（纯函数，可测）。
///
/// 老板 2027-01-02 口径：没听出/失败后把录音会话保活 45 秒；这 45 秒内灵动岛「重试」在后台直接再听一轮、
/// 不切 App；45 秒到点自动关麦克风并收起灵动岛（状态栏橙点亮 45 秒的代价老板已接受）。
/// 成功结果不保活麦克风（`result` 立即释放会话）。
public enum RecognizeRetryWindowPolicy {
    /// 窗口时长（秒）——唯一来源 `TimeBudget.recognizeRetryWindow`（G01：不写字面量）。
    public static var seconds: Int {
        Int(TimeBudget.recognizeRetryWindow.components.seconds)
    }

    /// 窗口按 1 秒节拍计（`RecognizePolicies.tickInterval`）：到期由引擎数满这么多跳后释放会话。
    public static var ticks: Int {
        let tick = RecognizePolicies.tickSeconds
        guard tick > 0 else { return 0 }
        return seconds / tick
    }

    /// 是否应保活音频会话等重试：只有 `noMatch/failed` 终态、音频会话仍打开、且允许
    /// （App 非前台 + 开启后台识别）才保活；`result` 不保活（成功不占麦克风）。
    public static func shouldHold(after phase: RecognizeActivityPhase,
                                  sessionActive: Bool,
                                  allowed: Bool) -> Bool {
        guard allowed, sessionActive else { return false }
        return phase == .noMatch || phase == .failed
    }
}
