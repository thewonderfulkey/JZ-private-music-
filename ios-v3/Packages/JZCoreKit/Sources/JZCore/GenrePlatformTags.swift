import Foundation

/// T84：四平台公开元数据里的歌曲标签映射与覆盖判定（与 `GenreVocabulary` 同一词表，拆文件满足 G06）。
extension GenreVocabulary {
    // MARK: - 平台自带标签映射

    /// QQ 音乐歌曲详情 `genre` 数字码 → 受控词名（实测抽样口径见 KB/需求 §9.3）。
    /// 未列出的码（含 0=未知、12=Other）返回 nil，不硬猜。
    public static func qqGenre(_ code: Int) -> String? {
        switch code {
        case 1: return "流行"
        case 3: return "爵士"
        case 20: return "舞曲"
        case 21: return "轻音乐"
        case 22: return "电子"
        case 23: return "民谣"
        case 31: return "新世纪"
        case 33: return "R&B"
        case 34: return "嘻哈"
        case 36: return "摇滚"
        case 37: return "OST"
        case 50: return "另类摇滚"
        case 58: return "唱作人"
        default: return nil
        }
    }

    /// QQ 音乐歌曲详情 `language` 数字码 → 语种/类别受控词名（0=国语/未知，9=纯音乐）。
    public static func qqLanguage(_ code: Int) -> String? {
        switch code {
        case 0: return "国语"
        case 1: return "粤语"
        case 3: return "日语"
        case 4: return "韩语"
        case 5: return "英语"
        case 9: return "纯音乐"
        default: return nil
        }
    }

    /// 酷狗搜索 `trans_param.language` 文本（如「国语」「纯音乐」）→ 受控词；未知返回 nil。
    public static func kugouLanguage(_ raw: String) -> String? {
        normalize([raw]).first
    }

    /// 是否已具备“曲风 + 语种 + 年代”三类基础覆盖（用于提前结束外部逐个来源查询，省请求）。
    public static func hasCoreCoverage(_ tags: [String]) -> Bool {
        let categories = Set(tags.compactMap { category(of: $0) })
        return categories.contains(.genre) && categories.contains(.language) && categories.contains(.era)
    }

    /// 毫秒时间戳（平台发行时间）→ 年份；非法/非正返回 nil。
    public static func year(epochMilliseconds: Double) -> Int? {
        guard epochMilliseconds > 0 else { return nil }
        let seconds = epochMilliseconds / Double(GenrePolicies.millisecondsPerSecond)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar.component(.year, from: Date(timeIntervalSince1970: seconds))
    }
}
