import Foundation

/// 端上验真：容器魔数、体积÷时长反推码率、占位/加密/假 200 拒收。
/// 纯规则，不碰网络（FR-SRC-004/005/006；规则只有这一份）。
public enum StreamVerifier {
    // ── 容器嗅探 ──

    public static func sniffContainer(head: [UInt8]) -> AudioContainer {
        guard !head.isEmpty else { return .unknown }
        func at(_ index: Int) -> UInt8 { index < head.count ? head[index] : 0 }
        func has(_ text: String, from: Int = 0) -> Bool {
            let bytes = Array(text.utf8)
            guard head.count >= from + bytes.count else { return false }
            for (offset, value) in bytes.enumerated() where at(from + offset) != value {
                return false
            }
            return true
        }

        if has("fLaC") { return .flac }
        if has("OggS") { return .ogg }
        if has("RIFF"), has("WAVE", from: 8) { return .wav }
        if head.count >= 8, has("ftyp", from: 4) { return .m4a }
        if has("MAC ") { return .ape }
        if has("ID3") { return .mp3 }
        if at(0) == 0xFF {
            let second = at(1)
            if second == 0xFB || second == 0xF3 || second == 0xF2 || second == 0xFA {
                return .mp3
            }
            if second == 0xF1 || second == 0xF9 { return .aac }
        }
        // 头里带 ID3 标签的（有些源前面塞了 4K 封面）
        for offset in 1..<head.count where has("fLaC", from: offset) {
            return .flac
        }
        return .unknown
    }

    /// 假 200：返回一段 HTML / XML 而不是音频。
    public static func looksLikeMarkup(head: [UInt8]) -> Bool {
        guard !head.isEmpty else { return false }
        var index = 0
        // 跳过 BOM 与前导空白
        if head.count >= 3, head[0] == 0xEF, head[1] == 0xBB, head[2] == 0xBF { index = 3 }
        while index < head.count, head[index] == 0x20 || head[index] == 0x0A
                || head[index] == 0x0D || head[index] == 0x09 {
            index += 1
        }
        guard index < head.count, head[index] == UInt8(ascii: "<") else { return false }
        let text = String(decoding: head.prefix(256), as: UTF8.self).lowercased()
        return text.contains("<!doctype") || text.contains("<html")
            || text.contains("<?xml") || text.contains("<body")
            || text.contains("<head")
    }

    /// 加密包：QQ 的 .mgg / .mflac / O4M 系列，酷狗的 kgm 不在此列（取流阶段不会返回）。
    public static func isEncryptedPackage(url: URL, head: [UInt8]) -> Bool {
        let lowered = url.absoluteString.lowercased()
        if lowered.contains(".mgg") || lowered.contains(".mflac") { return true }
        if ["/o4m", "/o6m", "/o8m"].contains(where: { lowered.contains($0) }) { return true }
        guard head.count >= 4 else { return false }
        let magic = String(decoding: head.prefix(4), as: UTF8.self)
        return magic == "QMC0" || magic == "QMC1" || magic == "QMC2" || magic == "O4M "
    }

    // ── 码率与合理性 ──

    public static func kbps(totalBytes: Int64, duration: TimeInterval) -> Int64 {
        guard totalBytes > 0, duration > 0 else { return 0 }
        return Int64((Double(totalBytes) * 8.0 / duration / 1000.0).rounded())
    }

    public static func ceilingKbps(container: AudioContainer) -> Int64 {
        switch container {
        case .mp3: return StreamPolicies.mp3CeilingKbps
        case .flac, .wav, .ape: return StreamPolicies.losslessCeilingKbps
        case .m4a, .ogg, .aac: return StreamPolicies.lossyCeilingKbps
        case .unknown: return StreamPolicies.lossyCeilingKbps
        }
    }

    public static func isPlausible(kbps: Int64, container: AudioContainer) -> Bool {
        guard kbps > 0 else { return true }
        if kbps < StreamPolicies.minPlausibleKbps { return false }
        if kbps > ceilingKbps(container: container) { return false }
        return true
    }

    /// 已知占位提示音（固定体积），而这首本该是整首歌。
    public static func isPlaceholder(totalBytes: Int64, expectedDuration: TimeInterval) -> Bool {
        guard expectedDuration > StreamPolicies.clipHeaderSeconds else { return false }
        let delta = abs(totalBytes - StreamPolicies.placeholderBytes)
        return delta <= StreamPolicies.placeholderToleranceBytes
    }

    public static func durationMismatch(actual: TimeInterval, declared: TimeInterval) -> Bool {
        guard actual.isFinite, declared.isFinite, actual > 0, declared > 0 else { return false }
        return abs(actual - declared) > StreamPolicies.durationToleranceSeconds
    }

    /// 从 HTTP 响应构造实测事实；不是音频响应就返回 nil（等价于"这条源不可用"）。
    public static func facts(status: Int, headers: [String: String], head: [UInt8],
                             method: AudioFacts.Method,
                             declaredDuration: TimeInterval?) -> AudioFacts? {
        guard status == 206 || (200..<300).contains(status) else { return nil }
        let lowered = Dictionary(uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) })
        let contentType = (lowered["content-type"] ?? "").lowercased()
        let container = sniffContainer(head: head)
        let looksAudio = contentType.hasPrefix("audio/")
            || contentType.contains("octet-stream")
            || contentType.contains("mpeg")
            || container != .unknown
        guard looksAudio else { return nil }
        if looksLikeMarkup(head: head) { return nil }

        let totalBytes = totalBytes(headers: lowered, head: head)
        guard totalBytes > 0 else { return nil }
        let measured = declaredDuration.flatMap { $0 > 0 ? $0 : nil }
        return AudioFacts(container: container, totalBytes: totalBytes,
                          measuredKbps: kbps(totalBytes: totalBytes, duration: measured ?? 0),
                          measuredDuration: nil, method: method)
    }

    public static func totalBytes(headers: [String: String], head: [UInt8]) -> Int64 {
        let lowered = Dictionary(uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) })
        if let range = lowered["content-range"], let slash = range.lastIndex(of: "/"),
           let total = Int64(range[range.index(after: slash)...].trimmingCharacters(in: .whitespaces)) {
            return total
        }
        if let length = lowered["content-length"], let total = Int64(length) {
            return total
        }
        return Int64(head.count)
    }

    // ── 准入闸（FR-SRC-004/005/006）──

    public enum Admission: Equatable, Sendable {
        case admitted(AudioFacts)
        case rejected(AppFailure)
    }

    public static func admit(_ candidate: StreamCandidate, facts: AudioFacts,
                             expectedDuration: TimeInterval) -> Admission {
        if isEncryptedPackage(url: candidate.url, head: []) { return .rejected(.encryptedRejected) }
        if facts.container == .unknown, let declared = candidate.declaredContainer,
           declared != .unknown {
            return admitWithFacts(facts: AudioFacts(container: declared,
                                                    totalBytes: facts.totalBytes,
                                                    measuredKbps: facts.measuredKbps,
                                                    measuredDuration: facts.measuredDuration,
                                                    method: facts.method),
                                  expectedDuration: expectedDuration)
        }
        return admitWithFacts(facts: facts, expectedDuration: expectedDuration)
    }

    private static func admitWithFacts(facts: AudioFacts,
                                       expectedDuration: TimeInterval) -> Admission {
        guard StreamPolicies.playableContainers.contains(facts.container)
                || facts.container == .unknown else {
            return .rejected(.verifyFailed)
        }
        if isPlaceholder(totalBytes: facts.totalBytes, expectedDuration: expectedDuration) {
            return .rejected(.placeholderRejected)
        }
        let measuredKbps = facts.measuredKbps > 0
            ? facts.measuredKbps
            : kbps(totalBytes: facts.totalBytes, duration: expectedDuration)
        guard isPlausible(kbps: measuredKbps, container: facts.container) else {
            return .rejected(.verifyFailed)
        }
        let normalized = AudioFacts(container: facts.container, totalBytes: facts.totalBytes,
                                    measuredKbps: measuredKbps,
                                    measuredDuration: facts.measuredDuration,
                                    method: facts.method)
        return .admitted(normalized)
    }
}

/// 坏源黑名单：按当前曲记录 URL，切歌清空；同曲最多换 3 条（FR-SRC-007）。
public struct SourceBlacklist: Equatable, Sendable {
    private struct Entry: Equatable, Hashable, Sendable {
        let track: TrackID
        let url: URL
    }

    private var entries: [Entry] = []
    private var current: TrackID?

    public init() {}

    public func contains(track: TrackID, url: URL) -> Bool {
        entries.contains(Entry(track: track, url: url))
    }

    /// 换歌时清空（FR-SRC-007「切歌清空」）。
    public mutating func begin(_ track: TrackID) {
        guard current != track else { return }
        current = track
        entries.removeAll()
    }

    public mutating func add(track: TrackID, url: URL) {
        let entry = Entry(track: track, url: url)
        guard !entries.contains(entry) else { return }
        entries.append(entry)
    }

    public func count(for track: TrackID) -> Int {
        entries.count { $0.track == track }
    }

    public func exhausted(for track: TrackID) -> Bool {
        count(for: track) >= StreamPolicies.maxSameSongSwitches
    }

    /// 当前曲已经确认失效的源（交给取流引擎重新选源时排除；T46）。
    public func rejectedURLs(for track: TrackID) -> [URL] {
        entries.filter { $0.track == track }.map(\.url)
    }

    public mutating func reset() {
        entries.removeAll()
        current = nil
    }
}

/// 质量择优（FR-SRC-001 第 4 步；320k 优先，无损仅在只有无损时接受 D-03）。
public enum QualityPicker {
    public static func tier(for kbps: Int64, container: AudioContainer) -> QualityTier {
        if container.isLossless, kbps >= StreamPolicies.losslessFloorKbps { return .lossless }
        if kbps >= StreamPolicies.highTierKbps { return .high }
        return .standard
    }

    public static func score(_ audio: ResolvedAudio, want: QualityTier) -> Int {
        let actual = tier(for: audio.facts.measuredKbps, container: audio.facts.container)
        var score = 0
        switch actual {
        case .high:
            // 选无损时 320k 必须严格低于真无损（否则 100 打平、先到的 320k 会被当成无损档结果）。
            score += want == .lossless ? StreamPolicies.tierBonus - StreamPolicies.losslessPenalty
                                       : StreamPolicies.tierBonus
        case .standard:
            score += StreamPolicies.tierBonus / 2
        case .lossless:
            score += want == .lossless ? StreamPolicies.tierBonus
                                       : StreamPolicies.tierBonus - StreamPolicies.losslessPenalty
        }
        if audio.origin.isLocal { score += StreamPolicies.tierBonus }
        return score
    }

    /// 这条已验真音频是否达到所选档位：无损要求真无损容器 + 码率下限；高品允许高品或无损；
    /// 标准任意可播档位都算达到。下载选档判定唯一入口。
    public static func satisfies(_ audio: ResolvedAudio, want: QualityTier) -> Bool {
        tier(for: audio.facts.measuredKbps, container: audio.facts.container).rank >= want.rank
    }

    public static func best(_ candidates: [ResolvedAudio], want: QualityTier) -> ResolvedAudio? {
        candidates.max { lhs, rhs in
            score(lhs, want: want) < score(rhs, want: want)
        }
    }
}
