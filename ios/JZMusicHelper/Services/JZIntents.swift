import AppIntents
import Foundation















struct PlayFavoritesIntent: AppIntent {
    static var title: LocalizedStringResource = "播放我的收藏"
    static var description: IntentDescription? = IntentDescription("从收藏里随机起播一首")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        IntentInbox.shared.post(.playFavorites)
        return .result()
    }
}

struct StartRecognitionIntent: AppIntent {
    static var title: LocalizedStringResource = "听歌识曲"
    static var description: IntentDescription? = IntentDescription("打开识曲页并开始听环境里的歌")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        IntentInbox.shared.post(.startRecognition)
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
        IntentInbox.shared.post(.search(trimmed))
        return .result()
    }
}
