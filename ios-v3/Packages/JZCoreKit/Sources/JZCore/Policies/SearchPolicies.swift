import Foundation

public enum SearchRankingPolicy {
    public static let titleWeight = 0.5
    public static let artistWeight = 0.3
    public static let albumWeight = 0.2
    public static let exactMatch = 100.0
    public static let prefixMatch = 60.0
    public static let containsMatch = 40.0
    public static let remixPenalty = 0.8
    public static let phraseCappedTitle = 40.0
    public static let firstPositionBonus = 10.0
    public static let secondPositionBonus = 6.0
    public static let thirdPositionBonus = 3.0
    public static let fourthPositionBonus = 1.0
    public static let remixMarkers: [String] = [
        "翻唱", "钢琴", "吉他", "伴奏", "纯音乐", "纯乐", "dj", "live", "串烧",
        "深情", "史诗", "女声", "男声", "版本", "改编", "现场", "演唱会",
        "交响", "大提琴", "萨克斯", "片段", "降调", "升调", "remix", "cover",
        "独奏", "变奏", "翻录",
    ]
}

public enum SearchPagingPolicy {
    public static let pageSize = 20
    public static let maxResults = 400
    public static let historyLimit = 20
    /// 联想防抖唯一源（旧版 `SearchSuggestRules.debounceMs = 280`）；视图/模型不得另写时长。
    public static let suggestionDebounce = Duration.milliseconds(280)
    public static let suggestionLimit = 8
}

/// 搜索联想触发门槛与副行口径（旧版 `SearchSuggestRules` 的规则部分；S-1）。
/// 规则：
/// - 去首尾空白后为空 → 不联想；
/// - 含 CJK（汉字 / 平假名 / 片假名 / 谚文）→ 1 个字符即可联想；
/// - 其余（拉丁字母 / 数字等）→ 至少 2 个字符（单拉丁字符不发请求）；
/// - 副行 = 歌手行，但歌名本身已包含该歌手时不再重复（旧版 `subtitle(for:)`）。
public enum SearchSuggestionPolicy {
    public static func shouldSuggest(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        let hasCJK = text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3040...0x30FF).contains(scalar.value)
                || (0xAC00...0xD7AF).contains(scalar.value)
        }
        return hasCJK ? text.count >= 1 : text.count >= 2
    }

    public static func subtitle(title: String, artistLine: String) -> String {
        let artist = artistLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artist.isEmpty else { return "" }
        if title.localizedCaseInsensitiveContains(artist) { return "" }
        return artist
    }
}
