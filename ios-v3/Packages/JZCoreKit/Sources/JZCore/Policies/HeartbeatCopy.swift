import Foundation

/// 心动模式用户可见文案唯一表（FR-HB-003 理由 / FR-HB-005 不感兴趣 / FR-HB-006 降级 / 设置组 / 队列段）。
/// 视图与引擎只引用这里，不写理由/降级/提示字面量（G25 R3）。
public enum HeartbeatCopy {
    // MARK: 推荐理由（8 类；空 detail 回退）

    public static func reasonText(_ reason: RecommendationReason, detail: String) -> String {
        switch reason {
        case .download:
            return detail.isEmpty ? "你下载过的歌" : "你下载过 \(detail) 的歌"
        case .favorite:
            return detail.isEmpty ? "你收藏过的歌" : "你收藏过 \(detail)"
        case .playlist:
            return detail.isEmpty ? "来自你导入的歌单" : "来自你导入的《\(detail)》"
        case .search:
            return "搜过「\(detail)」"
        case .artist:
            return detail.isEmpty ? "你常听的歌手" : "因为你常听 \(detail)"
        case .seed:
            return detail.isEmpty ? "和刚才那首同风格" : "和《\(detail)》同风格"
        case .explore:
            return "为你探索"
        case .hot:
            return detail.isEmpty ? "大家都在听" : "热歌榜第 \(detail) 名"
        }
    }

    // MARK: 播放页理由条 / 更多菜单

    public static let planning = "正在按你的口味选歌…"
    public static let stripDefault = "心动模式"
    public static let dislike = "不感兴趣"
    public static let moreMenuDislike = "不感兴趣"
    public static func dislikeAccessibility(_ title: String) -> String { "不感兴趣：\(title)" }
    public static let dislikeNoticePrefix = "已减少《"
    public static let dislikeNoticeSuffix = "》这类推荐"
    public static func dislikeNotice(_ title: String) -> String {
        "\(dislikeNoticePrefix)\(title)\(dislikeNoticeSuffix)"
    }

    // MARK: 降级 / 失败提示（FR-HB-006；不静默停）

    public static let fallbackListOrder = "暂无新歌，先按列表继续"
    public static let fallbackReplayCurrent = "暂无新歌，先重播这首"
    public static let fallbackAtEnd = "暂时没有新歌了，已停在最后一首"
    public static let fallbackNoSource = "心动模式暂时选不出下一首，点播放再试一次。"

    // MARK: 队列弹层「即将播放 · 心动模式」

    public static let queueUpcomingHeader = "即将播放 · 心动模式"
    public static let queuePlayNow = "播放"
    public static let queueUpcomingEmpty = "正在为你准备下一首…"

    // MARK: 设置组（FR-SET-008 / T10）

    public static let settingsGroupTitle = "心动模式"
    public static let settingsDislikedLabel = "不感兴趣"
    public static let settingsRestoreButton = "恢复被减少推荐的歌"
    public static func settingsDislikedCount(_ count: Int) -> String { "\(count) 首" }
    public static let settingsNote = "向左更多没听过的新歌，向右更多收藏/下载过的歌；也会参考你导入的歌单、搜索与播放记录。播放页切到心动模式后生效。"
}
