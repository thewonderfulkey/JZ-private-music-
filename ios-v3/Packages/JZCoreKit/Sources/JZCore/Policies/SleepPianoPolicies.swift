import Foundation

/// T80 助眠钢琴的阈值/文案边界唯一源（G01：阈值只许在 Policies）。
///
/// 口径（需求 `docs/requirements/2026-12-29-助眠钢琴.md`）：
/// - 公开歌单按 TTL 自动刷新；失败/空保留上次快照，失败后冷却期不自动重试；
/// - 过滤只看元数据（时长窗口 + 负关键词；非精选源还要求正关键词）；
/// - 只对当前/下一首发取流缓存（缓存本身复用 MediaCache/StreamEngine）；
/// - 队列顺序/随机，列表循环（末尾回到开头），只有用户手动关闭/定时结束才停钢琴层。
public enum SleepPianoPolicies {
    /// 歌单快照落盘路径（唯一源；JSONFileStore 信封）。
    public static let storePath = "Data/SleepPiano.json"
    /// 歌单快照 TTL（秒）。
    public static let refreshInterval: TimeInterval = 24 * 60 * 60
    /// 刷新失败后的冷却（秒）：冷却期内不再自动联网（串行、不自动重试）。
    public static let failureCooldown: TimeInterval = 60 * 60
    /// 曲目时长窗口（秒）：排除超长混音/电台与过短片段。
    public static let minDurationSeconds: TimeInterval = 45
    public static let maxDurationSeconds: TimeInterval = 12 * 60
    /// 单次快照最多保留曲目数（防异常歌单；引擎侧另有 ImportPolicies.maxSongs 截断）。
    public static let maxTracks = 200
    /// 「换一批」步长：在快照池内按当前顺序跳到下一批开头（不联网；池不足两批时退化为下一首）。
    public static let batchSize = 60
    /// 负关键词（标题/歌手/专辑出现即排除；ASCII 词按整词匹配，避免 Alive/olive 误伤）。
    public static let negativeKeywords: [String] = [
        "live", "现场", "remix", "混音", "dj", "伴奏", "karaoke", "卡拉ok", "翻唱", "串烧", "电台",
    ]
    /// 正关键词（仅非人工精选的混合歌单需要通过；精选源直接信任歌单主题）。
    public static let positiveKeywords: [String] = [
        "钢琴", "piano", "纯音乐", "轻音乐", "助眠", "安眠", "放松", "instrumental", "古典",
    ]
    /// 随机顺序的默认种子（非 0；实际可由调用方传时钟种子）。
    public static let shuffleSeed: UInt64 = 0x9E37_79B9_7F4A_7C15
    /// 确定性洗牌 LCG 参数（纯规则，测试可复现）。
    public static let lcgMultiplier: UInt64 = 6_364_136_223_846_793_005
    public static let lcgIncrement: UInt64 = 1_442_695_040_888_963_407
}
