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
    public static let suggestionDebounce = Duration.milliseconds(300)
    public static let suggestionLimit = 8
}
