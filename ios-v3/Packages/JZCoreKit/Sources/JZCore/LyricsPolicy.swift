import Foundation

/// 取词流水线的唯一规则实现（§5.7）：身份闸 → 内容质量闸 → 时长同版本闸 → 逐字优先 → 官方优先 → 行数阈值。
/// 宁缺勿错：坏词/版本对不上的词直接拒，不再按比例拉伸行时间。
/// 这里只有规则，没有网络、没有缓存、没有 UI。
public enum LyricsPolicy {
    // MARK: - 身份闸（FR-LYR-002/009）

    /// 这条候选是不是这首歌的歌词。
    /// 双向都过才收：只单向判会把「live 的词贴到 studio」放进来（IdentityEngine 的 versionAllows 是有方向的）。
    public static func admit(_ candidate: LyricsCandidate, song: RecordingRef) -> Bool {
        guard let claimed = candidate.claimedIdentity else {
            // 只有「按平台 id 精确取」的官方词允许不自报身份：id 就是身份
            return candidate.role == .official
        }
        let forward = IdentityEngine.verdict(claimed, song)
        guard forward.isSame else { return false }
        let backward = IdentityEngine.verdict(song, claimed)
        return backward.isSame
    }

    // MARK: - 纯音乐声明（T94）

    /// 标题/专辑里的显式纯音乐版本词。只收明确声明，不按“找不到词”猜，
    /// 也不收裸的“钢琴/吉他”（例如《吉他手》是有人声的歌）。
    private static let instrumentalMarkers: [String] = [
        "纯音乐", "伴奏", "消音", "八音盒", "钢琴版", "钢琴曲", "吉他版", "古筝版", "演奏版", "轻音乐",
        "instrumental", "karaoke", "off vocal", "offvocal", "ktv",
        "inst.", "(inst)", "（inst）", "[inst]",
    ]

    /// 这首歌是否被显式声明为纯音乐：标题/专辑的明确版本词，或曲风标签里的「纯音乐」。
    /// 纯音乐被词源找不到歌词是正常状态，不该提示“没找到 + 重试”。
    public static func isInstrumental(title: String, album: String = "",
                                      genreTags: [String] = []) -> Bool {
        if GenreVocabulary.declaresInstrumental(genreTags) { return true }
        let text = (title + " " + album)
            .precomposedStringWithCanonicalMapping
            .lowercased()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return instrumentalMarkers.contains { text.contains($0) }
    }

    /// 平台把「纯音乐，请欣赏」+ 制作名单当作歌词返回（T94）：这不是可唱的歌词，按纯音乐处理。
    /// 只对短文档（≤ instrumentalNoticeMaxLines 行）且命中完整声明短语/整行声明才判定，
    /// 避免把短歌词里偶然出现“纯音乐/无歌词”的句子误判。
    public static func isInstrumentalNotice(_ document: LyricsDocument) -> Bool {
        let lines = document.lines.map {
            $0.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }.filter { !$0.isEmpty }
        guard !lines.isEmpty, lines.count <= LyricsPolicies.instrumentalNoticeMaxLines else {
            return false
        }
        let exactLines: Set<String> = ["纯音乐", "纯音乐版", "instrumental", "无歌词", "没有填词"]
        let phrases = [
            "纯音乐，请欣赏", "纯音乐请欣赏", "纯音乐,请欣赏", "纯音乐 请欣赏",
            "此歌曲为没有填词的纯音乐", "没有填词的纯音乐", "纯音乐，无歌词", "纯音乐无歌词",
            "此歌曲为纯音乐", "这首歌是纯音乐", "本歌曲为纯音乐",
        ]
        return lines.contains { line in
            exactLines.contains(line) || phrases.contains(where: { line.contains($0) })
        }
    }

    // MARK: - 内容质量闸（KB-0039：本地坏词也统一过闸，宁缺勿错）

    /// 一字一行展开的坏 LRC 检查（纯函数，全部词源含本地旁车统一过闸）。
    /// 判据来自 2026-12-29 真机 662 首有词库实测：三条规则只命中 3 首坏词、0 首正常词误杀。
    public static func qualityIssue(_ document: LyricsDocument) -> LyricsQualityIssue? {
        let texts = document.lines.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var maxRun = 0
        var run = 0
        var previous: String?
        var rapidRepeats = 0
        for (index, text) in texts.enumerated() {
            if !text.isEmpty, text == previous {
                run += 1
            } else {
                run = 1
            }
            if !text.isEmpty { maxRun = max(maxRun, run) }
            if index > 0, !text.isEmpty, text == texts[index - 1],
               document.lines[index].startMs - document.lines[index - 1].startMs
                <= LyricsPolicies.qualityRapidRepeatGapMs {
                rapidRepeats += 1
            }
            previous = text
        }
        if maxRun >= LyricsPolicies.qualityMaxRepeatedRun { return .longRepeatedRun }
        if rapidRepeats >= LyricsPolicies.qualityRapidRepeatCount { return .rapidRepeatedLines }
        let nonEmpty = texts.filter { !$0.isEmpty }
        if nonEmpty.count >= LyricsPolicies.qualityDistinctMinimumLines,
           Set(nonEmpty).count <= max(LyricsPolicies.qualityDistinctFloor,
                                      nonEmpty.count / LyricsPolicies.qualityDistinctDivisor) {
            return .tooFewDistinctLines
        }
        return nil
    }

    // MARK: - 时长同版本闸（FR-LYR-010：宁缺勿错，不做比例拉伸）

    /// 词源声明时长与实际音频是否同一条录音（容差 = 身份引擎的同录音口径）。
    /// nil = 没有时长依据，不因时长拒；超出容差 = 版本不同，拒绝而不是拉伸。
    public static func isDurationCompatible(_ document: LyricsDocument,
                                            audioDuration: TimeInterval) -> Bool {
        guard let sourceDuration = document.declaredDuration,
              sourceDuration > 0, audioDuration > 0 else { return true }
        return abs(audioDuration - sourceDuration) <= LyricsPolicies.alignmentTolerance
    }

    /// 供写回/缓存等复用：内容质量过闸且时长同版本。
    public static func isTrustworthy(_ document: LyricsDocument,
                                     audioDuration: TimeInterval) -> Bool {
        qualityIssue(document) == nil && isDurationCompatible(document, audioDuration: audioDuration)
    }

    // MARK: - 选词（D-02）

    /// 从本轮所有候选里定一份词，或说清为什么没有。
    public static func decide(_ candidates: [LyricsCandidate], song: RecordingRef,
                              audioDuration: TimeInterval) -> LyricsOutcome {
        guard !candidates.isEmpty else { return .empty(.noCandidate) }
        let admitted = candidates.filter { admit($0, song: song) }
        guard !admitted.isEmpty else { return .empty(.rejectedByIdentity) }

        let qualityPassed = admitted.filter { qualityIssue($0.document) == nil }
        let durationPassed = qualityPassed.filter {
            isDurationCompatible($0.document, audioDuration: audioDuration)
        }
        let usable = durationPassed.filter {
            $0.lineCount >= LyricsPolicies.minimumLines(for: $0.role)
        }
        guard let best = usable.sorted(by: preferred).first else {
            if qualityPassed.count < admitted.count { return .empty(.rejectedByQuality) }
            if durationPassed.count < qualityPassed.count { return .empty(.rejectedByDuration) }
            return .empty(.tooFewLines)
        }
        return .loaded(best.document)
    }

    /// 逐字 > 行级；同档下官方 > 名字搜 > 公益；再按行数多者优先。
    public static func preferred(_ lhs: LyricsCandidate, _ rhs: LyricsCandidate) -> Bool {
        if lhs.document.hasWordLevel != rhs.document.hasWordLevel {
            return lhs.document.hasWordLevel
        }
        if lhs.role.rank != rhs.role.rank {
            return lhs.role.rank < rhs.role.rank
        }
        if lhs.lineCount != rhs.lineCount {
            return lhs.lineCount > rhs.lineCount
        }
        return lhs.source.rawValue < rhs.source.rawValue
    }

    // MARK: - 当前行（FR-LYR-004/005）

    /// 播放位置 → 行下标。`offset.milliseconds` 为正 = 歌词提前（显示更靠后的行）。
    /// 位置在首行之前返回 nil（不硬贴第一行）。
    public static func lineIndex(at position: TimeInterval, in lines: [LyricLine],
                                 offset: LyricsOffset = .zero) -> Int? {
        guard !lines.isEmpty else { return nil }
        let target = milliseconds(fromTimeInterval: position) + offset.milliseconds
        guard let first = lines.first, target >= first.startMs else { return nil }
        var low = 0
        var high = lines.count - 1
        var answer = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].startMs <= target {
                answer = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return answer
    }

    /// 当前行结束后、下一行开始前算「正在唱这一行」；用于逐字染色的行内进度。
    public static func lineProgress(at position: TimeInterval, line: LyricLine,
                                    offset: LyricsOffset = .zero) -> Double {
        let target = milliseconds(fromTimeInterval: position) + offset.milliseconds
        guard let last = line.words.last else { return 0 }
        let span = Double(last.endMs - line.startMs)
        guard span > 0 else { return 0 }
        return min(max(Double(target - line.startMs) / span, 0), 1)
    }
}
