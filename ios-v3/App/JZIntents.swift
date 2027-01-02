import AppIntents
import Foundation
import JZCore

/// 快捷指令/小卡动作（FR-SYS-004 / FR-APP-012 / T109）。
///
/// 铁律：Intent 本身**不执行**任何动作 —— 不碰播放器、模型、路由、网络、文件；
/// 只把"要做什么"投进 `IntentInbox`，再由 `AppIntentRouter` 统一消费（G28 R1 守这条）。
/// 前 3 个快捷指令 `openAppWhenRun = true` 先回前台；小卡后台动作 `RetryRecognitionIntent`
///（`LiveActivityIntent + AudioRecordingIntent`）与 `CancelRecognitionIntent`（`LiveActivityIntent`）
/// 采用 `openAppWhenRun = false`（T109/T110/T131：点灵动岛上的「重试/取消识别」不弹回 App）。
/// T131 R1：「重试」只在失败/没听出后的 45 秒重试窗口内出现（音频会话与采集引擎保活，后台重试复用
/// 已激活会话，不再从零启动录音——T113 真机结论仍成立）；成功结果的「播放/继续识别」走前台 Intent
/// （成功不保活麦克风，后台不能从零起录）：播放 = `PlayRecognizedIntent`，继续识别 = `StartRecognitionIntent`。
/// 收藏按钮已从灵动岛去掉（T131）；`ToggleRecognizedFavoriteIntent` 保留给快捷指令入口。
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

/// T109/T131：灵动岛「重试」（失败/没听出后的 45 秒窗口内）→ 后台直接再听一轮、不切 App。
/// T113 真机结论仍成立：iOS 不允许 App 被小卡唤醒后在后台从零启动录音（真机 r65：
/// 会话激活成功、`recognize.capture.live:engine` 启动被拒 →「没采到声音」）。T131 R1 的做法是
/// 失败/没听出后把音频会话 + 采集引擎保活 45 秒，后台重试复用已激活会话（跳过 beginSession），
/// 所以这里可以重新用后台 Intent；窗口到期/释放后灵动岛已收起，不会有窗口外重试。
struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {
    static var title: LocalizedStringResource = "重试听歌识曲"
    static var description: IntentDescription? = IntentDescription("在灵动岛上手动重试或继续听歌识曲")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        // 等路由器把新一轮真正启动（或结束）才返回：后台 Intent 返回后系统会挂起 App，
        // 音频会话来不及激活（见 IntentInbox.postAndWaitForHandling）。
        await IntentInbox.shared.postAndWaitForHandling(.retryRecognition)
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

/// T131：灵动岛已去掉收藏按钮；这个 Intent 保留给快捷指令/系统入口（回 App 唯一 FavoriteModel）。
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
