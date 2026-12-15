import Foundation

/// B 站期数时间规则常量（唯一出处；G01：阈值/数字只在 Policies）。
/// 固定东八区（B 站 18:00 发布口径），避免 CI/本机时区漂移。
public enum BiliChartSchedule {
    /// 两期发布间隔正好 7 个东八区日历日才宣称「每周X更新」（否则退化为日期）。
    public static let weeklyIntervalDays = 7
    public static let timeZoneIdentifier = "Asia/Shanghai"
    public static let fallbackGMTOffsetSeconds = 28_800
    /// `Calendar.component(.weekday)` 为 1...7（周日...周六）。
    public static let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
}

/// B 站取流种子纯规则（S2）：查询变体 / 候选闸 / 择优 / 缓存 key。
///
/// 约束（G09/G23/NFR-ARCH-001）：身份判定只有一套 —— 版本闸、歌手、歌名证据、专辑匹配
/// 全部调用 `IdentityEngine`（`verdict` / `singerTokens` / `albumMatches`）；本文件不写
/// 归一化、相似度、元数据包含判定，也不构造 `TrackSeed`。
public enum BiliSeedPolicies {
    /// 每条查询的候选上限（旧版 12；一次查询即可覆盖头部候选，避免拉满 20×4）。
    public static let candidateLimit = 12
    /// 查询变体上限（题名+主歌手 / 去括号+主歌手 / 纯题名 / 去括号题名）。
    public static let maxQueries = 4

    // MARK: - 查询变体

    /// 查询变体（顺序即优先级；最多 `maxQueries` 条、去重、trim）：
    /// 1) 题名 + 主歌手；2) 去括号题名 + 主歌手；3) 纯题名；4) 去括号题名。
    ///
    /// 多人行只取第一主歌手（`artists` 由 `BiliSeedRules.queryArtists` 拆原串得到）：
    /// 把 `"A,B,C"` 整串拼进查询容易把结果收死；候选闸再要求歌手 token 有交集/桥接。
    public static func queries(title: String, artists: [String]) -> [String] {
        let fullTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fullTitle.isEmpty else { return [] }
        let primary = artists
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        let stripped = strippedTitle(fullTitle)
        var out: [String] = []
        func add(_ raw: String) {
            let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty, !out.contains(query) else { return }
            out.append(query)
        }
        add(primary.isEmpty ? fullTitle : "\(fullTitle) \(primary)")
        if !stripped.isEmpty, stripped != fullTitle {
            add(primary.isEmpty ? stripped : "\(stripped) \(primary)")
            add(fullTitle)
            add(stripped)
        } else {
            add(fullTitle)
        }
        return Array(out.prefix(maxQueries))
    }

    /// 去掉括号段（`（）()[]【】〔〕{}`，支持嵌套/未闭合）并折叠空白；全括号题名 → ""。
    /// 仅用于生成搜索查询（不是身份归一化；身份 key 只走 `IdentityEngine`）。
    public static func strippedTitle(_ title: String) -> String {
        let opening: Set<Character> = ["（", "(", "[", "【", "〔", "{"]
        let closing: Set<Character> = ["）", ")", "]", "】", "〕", "}"]
        var out = String()
        var depth = 0
        var pendingSpace = false
        for character in title.trimmingCharacters(in: .whitespacesAndNewlines) {
            if opening.contains(character) {
                depth += 1
                if !out.isEmpty { pendingSpace = true }
                continue
            }
            if closing.contains(character) {
                if depth > 0 { depth -= 1 }
                continue
            }
            if depth > 0 { continue }
            if character.isWhitespace {
                if !out.isEmpty { pendingSpace = true }
                continue
            }
            if pendingSpace {
                out.append(" ")
                pendingSpace = false
            }
            out.append(character)
        }
        return out
    }

    // MARK: - 缓存 key（只存 seed；含行身份字段，不含封面）

    /// `musicID|title|singerRaw|album`：行身份任一变化 → 新 key → 重新解析；
    /// 只换封面 → key 不变（封面不进查询/闸/取流；展示封面永远取行）。
    public static func cacheKey(musicID: String, title: String, singer: String,
                                album: String) -> String {
        [musicID, title, singer, album]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: "|")
    }

    // MARK: - 候选闸 + 择优

    /// 候选打分（**越小越优**，字典序）：
    /// `singerExact`（歌手 token 全等）→ `titleRank`（exact 0 / contained 1 / similar 2 / albumDuration 3）
    /// → `albumMatch`（专辑匹配）→ `queryIndex`（同分取早查询）→ `order`（同分取引擎排序在前）。
    public struct CandidateScore: Comparable, Equatable, Sendable {
        public let singerExact: Bool
        public let titleRank: Int
        public let albumMatch: Bool
        public let queryIndex: Int
        public let order: Int

        public init(singerExact: Bool, titleRank: Int, albumMatch: Bool,
                    queryIndex: Int, order: Int) {
            self.singerExact = singerExact
            self.titleRank = titleRank
            self.albumMatch = albumMatch
            self.queryIndex = queryIndex
            self.order = order
        }

        public static func < (lhs: CandidateScore, rhs: CandidateScore) -> Bool {
            if lhs.singerExact != rhs.singerExact { return lhs.singerExact }
            if lhs.titleRank != rhs.titleRank { return lhs.titleRank < rhs.titleRank }
            if lhs.albumMatch != rhs.albumMatch { return lhs.albumMatch }
            if lhs.queryIndex != rhs.queryIndex { return lhs.queryIndex < rhs.queryIndex }
            return lhs.order < rhs.order
        }
    }

    /// 一轮查询里选出的最优候选（含是否「完美」→ 早停依据）。
    public struct PickResult: Equatable, Sendable {
        public let candidate: DisplayedTrack
        public let score: CandidateScore
        public let isPerfect: Bool

        public init(candidate: DisplayedTrack, score: CandidateScore, isPerfect: Bool) {
            self.candidate = candidate
            self.score = score
            self.isPerfect = isPerfect
        }
    }

    /// 候选闸：`IdentityEngine.verdict(row, candidate.recordingRef)` 必须 `.same`（版本闸/歌手/歌名证据；
    /// B 站行无时长 → 时长闸跳过）。通过后按维度打分；不通过返回 nil。
    public static func score(candidate: DisplayedTrack, row: RecordingRef,
                             queryIndex: Int, order: Int) -> CandidateScore? {
        guard case .same(let evidence) = IdentityEngine.verdict(row, candidate.recordingRef) else {
            return nil
        }
        let rowTokens = IdentityEngine.singerTokens(row.artists)
        let candidateTokens = IdentityEngine.singerTokens(candidate.artists)
        // 行无歌手：无歌手证据，不参与排序（视为全等，避免永远不完美）；候选无歌手但行有 → 非全等。
        let singerExact = rowTokens.isEmpty || rowTokens == candidateTokens
        let titleRank: Int
        switch evidence {
        case .exactTitle: titleRank = 0
        case .containedTitle: titleRank = 1
        case .similarTitle: titleRank = 2
        case .albumDuration: titleRank = 3
        }
        let hasAlbum = !row.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let albumMatch = hasAlbum && IdentityEngine.albumMatches(row.album, candidate.album)
        return CandidateScore(singerExact: singerExact, titleRank: titleRank,
                              albumMatch: albumMatch, queryIndex: queryIndex, order: order)
    }

    /// 完美候选：歌手全等 + 题名精确 +（行有专辑时必须专辑匹配）。
    /// 命中即停（最常见 q1 即完美 → 只查 1 次）；否则继续下一条查询（最多 4 条，受 4s 子预算约束）。
    public static func isPerfect(_ score: CandidateScore, row: RecordingRef) -> Bool {
        let noAlbum = row.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return score.singerExact && score.titleRank == 0 && (noAlbum || score.albumMatch)
    }

    /// 单轮查询内选最优：先过闸，再按 `CandidateScore` 取最小（同分保持先出现）。
    public static func pickBest(from songs: [DisplayedTrack], row: RecordingRef,
                                queryIndex: Int) -> PickResult? {
        var best: PickResult?
        for (index, song) in songs.enumerated() {
            guard let candidateScore = score(candidate: song, row: row,
                                             queryIndex: queryIndex, order: index) else { continue }
            if let current = best, !(candidateScore < current.score) { continue }
            best = PickResult(candidate: song, score: candidateScore,
                              isPerfect: isPerfect(candidateScore, row: row))
        }
        return best
    }
}
