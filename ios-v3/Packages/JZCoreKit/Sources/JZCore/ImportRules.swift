import Foundation

/// 歌单导入（IMP）纯规则：链接识别、短链候选、时间归一化、Track 投影、去重/替换/截断、酷狗字段清洗。
///
/// 边界：
/// - 纯逻辑、无 I/O、不联网；短链 302 由 `PlaylistImportEngine` 经 `HTTPTransport` 做一次；
/// - 只认四家公开歌单（QQ/网易/酷我/酷狗）；单曲/专辑/歌手页必须拒绝；
/// - 歌单内去重只用 `TrackID` 精确匹配，不跑相似度/包含匹配（不另造身份口径；G09）；
/// - 数字/上限/错误码只从 `ImportPolicies` 来（G01）。
public struct PlaylistLink: Equatable, Hashable, Sendable {
    public let platform: MusicPlatform
    /// QQ mid 歌单号 / 网易 id / 酷我 pid / 酷狗 hash 或旧版 `gcid_...`（适配器再归一）。
    public let sourceID: String

    public init(platform: MusicPlatform, sourceID: String) {
        self.platform = platform
        self.sourceID = sourceID
    }
}

/// 导入 HTTP 请求默认头（导入链唯一一份；与既有 Search/Stream 的 UA 同值，不改变旧模块）。
public enum PlaylistImportHTTP {
    public static let mobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"
    public static let jsonAccept = "application/json, text/javascript, */*; q=0.01"
    public static let htmlAccept = "text/html,application/xhtml+xml,*/*;q=0.8"

    public static func jsonHeaders(referer: String) -> [String: String] {
        ["User-Agent": mobileUserAgent, "Accept": jsonAccept, "Referer": referer]
    }

    public static func htmlHeaders(referer: String?) -> [String: String] {
        var headers = ["User-Agent": mobileUserAgent, "Accept": htmlAccept]
        if let referer, !referer.isEmpty { headers["Referer"] = referer }
        return headers
    }
}

/// 链接识别 / 短链白名单（纯函数；旧版 14 条链接断言的口径 + 单曲/专辑页反例修正）。
public enum PlaylistLinkRules {
    private static let urlRegex: NSRegularExpression = {
        let pattern = #"(?i)https?://[^\s，。；、）】」』》"'<>\[\]{}]+"#
        // 常量正则写死在源码里；构造失败属于程序员错误，直接落库前暴露。
        return try! NSRegularExpression(pattern: pattern)
    }()

    private static let trailingPunctuation: Set<Character> = [".", ",", "!", "?", ";", ":", ")", "]", "}"]

    // MARK: 分享文案 → URL

    /// 从任意分享文案里提取所有候选 URL（去尾部英文标点；中文标点/空白为终止符）。
    public static func candidateURLs(in text: String) -> [URL] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)
        var out: [URL] = []
        for match in urlRegex.matches(in: trimmed, range: range) {
            var raw = ns.substring(with: match.range)
            while let last = raw.last, trailingPunctuation.contains(last) {
                raw.removeLast()
            }
            guard !raw.isEmpty, let url = URL(string: raw),
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                continue
            }
            out.append(url)
        }
        return out
    }

    // MARK: 入口：detect（长链） / shortLinkURL（短链）

    /// 从分享文案/单条链接中识别四家长链；短链返回 nil（由 `shortLinkURL(from:)` 处理）。
    public static func detect(_ text: String) -> PlaylistLink? {
        for url in candidateURLs(in: text) {
            if let link = detect(url: url) { return link }
        }
        return nil
    }

    /// 从分享文案/单条链接中找出白名单短链（`c6.y.qq.com` / `163cn.tv` / `t1.kugou.com`）。
    public static func shortLinkURL(from text: String) -> URL? {
        for url in candidateURLs(in: text) {
            if let short = shortLinkURL(from: url) { return short }
        }
        return nil
    }

    /// 识别单条长链；不识别短链、单曲/专辑/歌手/搜索页等。
    public static func detect(url: URL) -> PlaylistLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              components.user == nil, components.password == nil,
              let rawHost = components.host else { return nil }
        guard let host = normalizedHost(rawHost) else { return nil }

        let rawSegments = components.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        let segments = rawSegments.map { $0.lowercased() }
        var query = queryDictionary(components.queryItems)

        // 网易 hash 路由：`#/playlist?id=...`（query/path 在 fragment 里）；与主 query 合并。
        if let fragment = components.fragment, fragment.contains("?") {
            let tail = fragment.hasPrefix("/") ? fragment : "/" + fragment
            if let inner = URLComponents(string: tail) {
                for (key, value) in queryDictionary(inner.queryItems) { query[key] = value }
                let innerSegments = inner.path
                    .split(separator: "/", omittingEmptySubsequences: true)
                    .map { String($0).lowercased() }
                // 只用 fragment 的 playlist 段参与路径匹配；不改变原 path 的其它语义。
                return detectWith(host: host, segments: segments + innerSegments,
                                  rawSegments: rawSegments + inner.path
                                    .split(separator: "/", omittingEmptySubsequences: true).map(String.init),
                                  query: query)
            }
        }
        return detectWith(host: host, segments: segments, rawSegments: rawSegments, query: query)
    }

    /// 单条 URL 如果是白名单短链，返回规范化（https）后的短链。
    public static func shortLinkURL(from url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              components.user == nil, components.password == nil,
              let rawHost = components.host,
              let host = normalizedHost(rawHost) else { return nil }
        let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let isKnownShort: Bool
        if host == "c6.y.qq.com" {
            let hasPath = components.path.lowercased().hasPrefix("/base/fcgi-bin/u")
            let hasToken = (components.queryItems ?? []).contains {
                $0.name == "__" && !($0.value ?? "").isEmpty
            }
            isKnownShort = hasPath && hasToken
        } else if host == "163cn.tv" {
            isKnownShort = !trimmedPath.isEmpty
        } else if host == "t1.kugou.com" {
            isKnownShort = !trimmedPath.isEmpty
        } else {
            isKnownShort = false
        }
        guard isKnownShort else { return nil }
        var secured = components
        secured.scheme = "https"
        return secured.url
    }

    // MARK: 最终落地 host 校验（短链展开后）

    /// 最终落地 URL 只接受 https + 四家已知长链域名（不含 `163cn.tv` 短链域）。
    public static func isAllowedFinalURL(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.user == nil, components.password == nil,
              components.port == nil || components.port == ImportPolicies.httpsPort,
              let rawHost = components.host,
              let host = normalizedHost(rawHost) else { return false }
        return isAllowedFinalHost(host)
    }

    public static func isAllowedFinalHost(_ rawHost: String) -> Bool {
        guard let host = normalizedHost(rawHost) else { return false }
        return hostIs(host, "qq.com") || hostIs(host, "163.com")
            || hostIs(host, "kuwo.cn") || hostIs(host, "kugou.com")
    }

    // MARK: 平台路径/query 解析（严格路径白名单）

    private static func detectWith(host: String, segments: [String], rawSegments: [String],
                                   query: [String: String]) -> PlaylistLink? {
        if hostIs(host, "qq.com") {
            // QQ：认歌单分享页（`taoge.html?id=`，QQ App 实际分享形态）/ 网页版 playlist 路径；
            // `songDetail?id=`、`/song`、`/album`、`/singer` 等不认（旧版只看 query，会误认单曲/专辑）。
            let isPlaylistPath = segments.contains {
                $0 == "playlist" || $0.hasPrefix("playlist.") || $0 == "taoge.html"
            }
            guard isPlaylistPath else { return nil }
            if let raw = query["id"] ?? query["disstid"] ?? query["songlistid"],
               let id = digits(raw) {
                return PlaylistLink(platform: .qq, sourceID: id)
            }
            if let id = pathID(segments: segments, marker: "playlist") {
                return PlaylistLink(platform: .qq, sourceID: id)
            }
            return nil
        }

        if hostIs(host, "163.com") {
            // 网易：`/playlist`、`/m/playlist`、`#/playlist`；`/song`、`/album` 等不认。
            let isPlaylistPath = segments.contains("playlist")
            guard isPlaylistPath else { return nil }
            if let raw = query["id"], let id = digits(raw) {
                return PlaylistLink(platform: .netease, sourceID: id)
            }
            if let id = pathID(segments: segments, marker: "playlist") {
                return PlaylistLink(platform: .netease, sourceID: id)
            }
            return nil
        }

        if hostIs(host, "kuwo.cn") {
            // 酷我：`playlist_detail/<pid>` / `newh5app/playlist_detail/<pid>` / 含 playlist 路径 + query。
            let isPlaylistPath = segments.contains { $0 == "playlist_detail" || $0 == "playlist" }
            guard isPlaylistPath else { return nil }
            if let raw = query["pid"] ?? query["id"], let id = digits(raw) {
                return PlaylistLink(platform: .kuwo, sourceID: id)
            }
            if let id = pathID(segments: segments, marker: "playlist_detail")
                ?? pathID(segments: segments, marker: "playlist") {
                return PlaylistLink(platform: .kuwo, sourceID: id)
            }
            return nil
        }

        if hostIs(host, "kugou.com") {
            // 酷狗：`gcid_...` 段 / `single/<id>.html` / 含 special|songlist 路径 + query。
            let gcid = ImportPolicies.kugouGcidPrefix
            if let index = segments.firstIndex(where: { $0.hasPrefix(gcid) }) {
                let raw = rawSegments[index]
                let tail = raw.dropFirst(gcid.count)
                guard !tail.isEmpty, tail.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else {
                    return nil
                }
                return PlaylistLink(platform: .kugou, sourceID: raw)
            }
            let isSpecialPath = segments.contains { $0 == "special" || $0 == "songlist" || $0 == "single" }
            if isSpecialPath, let raw = query["specialid"] ?? query["listid"], let id = digits(raw) {
                return PlaylistLink(platform: .kugou, sourceID: id)
            }
            if let id = pathID(segments: segments, marker: "single") {
                return PlaylistLink(platform: .kugou, sourceID: id)
            }
            return nil
        }
        return nil
    }

}

/// 通用导入规则：时间归一化、Track 投影、精确去重/截断、替换、酷狗字段清洗（无 I/O）。
public enum ImportRules {
    // MARK: 通用字段清洗 / 归一化 / 投影

    /// 旧版 `importedAt` 是 2001 纪元秒（Swift `JSONEncoder` 默认），新格式统一 Unix 秒；幂等。
    public static func normalizedImportedAt(_ raw: Double) -> Double {
        guard raw.isFinite, raw > 0, raw < ImportPolicies.legacyDateCutoff else { return raw }
        return raw + ImportPolicies.legacyDateOffset
    }

    /// 字符串平台名 → 在线平台（`local`/未知返 nil）。
    public static func onlinePlatform(_ raw: String) -> MusicPlatform? {
        guard let platform = MusicPlatform(rawValue: raw), platform.isOnline else { return nil }
        return platform
    }

    /// `DisplayedTrack` / 平台字段 → 落盘 `Track`（唯一映射；四家解析共用）。
    public static func makeTrack(platform: MusicPlatform, platformID: String, title: String,
                                 artists: [String], album: String, duration: TimeInterval,
                                 coverURL: String?) -> Track {
        let cleanedArtists = artists
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Track(platform: platform.rawValue,
                     platformID: platformID,
                     name: title,
                     singer: cleanedArtists.joined(separator: "/"),
                     album: album,
                     duration: max(0, duration),
                     picURL: coverURL)
    }

    /// 酷我复用 `KuwoPlaylistParser` 的 `DisplayedTrack` 结果 → 落盘 `Track`。
    public static func track(from displayed: DisplayedTrack) -> Track {
        makeTrack(platform: displayed.platform,
                  platformID: displayed.id.raw,
                  title: displayed.title,
                  artists: displayed.artists,
                  album: displayed.album,
                  duration: displayed.duration,
                  coverURL: displayed.coverURL)
    }

    /// 歌单内精确去重（`TrackID` 相同只留第一次；不判相似度/不删版本）。
    public static func dedupeTracks(_ tracks: [Track]) -> [Track] {
        var seen = Set<TrackID>()
        var out: [Track] = []
        out.reserveCapacity(tracks.count)
        for track in tracks where seen.insert(track.id).inserted {
            out.append(track)
        }
        return out
    }

    /// 过滤掉非法平台（`local`/未知）后按 `TrackID` 去重并截到上限（四家统一）。
    public static func normalizedTracks(_ tracks: [Track],
                                         limit: Int = ImportPolicies.maxSongs) -> [Track] {
        let valid = tracks.filter { onlinePlatform($0.platform) != nil }
        return Array(dedupeTracks(valid).prefix(max(limit, 0)))
    }

    /// 同平台同歌单替换：fresh 永远排最前，其它旧快照顺序不变（旧版 `replacing` 同款）。
    public static func replacing<T>(_ existing: [T], with fresh: T, id: (T) -> String) -> [T] {
        let freshID = id(fresh)
        return [fresh] + existing.filter { id($0) != freshID }
    }

    /// 酷狗 `filename`（`"歌手 - 歌名"`）：`\/`→`/`，只按**第一个** `" - "` 切；没分隔符整条当歌名。
    public static func splitKugouFilename(_ raw: String) -> (artist: String, title: String) {
        // 不在切分前 trim：`" - 歌名"` 也要按第一个 " - " 切成空歌手 + 歌名（旧版同款）。
        let unescaped = raw.replacingOccurrences(of: "\\/", with: "/")
        guard let separator = unescaped.range(of: " - ") else {
            return (artist: "", title: unescaped.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let artist = unescaped[..<separator.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        let title = unescaped[separator.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return (artist: artist, title: title)
    }

    /// 酷狗封面：`{size}`→400、`\/`→`/`、http→https；空/非法返回 nil。
    public static func kugouCoverURL(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let unescaped = raw.replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "{size}", with: String(ImportPolicies.kugouCoverSize))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !unescaped.isEmpty else { return nil }
        return ImagePolicy.upgradedURLString(unescaped)
    }

}

private extension PlaylistLinkRules {
    // MARK: 内部工具

    static func normalizedHost(_ raw: String?) -> String? {
        guard var host = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !host.isEmpty else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www.") { host = String(host.dropFirst("www.".count)) }
        guard !host.isEmpty, !host.contains("/"), !host.contains(" ") else { return nil }
        return host
    }

    private static func hostIs(_ host: String, _ family: String) -> Bool {
        host == family || host.hasSuffix("." + family)
    }

    private static func queryDictionary(_ items: [URLQueryItem]?) -> [String: String] {
        var out: [String: String] = [:]
        for item in items ?? [] {
            out[item.name.lowercased()] = item.value ?? ""
        }
        return out
    }

    /// 只取 `raw` 开头的连续数字（兼容 `5988470.html`）；全 0 视为无效。
    private static func digits(_ raw: String) -> String? {
        let prefix = raw.prefix { $0.isNumber }
        guard !prefix.isEmpty, prefix.contains(where: { $0 != "0" }) else { return nil }
        return String(prefix)
    }

    private static func pathID(segments: [String], marker: String) -> String? {
        guard let index = segments.firstIndex(where: { $0 == marker }),
              segments.indices.contains(index + 1) else { return nil }
        return digits(segments[index + 1])
    }
}
