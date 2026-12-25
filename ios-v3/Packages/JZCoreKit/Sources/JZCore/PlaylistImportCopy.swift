import Foundation

/// 歌单导入（IMP）正常态文案唯一出处（错误/空态文案在 `FailureCopy`；G15）。
///
/// 别名 `ImportCopy` 供调用方使用；两者同一类型（不是第二份文案）。
/// 进度阶段到文案的映射放在 UI/模型层（`PlaylistImportStage` 在 JZDomain，JZCore 不反向依赖）。
public enum PlaylistImportCopy {
    // MARK: 标题 / 入口 / 按钮

    /// “我的歌单”（沿用 `DiscoverCopy.myPlaylistsTitle`，不重复字面量）。
    public static let title = DiscoverCopy.myPlaylistsTitle
    public static let viewAll = DiscoverCopy.viewAll
    public static let importTitle = "导入歌单"
    public static let pastePlaceholder = "粘贴歌单分享链接"
    public static let pasteFromClipboard = "从剪贴板粘贴"
    public static let importButton = "导入"
    public static let cancelAction = "取消"
    public static let deleteAction = "删除"

    // MARK: 进度 / 成功

    public static let resolving = "正在打开链接…"
    public static let importing = "正在读取歌单…"
    public static let loadingMetadata = "正在读取歌单信息…"
    public static let importingLarge = "正在读取歌单…大歌单要十几秒"
    public static let saving = "正在保存歌单…"

    /// 曲目读取阶段：有预期总数就显示 `已读取 X / Y 首`，否则 `已读取 X 首`。
    public static func progressLoaded(_ loaded: Int, expected: Int?) -> String {
        if let expected, expected > 0 {
            return "正在读取歌单…已读取 \(min(max(loaded, 0), expected)) / \(expected) 首"
        }
        return "正在读取歌单…已读取 \(max(loaded, 0)) 首"
    }

    /// 导入成功文案；超过 1000 首 / 平台自报数与实得数不一致时如实提示（不假装全量）。
    public static func success(name: String, count: Int, reportedTotal: Int?, truncated: Bool) -> String {
        var text = "已导入《\(name)》\(count) 首"
        if truncated {
            if let reportedTotal, reportedTotal > count {
                text += "（歌单共 \(reportedTotal) 首，只导入前 \(count) 首）"
            } else {
                text += "（只导入前 \(count) 首）"
            }
        } else if let reportedTotal, reportedTotal > count {
            text += "（歌单显示 \(reportedTotal) 首）"
        }
        return text
    }

    // MARK: 支持范围 / 说明

    public static let supportSectionTitle = "支持哪些链接"
    public static let platformList = "QQ / 网易 / 酷我 / 酷狗"
    public static let supportBody =
        "支持 QQ 音乐、网易云音乐、酷我音乐、酷狗音乐的公开歌单分享链接；整段分享文案粘进来即可，链接前后的文字会自动忽略。"
    public static let privacyNote =
        "只支持公开歌单；私密歌单不支持（App 不登录、不读取账号）。公开的「我喜欢的音乐」会尽量按完整顺序读取。"

    // MARK: 设置入口 / 列表 / 模块

    public static let settingsSubtitleEmpty = platformList

    public static func settingsSubtitle(count: Int) -> String {
        count == 0 ? settingsSubtitleEmpty : "已导入 \(count) 个"
    }

    /// M8-10 T10：导入歌单入口从设置移到发现页侧边栏；副标题沿用同一计数口径。
    public static func sidebarSubtitle(count: Int) -> String {
        count == 0 ? platformList : "已导入 \(count) 个"
    }

    public static func importedSectionTitle(_ count: Int) -> String {
        "已导入（\(count) 个）"
    }

    public static let importedEmpty = "还没有导入过歌单"

    public static func clearButton(_ count: Int) -> String {
        "清空已导入歌单（\(count) 个）"
    }

    public static func clearConfirmTitle(_ count: Int) -> String {
        "清空 \(count) 个已导入歌单？"
    }

    public static let clearConfirmMessage = "清空后要重新导入才能恢复，确定吗？"
    public static let clearConfirmAction = "清空"

    public static func deleteConfirmTitle(_ name: String) -> String {
        "删除「\(name)」？"
    }

    public static let deleteConfirmMessage = "删除后要重新导入才能恢复；不会影响收藏与下载。"
    public static let deleteConfirmAction = "删除歌单"

    public static func deleteAccessibilityLabel(_ name: String) -> String {
        "删除歌单「\(name)」"
    }

    public static func moduleCount(_ count: Int) -> String {
        "\(count) 个"
    }

    public static func metaLine(songCount: Int, platformName: String, creator: String) -> String {
        var parts = ["\(songCount) 首", platformName]
        let trimmedCreator = creator.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCreator.isEmpty { parts.append(trimmedCreator) }
        return parts.joined(separator: " · ")
    }

    public static func metaLine(songCount: Int, platform: MusicPlatform, creator: String) -> String {
        metaLine(songCount: songCount, platformName: ShareText.displayName(platform), creator: creator)
    }

    // MARK: 空态 / 缺失 / 剪贴板

    public static let emptyTitle = "还没有导入歌单"
    public static let emptyDescription = "在「发现页侧边栏 → 导入歌单」里粘贴分享链接"
    public static let missingTitle = "这个歌单已经不在了"
    public static let missingDescription = "回发现页侧边栏重新导入一次"
    public static let clipboardEmpty = "剪贴板里没有文字"

    // MARK: 解析失败降级名

    /// 平台只回曲目、没给歌单名时的兜底名（旧版同款；不是假数据，是展示占位）。
    public static func defaultPlaylistName(_ platform: MusicPlatform) -> String {
        switch platform {
        case .qq: return "QQ 歌单"
        case .netease: return "网易云歌单"
        case .kuwo: return "酷我歌单"
        case .kugou: return "酷狗歌单"
        case .local: return "歌单"
        }
    }
}

/// `ImportCopy` 与 `PlaylistImportCopy` 同一份；保留短名供偏好者使用。
public typealias ImportCopy = PlaylistImportCopy
