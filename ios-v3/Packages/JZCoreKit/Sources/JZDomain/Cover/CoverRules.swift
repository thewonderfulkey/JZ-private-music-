import Foundation
import JZCore

// MARK: - 封面身份闸（严格；复用 IdentityEngine，不另写相似度/版本判定）

/// 封面候选身份判定（唯一规则；纯函数、可测）。
///
/// 比播放身份更严（宁缺毋滥）：
/// - 候选必须有可用的远程封面 URL（http→https、拒歌手头像/旧图床）；
/// - 版本类必须一致（studio↔studio、live↔live、伴奏↔伴奏、DJ↔DJ…）：Live 歌不配 Studio 封面；
/// - 歌手两侧都要有 token 且 `IdentityEngine.singerMatches`（空歌手候选不得靠歌名混过）；
/// - 歌名证据只收 `.exactTitle` / `.containedTitle`；拒绝 `.similarTitle`（相似度）与 `.albumDuration`（仅专辑+时长）；
/// - 时长两侧都 >0 时沿用 `IdentityEngine.verdict` 的 4s 同录音容差；候选时长 0（搜索常见）允许靠标题+歌手+版本过闸。
public enum CoverMatch {
    /// 可用的远程封面 URL（只收 http(s)；拒收歌手头像/旧图床；本地路径不作为搜索候选）。
    public static func acceptableRemoteURL(_ raw: String?) -> String? {
        guard let raw, let source = CoverPolicy.acceptedExistingSource(raw) else { return nil }
        guard case .remote(let url) = source else { return nil }
        return url
    }

    /// 版本类必须一致（歌名 + 专辑一起判，现场专辑里歌名没写 Live 也不能配 studio 封面）。
    static func versionCompatible(sourceTitle: String, sourceAlbum: String = "",
                                  candidateTitle: String, candidateAlbum: String = "") -> Bool {
        IdentityEngine.classifyVersion(sourceTitle, album: sourceAlbum)
            == IdentityEngine.classifyVersion(candidateTitle, album: candidateAlbum)
    }

    public static func accepts(source: DisplayedTrack, candidate: DisplayedTrack) -> Bool {
        guard acceptableRemoteURL(candidate.coverURL) != nil else { return false }
        guard versionCompatible(sourceTitle: source.title, sourceAlbum: source.album,
                                candidateTitle: candidate.title,
                                candidateAlbum: candidate.album) else {
            return false
        }
        guard !IdentityEngine.singerTokens(source.artists).isEmpty,
              !IdentityEngine.singerTokens(candidate.artists).isEmpty,
              IdentityEngine.singerMatches(source.artists, candidate.artists) else {
            return false
        }
        let verdict = IdentityEngine.verdict(source.recordingRef, candidate.recordingRef)
        guard verdict.isSame, let evidence = verdict.evidence else { return false }
        switch evidence {
        case .exactTitle, .containedTitle:
            return true
        case .similarTitle, .albumDuration:
            return false
        }
    }

    /// 在候选里按顺序挑第一条过身份闸、且 URL 可用/未被判死的封面 URL。
    public static func pickFirstCoverURL(from candidates: [DisplayedTrack],
                                         for source: DisplayedTrack,
                                         deadURLs: Set<String> = []) -> String? {
        for candidate in candidates {
            guard let url = acceptableRemoteURL(candidate.coverURL) else { continue }
            if deadURLs.contains(url) { continue }
            if accepts(source: source, candidate: candidate) { return url }
        }
        return nil
    }
}

// MARK: - 解析缓存 / 失败缓存 / 死链（纯值类型 + 纯规则）

public enum CoverFailureKind: String, Codable, Equatable, Sendable {
    /// 所有腿都正常返回但没有通过身份闸的封面 → 24h 内不重跑搜索链。
    case hard
    /// 超时/网络等瞬态失败 → 5min→30min 退避。
    case transient
}

public struct CoverSuccessEntry: Codable, Equatable, Sendable {
    public let url: String
    public let source: String
    public let resolvedAt: Date

    public init(url: String, source: String, resolvedAt: Date) {
        self.url = url
        self.source = source
        self.resolvedAt = resolvedAt
    }
}

public struct CoverFailureEntry: Codable, Equatable, Sendable {
    public let kind: CoverFailureKind
    public let failedAt: Date
    public let retryAt: Date
    public let attempts: Int

    public init(kind: CoverFailureKind, failedAt: Date, retryAt: Date, attempts: Int) {
        self.kind = kind
        self.failedAt = failedAt
        self.retryAt = retryAt
        self.attempts = attempts
    }
}

/// 封面解析缓存落盘载荷（`Library/Caches/Covers/resolutions.json`；可随时清空，不影响记录/旁车）。
public struct CoverCacheState: Codable, Equatable, Sendable {
    public var successes: [String: CoverSuccessEntry]
    public var failures: [String: CoverFailureEntry]
    public var deadURLs: [String: Date]

    public init(successes: [String: CoverSuccessEntry] = [:],
                failures: [String: CoverFailureEntry] = [:],
                deadURLs: [String: Date] = [:]) {
        self.successes = successes
        self.failures = failures
        self.deadURLs = deadURLs
    }

    public static let empty = CoverCacheState()
}

/// 缓存/死链/退避的唯一纯规则（actor 只做编排与持久化；单测用注入 `now` 锁死 TTL）。
public enum CoverCacheRules {
    /// 命中且未过期的成功 URL；过期/不存在 → nil。
    public static func successURL(for key: String, in state: CoverCacheState, now: Date) -> String? {
        guard let entry = state.successes[key] else { return nil }
        let expires = entry.resolvedAt.addingTimeInterval(CoverPolicy.successTTL)
        return now < expires ? entry.url : nil
    }

    /// 仍在退避期内的失败记录；过期/不存在 → nil（允许重新解析）。
    public static func activeFailure(for key: String, in state: CoverCacheState,
                                     now: Date) -> CoverFailureEntry? {
        guard let entry = state.failures[key] else { return nil }
        return now < entry.retryAt ? entry : nil
    }

    /// URL 是否在死链 TTL 内（按归一化后的地址比较；调用方负责归一化）。
    public static func isDeadURL(_ url: String, in state: CoverCacheState, now: Date) -> Bool {
        guard let at = state.deadURLs[url] else { return false }
        return now < at.addingTimeInterval(CoverPolicy.deadURLTTL)
    }

    /// 记录成功：清 key 的失败记录；成功 URL 从死链表移除（源又验证可用）。
    public static func recordSuccess(key: String, url: String, source: String,
                                     now: Date, in state: inout CoverCacheState) {
        state.failures[key] = nil
        state.deadURLs[url] = nil
        state.successes[key] = CoverSuccessEntry(url: url, source: source, resolvedAt: now)
    }

    /// 记录硬失败（无匹配/所有源无图）：清掉同 key 旧成功；retryAt = now + 24h。
    public static func recordHardFailure(for key: String, now: Date,
                                         in state: inout CoverCacheState) {
        state.successes[key] = nil
        let attempts = (state.failures[key]?.attempts ?? 0) + 1
        state.failures[key] = CoverFailureEntry(
            kind: .hard,
            failedAt: now,
            retryAt: now.addingTimeInterval(CoverPolicy.hardFailureTTL),
            attempts: attempts)
    }

    /// 记录瞬态失败（超时/网络）：清掉同 key 旧成功；按 5min→30min 退避（用尽后保持 30min）。
    public static func recordTransientFailure(for key: String, now: Date,
                                              in state: inout CoverCacheState) {
        state.successes[key] = nil
        let attempts = (state.failures[key]?.attempts ?? 0) + 1
        let backoffs = CoverPolicy.transientBackoff
        let index = min(max(attempts - 1, 0), max(backoffs.count - 1, 0))
        let backoff = backoffs.isEmpty ? CoverPolicy.hardFailureTTL : backoffs[index]
        state.failures[key] = CoverFailureEntry(
            kind: .transient,
            failedAt: now,
            retryAt: now.addingTimeInterval(backoff),
            attempts: attempts)
    }

    /// 标记死链（图片 404/非图片/解码失败）；24h 内不再尝试该 URL。
    public static func markDeadURL(_ url: String, now: Date, in state: inout CoverCacheState) {
        state.deadURLs[url] = now
    }

    /// 某个 key 当前成功记录是否正是这个 URL；用于 `reportImageFailure` 判断是否清成功 + 退避。
    public static func successURL(for key: String, in state: CoverCacheState) -> String? {
        state.successes[key]?.url
    }

    /// 清理过期项并按上限裁剪（最早条目先淘汰）；在 load/save 时调用。
    public static func pruned(_ state: CoverCacheState, now: Date) -> CoverCacheState {
        var next = state
        next.successes = next.successes.filter {
            now < $0.value.resolvedAt.addingTimeInterval(CoverPolicy.successTTL)
        }
        next.failures = next.failures.filter { now < $0.value.retryAt }
        next.deadURLs = next.deadURLs.filter {
            now < $0.value.addingTimeInterval(CoverPolicy.deadURLTTL)
        }
        next.successes = trim(next.successes, limit: CoverPolicy.maxCacheEntries) {
            $0.resolvedAt
        }
        next.failures = trim(next.failures, limit: CoverPolicy.maxCacheEntries) {
            $0.retryAt
        }
        next.deadURLs = trim(next.deadURLs, limit: CoverPolicy.maxCacheEntries) { $0 }
        return next
    }

    private static func trim<Value>(_ map: [String: Value], limit: Int,
                                    date: (Value) -> Date) -> [String: Value] {
        guard map.count > limit, limit > 0 else { return map }
        let keep = map.sorted { date($0.value) > date($1.value) }.prefix(limit)
        return Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
    }
}

/// 解析缓存持久化端口（live 用 Caches 文件；测试用内存 fake；nil = 纯内存）。
public protocol CoverCachePersisting: Sendable {
    func loadState() async -> CoverCacheState
    func saveState(_ state: CoverCacheState) async
}
