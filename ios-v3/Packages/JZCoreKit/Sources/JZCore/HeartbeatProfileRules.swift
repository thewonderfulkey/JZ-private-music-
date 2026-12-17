import Foundation

/// 心动模式画像纯规则（FR-HB-002；D-05 实现口径）：
/// 五通道权重/软饱和、时间衰减半衰期、播放质量 clamp、搜索转化、特征/风格表/归一化/top 列表、关键词命中与可播判定。
///
/// 纪律：无 I/O、不读系统当前时间（`now` 只取 `HeartbeatSignals.now`）、不吞错；
/// 全部系数/阈值引用 `HeartbeatPolicies`；搜索词命中用 `TextFold`/`IdentityEngine` 原语，不造第二套身份（G09）。
public enum HeartbeatProfileRules {
    private struct SongWeight {
        let track: DisplayedTrack
        let at: Date
        let quality: Double
    }

    /// 语言标签判定的拉丁字母上界（Unicode 拉丁扩展段；旧版 `0x0250` 口径）。
    private static let latinScriptUpperBound: UInt32 = 0x0250

    // MARK: - 画像构建（`signals.now` 为唯一时间基准）

    public static func buildProfile(_ signals: HeartbeatSignals) -> HeartbeatProfile {
        let now = signals.now
        var profile = HeartbeatProfile()

        // 播放侧统计：lastPlayed / playCount / seen7d（只来自已关闭事件）
        for event in signals.plays {
            let id = event.track.id
            if let previous = profile.lastPlayed[id] {
                if event.startedAt > previous { profile.lastPlayed[id] = event.startedAt }
            } else {
                profile.lastPlayed[id] = event.startedAt
            }
            profile.playCount[id, default: 0] += 1
            let age = now.timeIntervalSince(event.startedAt)
            if age <= HeartbeatPolicies.seen7dDays * HeartbeatPolicies.secondsPerDay {
                profile.seen7d.insert(id)
            }
        }

        // 四路歌曲通道（下载 / 收藏 / 导入 / 播放）
        addSongChannel(&profile,
                       events: signals.downloads.map { SongWeight(track: $0.track, at: $0.at, quality: 1.0) },
                       weight: HeartbeatPolicies.wDownload,
                       knee: HeartbeatPolicies.kneeDownload,
                       halfLifeDays: HeartbeatPolicies.halfLifeDownloadDays,
                       now: now)
        addSongChannel(&profile,
                       events: signals.favorites.map { SongWeight(track: $0.track, at: $0.at, quality: 1.0) },
                       weight: HeartbeatPolicies.wFavorite,
                       knee: HeartbeatPolicies.kneeFavorite,
                       halfLifeDays: HeartbeatPolicies.halfLifeFavoriteDays,
                       now: now)
        addSongChannel(&profile,
                       events: signals.imports.map { SongWeight(track: $0.track, at: $0.at, quality: 1.0) },
                       weight: HeartbeatPolicies.wImport,
                       knee: HeartbeatPolicies.kneeImport,
                       halfLifeDays: HeartbeatPolicies.halfLifeImportDays,
                       now: now)
        addSongChannel(&profile,
                       events: signals.plays.map {
                           SongWeight(track: $0.track, at: $0.startedAt,
                                      quality: playQuality(listened: $0.listenedSeconds,
                                                           duration: $0.track.duration,
                                                           completed: $0.completed))
                       },
                       weight: HeartbeatPolicies.wPlay,
                       knee: HeartbeatPolicies.kneePlay,
                       halfLifeDays: HeartbeatPolicies.halfLifePlayDays,
                       now: now)
        addSearchChannel(&profile, searches: signals.searches, plays: signals.plays, now: now)

        // 归一化到 0...1（各自除以最大值）
        if let maxArtist = profile.artist.values.max(), maxArtist > 0 {
            profile.artist = profile.artist.mapValues { $0 / maxArtist }
        }
        if let maxTag = profile.tag.values.max(), maxTag > 0 {
            profile.tag = profile.tag.mapValues { $0 / maxTag }
        }
        profile.topArtists = topKeys(profile.artist, limit: HeartbeatPolicies.topArtistLimit)
        profile.topTags = topKeys(profile.tag, limit: HeartbeatPolicies.topTagLimit)
        return profile
    }

    // MARK: - 时间衰减 / 质量

    /// 半衰期衰减：`0.5^(max(0, ageDays) / halfLifeDays)`；非正半衰期按 1。
    public static func decay(ageDays: Double, halfLifeDays: Double) -> Double {
        guard halfLifeDays > 0 else { return 1 }
        return pow(0.5, max(0, ageDays) / halfLifeDays)
    }

    /// 播放质量：长曲目 `clamp(listened/duration, 0.3, 1.0)`；时长 ≤1s → completed ? 1.0 : 0.6。
    public static func playQuality(listened: TimeInterval, duration: TimeInterval,
                                   completed: Bool) -> Double {
        guard duration > HeartbeatPolicies.playQualityShortTrackSeconds else {
            return completed ? HeartbeatPolicies.playQualityShortCompleted
                : HeartbeatPolicies.playQualityShortIncomplete
        }
        let ratio = listened / duration
        return min(HeartbeatPolicies.playQualityMax,
                   max(HeartbeatPolicies.playQualityFloor, ratio))
    }

    /// 搜索单条质量：关键词命中过已播放歌曲 1.0，否则 0.5。
    public static func searchQuality(converted: Bool) -> Double {
        converted ? HeartbeatPolicies.searchConvertedQuality
            : HeartbeatPolicies.searchUnconvertedQuality
    }

    // MARK: - 歌手 / 语言 / 风格标签 / 特征向量

    /// 主歌手：`artists.first`（trim + 简繁折叠）；空则回退首个非空歌手；全空 → ""。
    public static func primarySinger(_ track: DisplayedTrack) -> String {
        for artist in track.artists {
            let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return TextFold.toSimplified(trimmed) }
        }
        return ""
    }

    /// 语言标签：歌手行 Unicode 字母全为拉丁（< 0x0250）→ 欧美，否则华语（无字母按华语）。
    public static func languageTag(_ track: DisplayedTrack) -> String {
        let line = track.artists.joined(separator: "/")
        let letters = line.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        if !letters.isEmpty, letters.allSatisfy({ $0.value < latinScriptUpperBound }) {
            return "欧美"
        }
        return "华语"
    }

    /// 风格标签：已知歌手取 `styleTags`，未知歌手回退 `[languageTag]`。
    public static func tags(_ track: DisplayedTrack) -> Set<String> {
        let singer = primarySinger(track)
        if let known = styleTags[singer], !known.isEmpty { return known }
        return [languageTag(track)]
    }

    /// 内容特征：singer=2.0 / lang=1.0 / 每个 tag=1.5 / 歌名相邻 bigram 各 +1.0。
    public static func features(_ track: DisplayedTrack) -> [String: Double] {
        var result: [String: Double] = [:]
        let singer = primarySinger(track)
        if !singer.isEmpty {
            result["singer:" + singer] = HeartbeatPolicies.featureSingerWeight
        }
        result["lang:" + languageTag(track)] = HeartbeatPolicies.featureLanguageWeight
        for tag in tags(track) {
            result["tag:" + tag] = HeartbeatPolicies.featureTagWeight
        }
        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let characters = Array(title)
        if characters.count >= 2 {
            for index in 0..<(characters.count - 1) {
                let key = "ng:" + String(characters[index...index + 1])
                result[key, default: 0] += HeartbeatPolicies.featureBigramWeight
            }
        }
        return result
    }

    /// 稀疏余弦（内容特征相似度；不是同曲身份判定）：`min(1.0, dot / (|a||b|))`。
    public static func cosine(_ a: [String: Double], _ b: [String: Double]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let (small, large) = a.count <= b.count ? (a, b) : (b, a)
        var dot = 0.0
        for (key, value) in small {
            if let other = large[key] { dot += value * other }
        }
        let normA = sqrt(a.values.reduce(0) { $0 + $1 * $1 })
        let normB = sqrt(b.values.reduce(0) { $0 + $1 * $1 })
        guard normA > 0, normB > 0 else { return 0 }
        return min(1.0, dot / (normA * normB))
    }

    // MARK: - 搜索词命中（关键词命中，不是同曲身份）

    /// 搜索词是否命中曲目：折叠（全角/大小写/简繁）后，歌名包含关键词，或任一歌手与关键词互相包含。
    /// 只用于「搜过「kw」」理由与搜索命中分；同曲/版本判定仍走 `IdentityEngine`（G09）。
    public static func searchKeywordMatches(_ keyword: String, _ track: DisplayedTrack) -> Bool {
        let key = folded(keyword)
        guard !key.isEmpty else { return false }
        if folded(track.title).contains(key) { return true }
        for artist in track.artists {
            let name = folded(artist)
            guard !name.isEmpty else { continue }
            if name.contains(key) || key.contains(name) { return true }
        }
        return false
    }

    /// 权重最高的命中提示；并列取先出现者；无命中 → nil。
    public static func bestSearchHint(_ track: DisplayedTrack,
                                      hints: [HeartbeatSearchHint]) -> HeartbeatSearchHint? {
        var best: HeartbeatSearchHint?
        for hint in hints where searchKeywordMatches(hint.keyword, track) {
            if let current = best {
                if hint.weight > current.weight { best = hint }
            } else {
                best = hint
            }
        }
        return best
    }

    // MARK: - 候选可播 / 旧爱 staleness

    /// 可播候选：歌名与歌手非空，且 45 ≤ duration ≤ 1200（`HeartbeatPolicies`）。
    public static func isPlayableCandidate(_ track: DisplayedTrack) -> Bool {
        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !primarySinger(track).isEmpty else { return false }
        return track.duration >= HeartbeatPolicies.candidateMinSeconds
            && track.duration <= HeartbeatPolicies.candidateMaxSeconds
    }

    /// 旧爱池 staleness 加分：从未播放 +18；否则 min(18, ageDays * 0.6)。
    public static func stalenessBonus(lastPlayed: Date?, now: Date) -> Double {
        guard let lastPlayed else { return HeartbeatPolicies.stalenessMaxBonus }
        let ageDays = max(0, now.timeIntervalSince(lastPlayed) / HeartbeatPolicies.secondsPerDay)
        return min(HeartbeatPolicies.stalenessMaxBonus,
                   ageDays * HeartbeatPolicies.stalenessPerDay)
    }

    // MARK: - 私有：通道累加

    private static func channelMass(weight: Double, distinct: Int, knee: Double) -> Double {
        weight * (1 - exp(-Double(distinct) / max(HeartbeatPolicies.kneeFloor, knee)))
    }

    private static func addSongChannel(_ profile: inout HeartbeatProfile,
                                       events: [SongWeight],
                                       weight: Double,
                                       knee: Double,
                                       halfLifeDays: Double,
                                       now: Date) {
        guard !events.isEmpty else { return }
        let distinct = Set(events.map(\.track.id)).count
        let mass = channelMass(weight: weight, distinct: distinct, knee: knee)

        var weighted: [(event: SongWeight, weight: Double)] = []
        var total = 0.0
        for event in events {
            let ageDays = now.timeIntervalSince(event.at) / HeartbeatPolicies.secondsPerDay
            let value = decay(ageDays: ageDays, halfLifeDays: halfLifeDays) * event.quality
            weighted.append((event, value))
            total += value
        }
        guard total > 0 else { return }

        for entry in weighted {
            let share = mass * entry.weight / total
            for (key, value) in features(entry.event.track) {
                profile.vec[key, default: 0] += value * share
            }
            let singer = primarySinger(entry.event.track)
            if !singer.isEmpty {
                profile.artist[singer, default: 0] += share
            }
            for tag in tags(entry.event.track) {
                profile.tag[tag, default: 0] += share * HeartbeatPolicies.tagShareFactor
            }
        }
    }

    private static func addSearchChannel(_ profile: inout HeartbeatProfile,
                                         searches: [DatedKeyword],
                                         plays: [HeartbeatPlayEvent],
                                         now: Date) {
        // 空词不计：trim 后为空的关键词整条忽略（不占 distinct、不出 hint、不加 artist）
        let entries: [(keyword: String, key: String, at: Date)] = searches.compactMap { search in
            let trimmed = search.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return (trimmed, folded(trimmed), search.at)
        }
        guard !entries.isEmpty else { return }
        let distinct = Set(entries.map(\.key)).count
        let mass = channelMass(weight: HeartbeatPolicies.wSearch, distinct: distinct,
                               knee: HeartbeatPolicies.kneeSearch)

        var weighted: [(keyword: String, key: String, weight: Double)] = []
        var total = 0.0
        for entry in entries {
            let ageDays = now.timeIntervalSince(entry.at) / HeartbeatPolicies.secondsPerDay
            let converted = plays.contains { searchKeywordMatches(entry.keyword, $0.track) }
            let quality = searchQuality(converted: converted)
            let value = decay(ageDays: ageDays, halfLifeDays: HeartbeatPolicies.halfLifeSearchDays) * quality
            weighted.append((entry.keyword, entry.key, value))
            total += value
        }
        guard total > 0 else { return }

        for entry in weighted {
            let share = mass * entry.weight / total
            profile.searchHints.append(HeartbeatSearchHint(keyword: entry.keyword, weight: share))
            // 关键词同时按歌手加权（折叠后作键，与 primarySinger 口径一致）
            let singer = canonicalSingerKey(entry.keyword)
            if !singer.isEmpty {
                profile.artist[singer, default: 0] += share * HeartbeatPolicies.searchArtistShareFactor
            }
        }
    }

    // MARK: - 私有：文本折叠 / 排序

    /// 关键词匹配/去重用的折叠：trim + 兼容归一（全角→半角）+ 简繁 + 小写。
    private static func folded(_ raw: String) -> String {
        let wide = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
        return TextFold.toSimplified(wide).lowercased()
    }

    /// 歌手键口径（与 `primarySinger` 一致）：trim + 简繁折叠，不改大小写（风格表键区分大小写）。
    private static func canonicalSingerKey(_ raw: String) -> String {
        TextFold.toSimplified(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// 按值降序、同值按键升序（确定性）；最多 `limit` 个。
    private static func topKeys(_ values: [String: Double], limit: Int) -> [String] {
        guard limit > 0 else { return [] }
        let sorted = values.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }
        return sorted.prefix(limit).map(\.key)
    }

    // MARK: - 风格表（45 位歌手；旧版实现口径，未知歌手回退 languageTag）

    static let styleTags: [String: Set<String>] = [
        "周杰伦": ["华语流行", "R&B", "中国风"],
        "林俊杰": ["华语流行"],
        "陈奕迅": ["华语流行", "粤语流行", "情歌"],
        "王菲": ["华语流行", "粤语流行", "影视OST"],
        "孙燕姿": ["华语流行"],
        "梁静茹": ["华语流行", "情歌"],
        "张惠妹": ["华语流行"],
        "李荣浩": ["华语流行"],
        "薛之谦": ["华语流行", "情歌"],
        "毛不易": ["民谣", "华语流行"],
        "赵雷": ["民谣"],
        "朴树": ["民谣", "摇滚"],
        "李健": ["民谣", "影视OST"],
        "邓紫棋": ["华语流行", "摇滚"],
        "田馥甄": ["华语流行", "情歌"],
        "刘若英": ["华语流行", "情歌"],
        "张信哲": ["情歌", "华语流行"],
        "张学友": ["粤语流行", "华语流行"],
        "张国荣": ["粤语流行", "影视OST"],
        "李克勤": ["粤语流行"],
        "陈慧娴": ["粤语流行"],
        "杨千嬅": ["粤语流行"],
        "Beyond": ["粤语摇滚", "摇滚"],
        "周深": ["华语流行", "影视OST"],
        "张碧晨": ["华语流行", "影视OST"],
        "张杰": ["华语流行", "影视OST"],
        "张靓颖": ["华语流行", "影视OST"],
        "那英": ["华语流行", "影视OST"],
        "于文文": ["华语流行", "影视OST"],
        "霍尊": ["国风"],
        "袁娅维": ["R&B", "影视OST"],
        "Adele": ["欧美流行", "灵魂乐"],
        "Ed Sheeran": ["欧美流行"],
        "Taylor Swift": ["欧美流行"],
        "Coldplay": ["英伦摇滚", "欧美"],
        "OneRepublic": ["欧美流行", "摇滚"],
        "Maroon 5": ["欧美流行"],
        "Imagine Dragons": ["摇滚", "欧美"],
        "Linkin Park": ["摇滚", "欧美"],
        "Billie Eilish": ["欧美流行"],
        "Bruno Mars": ["欧美流行", "放克"],
        "The Weeknd": ["R&B", "欧美"],
        "Lady Gaga": ["欧美流行"],
        "Alan Walker": ["电音"],
        "Marshmello": ["电音"],
    ]
}
