import AppIntents
import Foundation
import JZCore

/// 快捷指令/小卡动作（FR-SYS-004 / FR-APP-012 / T109）。
///
/// 铁律：Intent 本身**不执行**任何动作 —— 不碰播放器、模型、路由、网络、文件；
/// 只把"要做什么"投进 `IntentInbox`，再由 `AppIntentRouter` 统一消费（G28 R1 守这条）。
/// 前 3 个快捷指令 `openAppWhenRun = true` 先回前台；小卡后台动作 `RetryRecognitionIntent`
///（`LiveActivityIntent + AudioRecordingIntent`）与 `CancelRecognitionIntent`（`LiveActivityIntent`）
/// 采用 `openAppWhenRun = false`（T109/T110：点小卡上的「重试/继续识别/取消识别」不弹回 App）。
/// 小卡上的「播放/收藏」仍走 `openAppWhenRun = true` 回 App 的唯一播放/收藏入口（G28 白名单）。
struct PlayFavoritesIntent: AppIntent {
    static var title: LocalizedStringResource = "播放我的收藏"
    static var description: IntentDescription? = IntentDescription("从收藏里随机起播")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.playFavorites)
        return .result()
    }
}

struct StartRecognitionIntent: AppIntent {
    static var title: LocalizedStringResource = "听歌识曲"
    static var description: IntentDescription? = IntentDescription("打开识曲页并开始听环境里的歌")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.startRecognition)
        return .result()
    }
}

/// T109/T113：小卡「重试 / 继续识别」→ 回 App 识曲页并开始新一轮。
/// iOS 不允许 App 被小卡唤醒后在后台从零启动录音（真机 r65 诊断：会话激活成功、
/// `recognize.capture.live:engine` 启动被拒 → 「没采到声音」）；老板 2026-12-31 选 A：
/// 点小卡重试直接打开 App 并开始（前台启动录音是可靠的）。
struct RetryRecognitionIntent: AppIntent {
    static var title: LocalizedStringResource = "重试听歌识曲"
    static var description: IntentDescription? = IntentDescription("在小卡上手动重试或继续听歌识曲")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.retryRecognition)
        return .result()
    }
}

struct CancelRecognitionIntent: AppIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "取消听歌识曲"
    static var description: IntentDescription? = IntentDescription("在小卡上取消正在进行的听歌识曲")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        // 等取消真正走完再返回（后台 Intent 在同一轮内完成，见 IntentInbox.postAndWaitForHandling）。
        await IntentInbox.shared.postAndWaitForHandling(.cancelRecognition)
        return .result()
    }
}

struct PlayRecognizedIntent: AppIntent {
    static var title: LocalizedStringResource = "播放识别结果"
    static var description: IntentDescription? = IntentDescription("播放刚识别出来的歌")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.playRecognized)
        return .result()
    }
}

struct ToggleRecognizedFavoriteIntent: AppIntent {
    static var title: LocalizedStringResource = "收藏识别结果"
    static var description: IntentDescription? = IntentDescription("收藏或取消收藏刚识别出来的歌")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.toggleRecognizedFavorite)
        return .result()
    }
}

struct SearchMusicIntent: AppIntent {
    static var title: LocalizedStringResource = "搜索歌曲"
    static var description: IntentDescription? = IntentDescription("在 JZ 音乐里搜一首歌")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "关键词")
    var keyword: String

    init() {}

    init(keyword: String) {
        self.keyword = keyword
    }

    func perform() async throws -> some IntentResult {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .result() }
        await IntentInbox.shared.post(.search(trimmed))
        return .result()
    }
}
