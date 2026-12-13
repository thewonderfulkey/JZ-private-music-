import Foundation

/// 取词流水线的唯一规则实现（§5.7）：身份闸 → 逐字优先 → 官方优先 → 行数阈值 → 对齐。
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

    // MARK: - 选词（D-02）

    /// 从本轮所有候选里定一份词，或说清为什么没有。
    public static func decide(_ candidates: [LyricsCandidate], song: RecordingRef,
                              audioDuration: TimeInterval) -> LyricsOutcome {
        guard !candidates.isEmpty else { return .empty(.noCandidate) }
        let admitted = candidates.filter { admit($0, song: song) }
        guard !admitted.isEmpty else { return .empty(.rejectedByIdentity) }

        let usable = admitted.filter {
            $0.lineCount >= LyricsPolicies.minimumLines(for: $0.role)
        }
        guard let best = usable.sorted(by: preferred).first else {
            return .empty(.tooFewLines)
        }
        return .loaded(aligned(best.document, audioDuration: audioDuration))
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

    // MARK: - 对齐（FR-LYR-010）

    /// 只按「来源声明的时长」有依据地换算；比例超出合理范围 = 来源根本不是这条录音，不换算。
    public static func aligned(_ document: LyricsDocument, audioDuration: TimeInterval) -> LyricsDocument {
        guard let sourceDuration = document.declaredDuration,
              sourceDuration > 0, audioDuration > 0 else { return document }
        guard abs(audioDuration - sourceDuration) > LyricsPolicies.alignmentTolerance else {
            return document
        }
        let ratio = audioDuration / sourceDuration
        guard ratio >= LyricsPolicies.alignmentMinimumRatio,
              ratio <= LyricsPolicies.alignmentMaximumRatio else { return document }
        let lines = document.lines.map { line -> LyricLine in
            let start = Int((Double(line.startMs) * ratio).rounded())
            let words = line.words.map { word in
                LyricWord(text: word.text,
                          startMs: Int((Double(word.startMs) * ratio).rounded()),
                          durationMs: Int((Double(word.durationMs) * ratio).rounded()))
            }
            return LyricLine(startMs: start, text: line.text, words: words)
        }
        let info = AlignmentInfo(sourceDuration: sourceDuration,
                                 audioDuration: audioDuration, ratio: ratio)
        return LyricsDocument(lines: lines, source: document.source,
                              alignment: info, declaredDuration: sourceDuration)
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
