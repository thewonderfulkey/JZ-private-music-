import Foundation

/// 识曲非错误 UI 文案 / 徽标 / 识别依据模板的唯一出处（FR-REC-006/007；G24 R5：原唱类字面量只在 JZCore）。
/// 错误/空态文案在 `FailureCopy`；本文件只放"不是失败"的界面字面量与模板。
public enum RecognizeCopy {
    // MARK: 徽标（只认平台证据；无证据不标 → nil）

    public static let badgeOriginal = "原唱"
    public static let badgeOriginalLive = "原唱(Live)"
    public static let badgeCover = "翻唱"
    public static let badgeClip = "片段"
    public static let badgeVariant = "版本"

    /// 有平台证据给出「原唱是谁」时才用（当前酷狗 `is_original` 不带原唱歌手，暂不触发）。
    public static func badgeCoverWithOriginal(_ originalArtist: String) -> String {
        "翻唱 · 原唱：\(originalArtist)"
    }

    // MARK: 通道名

    public static func channelName(_ channel: RecognizeChannel) -> String {
        switch channel {
        case .kugou: return "酷狗"
        case .netease: return "网易"
        }
    }

    // MARK: 识别依据（模板在此；`RecognizeRules.evidence` 只拼）

    public static let evidencePrefix = "识别依据："
    public static let evidenceSeparator = " · "
    public static let evidenceEarlyHit = "早命中"
    public static let evidenceHeardPrefix = "听到"
    public static let evidencePlayingPrefix = "播放"
    public static let evidenceDurationPrefix = "时长"

    public static func evidenceHeard(title: String, artist: String) -> String {
        evidenceSegment(prefix: evidenceHeardPrefix, title: title, artist: artist)
    }

    public static func evidencePlaying(title: String, artist: String) -> String {
        evidenceSegment(prefix: evidencePlayingPrefix, title: title, artist: artist)
    }

    public static func evidenceDuration(_ seconds: TimeInterval) -> String {
        "\(evidenceDurationPrefix) \(durationText(seconds))"
    }

    /// 时长展示：整秒不带小数（`269s`），非整秒保留一位小数（`269.5s`）。
    public static func durationText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "" }
        let rounded = (seconds * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded))s" }
        return String(format: "%.1fs", rounded)
    }

    private static func evidenceSegment(prefix: String, title: String, artist: String) -> String {
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedArtist.isEmpty { return "\(prefix)《\(title)》" }
        return "\(prefix)《\(title)》\(trimmedArtist)"
    }

    // MARK: 舞台状态文案

    public static let idleTitle = "点一下麦克风，开始听"
    public static let idleDetail = "手机外放，或靠近正在外放的音箱；戴耳机时麦克风听不到"
    public static let listeningTitle = "正在聆听…"
    // T110/T116：类似华为识曲页的「悬浮窗/后台识别」开关（iOS 映射为后台继续 + 灵动岛；小卡不做）。
    public static let backgroundToggleTitle = "开启后台识别"
    public static let backgroundToggleDetail = "离开 App 也能继续听环境声，识曲状态显示在灵动岛；iOS 不能录其他 App 内部声音，戴耳机时听不到"

    public static func listeningDetail(remaining: Int) -> String {
        "还能听 \(remaining) 秒 · 再点一下可取消 · 切到别的 App 也能继续听（戴耳机听不到）"
    }

    public static let resolvingTitle = "正在辨认…"
    public static let resolvingDetail = "比对曲库中"
    public static let resultTitle = "听出来了"

    // MARK: 灵动岛（实时活动，T107；App 内不显示，切到别的 App 才显示；T109 手动重试）

    public static func activityListening(_ remainingSeconds: Int) -> String {
        "正在识别 \(remainingSeconds)s"
    }

    /// T112：小卡倒计时前缀（秒数交给 Widget 的 `Text(timerInterval:)` 原生走，App 不再每秒 update）。
    public static let activityListeningPrefix = "正在识别 "

    public static func activityListeningTotal(_ totalSeconds: Int) -> String {
        "共 \(totalSeconds)s"
    }

    public static func activityCountdown(_ remainingSeconds: Int) -> String {
        "\(remainingSeconds)s"
    }

    public static let activityResolving = "正在辨认"
    public static let activityRecognized = "已识别"
    public static let activityNoMatch = "没听出来"
    public static let activityNoMatchDetail = "点重试再听一轮"
    public static let activityFailed = "识别失败"
    public static let activityRetry = "重试"
    public static let activityCancel = "取消识别"
    public static let activityViewResult = "查看结果"
    public static let activityPlay = "播放"

    /// T131：成功阶段锁屏极简一行（图标 + 状态/歌名）：有歌名显示歌名，没有则显示「已识别」。
    /// 锁屏不再呈现结果卡（不带歌手行/动作行）。
    public static func activityLockLine(title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? activityRecognized : trimmed
    }

    /// 灵动岛紧凑区（compactTrailing）短文案。
    public static let activityCompactResolving = "辨认中"
    public static let activityCompactNoMatch = "没听出"
    public static let activityCompactFailed = "失败"

    // MARK: 锁屏快捷小组件（T107）

    public static let shortcutWidgetTitle = "听歌识曲"
    public static let shortcutWidgetSubtitle = "点开开始识别"

    // MARK: 结果卡 / 其他版本 / 最近识过

    public static let noPlayableHint = "找不到同一版本，试试其他版本"
    public static let continueRecognition = "继续识别"
    public static let otherVersionsTitle = "其他版本"

    public static func otherVersionsCount(_ count: Int) -> String {
        "\(count) 个"
    }

    public static let historyTitle = "最近识过"
    public static let historyEmptyTitle = "第一次用？"
    public static let historyTips: [String] = [
        "外放不用开到最大，正常音量就够",
        "一米内，别用手挡住麦克风",
        "环境太吵就换个地方",
    ]

    // MARK: 时长菜单与无障碍标签

    public static func durationMenu(_ seconds: Int) -> String {
        "听 \(seconds) 秒"
    }

    public static let startAccessibility = "开始听歌识曲"
    public static let cancelAccessibility = "取消识曲"
    public static let playAccessibility = "播放这首歌"
}
