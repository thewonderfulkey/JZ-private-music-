import AppIntents
import Foundation
import JZCore

/// 快捷指令 3 个动作（FR-SYS-004 / FR-APP-012）。
///
/// 铁律：Intent 本身**不执行**任何动作 —— 不碰播放器、模型、路由、网络、文件；
/// 只把"要做什么"投进 `IntentInbox`，并由 `openAppWhenRun = true` 让系统先把 App 带到前台，
/// 回前台后由 `AppIntentRouter` 统一消费（G28 R1 守这条）。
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
