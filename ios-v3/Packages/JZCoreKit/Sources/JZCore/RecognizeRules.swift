import Foundation

/// 识曲平台形态（只认平台元数据/时长证据；不改 `IdentityEngine.classifyVersion`）。
public enum RecognizeTrackForm: Equatable, Sendable {
    /// 片段：时长 < 90s，或比同歌参照短 40s。
    case clip
    /// Live：标题/专辑含现场词（旧 `OriginalRules.looksLive` 词表，含 Live版/现场伴奏/专辑 Live 词）。
    case live
    case studio
}

/// 识曲结果选择 / 其它版本 / 标签 / 识别依据的纯规则（FR-REC-004~008；D-04 不打分、官方顺序 + 闸；D-01 5s）。
///
/// 口径要点：
/// - 身份/版本/歌手判定全部复用 `IdentityEngine`（不造第二套相似度/归一化；G09）；
/// - `resolve` 宁缺毋滥：候选时长未知（≤0）→ nil；候选或结果任一侧无歌手 → 拒；片段/不足 90s 不当主结果；
/// - `fallbackOriginal` 只在所有候选严格 `resolve` 都不过时调用：平台标原唱 + 同歌 + 非片段 + 歌手硬闸；
/// - 标签只认平台证据：`originalMark == .unknown` 永不出「原唱」；无证据不标（nil）；
/// - 其它版本：同歌 = `identityKey(baseTitle)` 相等；排除/去重用 `IdentityEngine.verdict` 双向 + `sameRecording` 容差。
public enum RecognizeRules {
    // MARK: - 候选顺序（官方顺序优先；不重排、不打分、不因去重改序）

    public static func orderedCandidates(kugou: [RecognizeCandidate],
                                         netease: [RecognizeCandidate]) -> [RecognizeCandidate] {
        let kugouUsable = kugou.filter { !isBlank($0.title) }
        if !kugouUsable.isEmpty { return kugouUsable }
        return netease.filter { !isBlank($0.title) }
    }

    // MARK: - 主结果闸

    /// 官方顺序里的单个候选 → 命中的展示曲目（`songs` 为该候选的搜索结果）。
    /// 通过者取 |时长差| 最小；并列时 studio 优先，再按输入顺序稳定。
    public static func resolve(candidate: RecognizeCandidate, songs: [DisplayedTrack]) -> DisplayedTrack? {
        var best: (index: Int, song: DisplayedTrack, distance: Double, studio: Bool)?
        for (index, song) in songs.enumerated() {
            guard passesGate(candidate: candidate, song: song) else { continue }
            let distance = durationDistance(candidate: candidate, song: song)
            let studio = isStudioResult(song)
            if let current = best {
                if distance < current.distance {
                    best = (index, song, distance, studio)
                } else if distance == current.distance, studio, !current.studio {
                    best = (index, song, distance, studio)
                }
            } else {
                best = (index, song, distance, studio)
            }
        }
        return best?.song
    }

    /// 平台标原唱兜底（FR-REC-004）：只在没有任何候选过闸时调用。
    ///
    /// `resolved` 是候选搜索解析出的同歌候选池（按 `track.id` 索引；引擎用各候选搜索结果建池）。
    /// 在 `originalMark == .original` 的候选里，配对同歌、非片段、过歌手硬闸的池内曲目：
    /// 非 live 优先 → 候选时长更长优先 → 官方序稳定。没有 → nil。
    public static func fallbackOriginal(candidates: [RecognizeCandidate],
                                        resolved: [TrackID: DisplayedTrack])
        -> (candidate: RecognizeCandidate, track: DisplayedTrack)? {
        let pool = resolved.values.sorted { $0.id.key < $1.id.key }
        guard !pool.isEmpty else { return nil }
        var best: (candidate: RecognizeCandidate, track: DisplayedTrack,
                   live: Bool, duration: TimeInterval)?
        for candidate in candidates where candidate.originalMark == .original {
            guard let track = fallbackTrack(for: candidate, in: pool) else { continue }
            let live = isLiveCandidate(candidate) || isLiveTrack(track)
            let duration = candidate.duration > 0 ? candidate.duration
                : (track.duration > 0 ? track.duration : 0)
            if let current = best {
                if live != current.live {
                    if live { continue }
                } else if duration != current.duration {
                    if duration <= current.duration { continue }
                } else {
                    continue // 官方序稳定：先到先得
                }
            }
            best = (candidate, track, live, duration)
        }
        return best.map { (candidate: $0.candidate, track: $0.track) }
    }

    // MARK: - 其他版本（同歌不同版本；排除 main；去重；排序；≤10）

    public static func otherVersions(heard: RecognizeCandidate, main: DisplayedTrack?,
                                     pool: [(track: DisplayedTrack, mark: RecognizeOriginalMark)])
        -> [RecognizeVersionRow] {
        let heardKey = songGroupKey(heard.title)
        guard !heardKey.isEmpty else { return [] }
        let sameSong = pool.filter { songGroupKey($0.track.title) == heardKey }
        guard !sameSong.isEmpty else { return [] }

        // 同歌参照时长：pool 同歌时长 + main/heard 时长（众数桶优先，否则中位数；无 → 仅按 <90s）。
        var referenceDurations = sameSong.map(\.track.duration)
        if let main { referenceDurations.append(main.duration) }
        referenceDurations.append(heard.duration)
        let reference = referenceDuration(referenceDurations)

        // 排除与 main 同一录音（双向 verdict + sameRecording 容差）。
        var candidates: [(track: DisplayedTrack, mark: RecognizeOriginalMark, order: Int)] = []
        for (order, entry) in sameSong.enumerated() {
            if let main {
                if main.id == entry.track.id { continue }
                if isDuplicateRecording(main, entry.track) { continue }
            }
            candidates.append((track: entry.track, mark: entry.mark, order: order))
        }

        // 去重：与已保留行按同一「同录音」口径（双向 verdict；首次出现优先）。
        var kept: [(track: DisplayedTrack, mark: RecognizeOriginalMark, order: Int)] = []
        for entry in candidates {
            let duplicate = kept.contains { existing in
                existing.track.id == entry.track.id || isDuplicateRecording(existing.track, entry.track)
            }
            if !duplicate { kept.append(entry) }
        }

        // 排序：平台原唱优先 → 与 heard 同歌手优先 → studio 优先 → 时长升序 → 原序稳定。
        let heardHasSingers = !IdentityEngine.singerTokens(heard.artists).isEmpty
        let ranked = kept.sorted { lhs, rhs in
            let lhsOriginal = lhs.mark == .original
            let rhsOriginal = rhs.mark == .original
            if lhsOriginal != rhsOriginal { return lhsOriginal }
            let lhsSinger = heardHasSingers && sameSinger(heard: heard, track: lhs.track)
            let rhsSinger = heardHasSingers && sameSinger(heard: heard, track: rhs.track)
            if lhsSinger != rhsSinger { return lhsSinger }
            let lhsStudio = isStudioResult(lhs.track, reference: reference)
            let rhsStudio = isStudioResult(rhs.track, reference: reference)
            if lhsStudio != rhsStudio { return lhsStudio }
            if lhs.track.duration != rhs.track.duration {
                return lhs.track.duration < rhs.track.duration
            }
            return lhs.order < rhs.order
        }
        return ranked.prefix(RecognizePolicies.otherVersionsLimit).map { entry in
            RecognizeVersionRow(
                track: entry.track,
                badge: badge(mark: entry.mark, track: entry.track, reference: reference))
        }
    }

    // MARK: - 标签与形态（只认平台证据；unknown 永不出原唱）

    /// 单条徽标。`reference` 为同歌参照时长（nil → 仅按 <90s 判片段）；
    /// `originalArtist` 仅当平台给出「原唱是谁」的证据时传（酷狗 `is_original` 不带原唱歌手，默认 nil）。
    public static func badge(mark: RecognizeOriginalMark, track: DisplayedTrack,
                             reference: TimeInterval? = nil,
                             originalArtist: String? = nil) -> String? {
        let trackForm = form(track: track, reference: reference)
        switch mark {
        case .cover:
            if let artist = originalArtist?.trimmingCharacters(in: .whitespacesAndNewlines),
               !artist.isEmpty {
                return RecognizeCopy.badgeCoverWithOriginal(artist)
            }
            return RecognizeCopy.badgeCover
        case .original:
            if trackForm == .clip { return RecognizeCopy.badgeClip }
            if trackForm == .live { return RecognizeCopy.badgeOriginalLive }
            return RecognizeCopy.badgeOriginal
        case .variant:
            if trackForm == .clip { return RecognizeCopy.badgeClip }
            if trackForm == .live { return RecognizeCopy.badgeOriginalLive }
            return RecognizeCopy.badgeVariant
        case .unknown:
            if trackForm == .clip { return RecognizeCopy.badgeClip }
            if isVariantMetadata(track: track, trackForm: trackForm) {
                return RecognizeCopy.badgeVariant
            }
            return nil
        }
    }

    /// 主结果徽标：平台证据来自 `heard` 候选，形态来自 `main` 曲目；
    /// 参照时长取 `heard.duration`（兜底到更短版本时也能判出片段）。
    public static func mainBadge(heard: RecognizeCandidate, main: DisplayedTrack?) -> String? {
        guard let main else { return nil }
        let reference: TimeInterval? = heard.duration > 0 ? heard.duration : nil
        return badge(mark: heard.originalMark, track: main, reference: reference)
    }

    /// 平台形态：片段（时长 < 90s 或 < 参照 - 40s）→ live（标题/专辑现场词）→ studio。
    public static func form(track: DisplayedTrack, reference: TimeInterval? = nil) -> RecognizeTrackForm {
        if isClipDuration(track.duration, reference: reference) { return .clip }
        if looksLive(title: track.title, album: track.album) { return .live }
        return .studio
    }

    /// 旧 `OriginalRules.looksLive` 词表：现场/演唱会/…/第 N 期 + 拉丁 live/concert/unplugged（词边界；含 `Live版`）。
    public static func looksLive(title: String, album: String) -> Bool {
        let text = "\(title) \(album)"
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if liveCJKTerms.contains(where: { text.contains($0) }) { return true }
        if containsLivePeriod(text) { return true }
        let lowered = text.lowercased()
        for word in liveLatinWords where containsLatinWord(lowered, word: word) {
            return true
        }
        return false
    }

    /// 平台元数据版本词（标题/专辑的版本类或专辑合辑/翻唱/cover/伴奏/纯音乐）。
    public static func variantTitle(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return IdentityEngine.classifyVersion(trimmed) != .studio
    }

    // MARK: - 识别依据（模板在 RecognizeCopy；这里只拼）

    public static func evidence(heard: RecognizeCandidate, main: DisplayedTrack?,
                                channel: RecognizeChannel, earlyHit: Bool) -> String {
        var parts: [String] = []
        parts.append(RecognizeCopy.channelName(channel))
        parts.append(RecognizeCopy.evidenceHeard(title: heard.title, artist: heard.artistLine))
        if heard.duration > 0 {
            parts.append(RecognizeCopy.evidenceDuration(heard.duration))
        }
        if let main, isDifferentFromHeard(heard: heard, main: main) {
            parts.append(RecognizeCopy.evidencePlaying(title: main.title, artist: main.artistLine))
        }
        if earlyHit { parts.append(RecognizeCopy.evidenceEarlyHit) }
        return RecognizeCopy.evidencePrefix + parts.joined(separator: RecognizeCopy.evidenceSeparator)
    }

    // MARK: - 搜索词（候选解析 / 宽搜；全引擎统一 `recordHistory: false`）

    /// 候选解析词：`"title artistLine"`（歌手为空则只 title）。
    public static func searchText(for candidate: RecognizeCandidate) -> String {
        let title = candidate.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = candidate.artistLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if artist.isEmpty { return title }
        if title.isEmpty { return artist }
        return "\(title) \(artist)"
    }

    /// 宽搜词：`baseTitle(heard.title)`；剥完为空则返回空串（引擎跳过宽搜）。
    public static func broadSearchText(heard: RecognizeCandidate) -> String {
        IdentityEngine.baseTitle(heard.title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 同歌参照时长（纯函数）

    /// 同歌参照：优先唯一众数桶（5s 桶、至少 2 条）的中位数；否则长于等于 90s 的时长中位数；再否则全体中位数；空 → nil。
    public static func referenceDuration(_ durations: [TimeInterval]) -> TimeInterval? {
        let known = durations.filter { $0.isFinite && $0 > 0 }
        guard !known.isEmpty else { return nil }
        var buckets: [Int: [TimeInterval]] = [:]
        for duration in known {
            buckets[Int(duration / RecognizePolicies.recordingBucketSeconds), default: []].append(duration)
        }
        if let bestCount = buckets.values.map(\.count).max(), bestCount >= 2 {
            let bestBuckets = buckets.filter { $0.value.count == bestCount }
            if bestBuckets.count == 1, let members = bestBuckets.values.first {
                return median(members)
            }
        }
        let long = known.filter { $0 >= RecognizePolicies.clipAbsoluteSeconds }
        return median(long.isEmpty ? known : long)
    }

}

// MARK: - 内部辅助（同文件扩展：G06 单类型 ≤400 行；不新增对外 API）

extension RecognizeRules {
    // MARK: 私有：resolve 闸

    private static func passesGate(candidate: RecognizeCandidate, song: DisplayedTrack) -> Bool {
        // 片段不当主结果：听到的是片段候选 / 结果是片段版本或不足 90s。
        guard candidate.recordingRef.versionClass != .clip else { return false }
        guard !(candidate.duration > 0 && candidate.duration < RecognizePolicies.clipAbsoluteSeconds) else {
            return false
        }
        guard song.recordingRef.versionClass != .clip else { return false }
        guard !(song.duration > 0 && song.duration < RecognizePolicies.clipAbsoluteSeconds) else {
            return false
        }
        // 歌手硬闸：候选与结果任一侧无歌手，或两边歌手不匹配 → 不自动播（FR-REC-005）。
        let candidateSingers = IdentityEngine.singerTokens(candidate.artists)
        guard !candidateSingers.isEmpty else { return false }
        let songSingers = IdentityEngine.singerTokens(song.artists)
        guard !songSingers.isEmpty else { return false }
        guard IdentityEngine.singerMatches(candidate.artists, song.artists) else { return false }
        // 候选时长未知 → 宁缺毋滥，不当主结果。
        guard candidate.duration > 0 else { return false }
        // 身份/版本闸（唯一身份源；versionAllows 挡 live/cover/inst/remix/clip）。
        let verdict = IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                                             tolerance: RecognizePolicies.durationTolerance)
        guard verdict.isSame else { return false }
        // 时长闸：两边都已知 ≤ 5s；结果时长未知时按标题证据通过（verdict 已判）。
        if song.duration > 0 {
            guard abs(candidate.duration - song.duration) <= RecognizePolicies.durationTolerance else {
                return false
            }
        }
        return true
    }

    private static func durationDistance(candidate: RecognizeCandidate, song: DisplayedTrack) -> Double {
        guard candidate.duration > 0, song.duration > 0 else { return .infinity }
        return abs(candidate.duration - song.duration)
    }

    // MARK: - 私有：同歌分组 / 歌手 / 形态

    /// 同歌分组键：`identityKey(baseTitle(title))`（唯一身份源 + 基础标题；G09 不另造身份）。
    private static func songGroupKey(_ title: String) -> String {
        IdentityEngine.identityKey(title: IdentityEngine.baseTitle(title))
    }

    private static func isSameSong(candidateTitle: String, track: DisplayedTrack) -> Bool {
        let key = songGroupKey(candidateTitle)
        guard !key.isEmpty else { return false }
        return songGroupKey(track.title) == key
    }

    private static func sameSinger(heard: RecognizeCandidate, track: DisplayedTrack) -> Bool {
        let heardSingers = IdentityEngine.singerTokens(heard.artists)
        let trackSingers = IdentityEngine.singerTokens(track.artists)
        guard !heardSingers.isEmpty, !trackSingers.isEmpty else { return false }
        return IdentityEngine.singerMatches(heard.artists, track.artists)
    }

    /// 严格歌手硬闸：候选与曲目任一侧无歌手，或两边不匹配 → 不通过。
    private static func passesSingerGate(candidate: RecognizeCandidate, track: DisplayedTrack) -> Bool {
        let candidateSingers = IdentityEngine.singerTokens(candidate.artists)
        guard !candidateSingers.isEmpty else { return false }
        let trackSingers = IdentityEngine.singerTokens(track.artists)
        guard !trackSingers.isEmpty else { return false }
        return IdentityEngine.singerMatches(candidate.artists, track.artists)
    }

    /// 同录音口径：双向 `verdict` + `sameRecording` 容差（不另造 recordingKey；G09 不叫 sameRecording）。
    private static func isDuplicateRecording(_ lhs: DisplayedTrack, _ rhs: DisplayedTrack) -> Bool {
        if lhs.id == rhs.id { return true }
        let forward = IdentityEngine.verdict(lhs.recordingRef, rhs.recordingRef,
                                             tolerance: DurationTolerance.sameRecording)
        if forward.isSame { return true }
        let backward = IdentityEngine.verdict(rhs.recordingRef, lhs.recordingRef,
                                              tolerance: DurationTolerance.sameRecording)
        return backward.isSame
    }

    private static func isClipDuration(_ duration: TimeInterval, reference: TimeInterval?) -> Bool {
        guard duration > 0, duration.isFinite else { return false }
        if duration < RecognizePolicies.clipAbsoluteSeconds { return true }
        if let reference, reference > 0, duration < reference - RecognizePolicies.clipVsReferenceSeconds {
            return true
        }
        return false
    }

    private static func isLiveTrack(_ track: DisplayedTrack) -> Bool {
        looksLive(title: track.title, album: track.album)
    }

    private static func isLiveCandidate(_ candidate: RecognizeCandidate) -> Bool {
        looksLive(title: candidate.title, album: candidate.album)
    }

    private static func isVariantMetadata(track: DisplayedTrack, trackForm: RecognizeTrackForm) -> Bool {
        if trackForm == .live { return true }
        if variantTitle(track.title) { return true }
        if variantTitle(track.album) { return true }
        let album = track.album.lowercased()
        if !album.isEmpty, albumVariantWords.contains(where: { album.contains($0) }) { return true }
        return false
    }

    private static func isStudioResult(_ track: DisplayedTrack, reference: TimeInterval? = nil) -> Bool {
        let trackForm = form(track: track, reference: reference)
        return trackForm == .studio && !isVariantMetadata(track: track, trackForm: trackForm)
    }

    private static func fallbackTrack(for candidate: RecognizeCandidate,
                                      in pool: [DisplayedTrack]) -> DisplayedTrack? {
        var best: (track: DisplayedTrack, live: Bool, duration: TimeInterval)?
        for track in pool {
            guard isSameSong(candidateTitle: candidate.title, track: track) else { continue }
            guard track.recordingRef.versionClass != .clip else { continue }
            guard !isClipDuration(track.duration, reference: nil) else { continue }
            guard passesSingerGate(candidate: candidate, track: track) else { continue }
            let trackForm = form(track: track, reference: nil)
            // 翻唱/伴奏/remix 等变体不能当「原唱」兜底；live（原唱现场）允许但降权（非 live 优先）。
            if trackForm != .live, isVariantMetadata(track: track, trackForm: trackForm) { continue }
            let live = isLiveTrack(track)
            let duration = track.duration > 0 ? track.duration : 0
            if let current = best {
                if live != current.live {
                    if live { continue }
                } else if duration != current.duration {
                    if duration <= current.duration { continue }
                } else {
                    continue
                }
            }
            best = (track, live, duration)
        }
        return best?.track
    }

    private static func isDifferentFromHeard(heard: RecognizeCandidate, main: DisplayedTrack) -> Bool {
        if main.title.trimmingCharacters(in: .whitespacesAndNewlines)
            != heard.title.trimmingCharacters(in: .whitespacesAndNewlines) {
            return true
        }
        if main.artistLine.trimmingCharacters(in: .whitespacesAndNewlines)
            != heard.artistLine.trimmingCharacters(in: .whitespacesAndNewlines) {
            return true
        }
        if heard.duration > 0, main.duration > 0,
           abs(heard.duration - main.duration) > RecognizePolicies.durationTolerance {
            return true
        }
        return false
    }

    private static func median(_ values: [TimeInterval]) -> TimeInterval {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - 私有：Live 词表（旧 OriginalRules.looksLive 移植；只在 RecognizeRules 里用，不改 classifyVersion）

    private static let liveCJKTerms: [String] = [
        "现场", "演唱会", "音乐会", "音乐节", "歌会", "巡演", "晚会", "春晚", "跨年",
        "盛典", "颁奖", "综艺", "节目", "直播", "星乐坊", "市集", "派对", "音乐汇",
    ]
    private static let liveLatinWords: [String] = ["live", "concert", "unplugged"]
    private static let livePeriodDigits = Set("0123456789一二三四五六七八九十百")

    private static let albumVariantWords: [String] = ["合辑", "翻唱", "cover", "伴奏", "纯音乐"]

    private static func containsLivePeriod(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count >= 3 else { return false }
        for index in 0..<(chars.count - 2) where chars[index] == "第" {
            var cursor = index + 1
            var sawNumber = false
            while cursor < chars.count, livePeriodDigits.contains(chars[cursor]) {
                sawNumber = true
                cursor += 1
            }
            if sawNumber, cursor < chars.count, chars[cursor] == "期" { return true }
        }
        return false
    }

    /// 拉丁词边界：左右不得是 ASCII 字母（`Live版` 的「版」不算字母 → 命中；`Alive` 不命中）。
    private static func containsLatinWord(_ lowered: String, word: String) -> Bool {
        let chars = Array(lowered)
        let target = Array(word)
        guard chars.count >= target.count else { return false }
        for index in 0...(chars.count - target.count) {
            guard Array(chars[index..<(index + target.count)]) == target else { continue }
            let before = index > 0 ? chars[index - 1] : nil
            let after = index + target.count < chars.count ? chars[index + target.count] : nil
            let beforeIsLetter = before.map { $0.isASCII && $0.isLetter } ?? false
            let afterIsLetter = after.map { $0.isASCII && $0.isLetter } ?? false
            if !beforeIsLetter && !afterIsLetter { return true }
        }
        return false
    }
}
