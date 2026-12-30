import Foundation
import JZCore
import JZDomain

/// T84：四平台公开元数据里的歌曲自带标签（曲风/语种/发行年）。
/// 只在播放页按需补全、经 `IdentityEngine` 同录音判定；不批量刷库、403/429 立即停。
enum GenrePlatformLookupSupport {
    static func keyword(_ seed: GenreLookupSeed) -> String {
        (seed.artists + [seed.title])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func bestMatch(_ seed: GenreLookupSeed,
                          candidates: [SearchCandidate]) -> SearchCandidate? {
        let seedRef = seed.recordingRef
        for candidate in candidates {
            let ref = RecordingRef(title: candidate.title,
                                   artists: candidate.artists,
                                   album: candidate.album,
                                   duration: candidate.duration > 0 ? candidate.duration : nil)
            if IdentityEngine.verdict(seedRef, ref).isSame { return candidate }
        }
        return nil
    }

    static func jsonObject(_ body: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }

    static func failureLabel(platform: String, response: HTTPResponse) -> String {
        "genre-\(platform)-http-\(response.status)"
    }
}

// MARK: - QQ 音乐

/// QQ 音乐：搜索选同录音 → 歌曲详情取平台自带的 `genre`/`language`/`time_public`。
public struct QQGenreLookup: GenreLookupProviding {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort

    public init(transport: any HTTPTransport, diagnostics: any DiagnosticsPort) {
        self.transport = transport
        self.diagnostics = diagnostics
    }

    public static func detailURL(mid: String) -> URL? {
        guard !mid.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "c.y.qq.com"
        components.path = "/v8/fcg-bin/fcg_play_single_song.fcg"
        components.queryItems = [
            URLQueryItem(name: "songmid", value: mid),
            URLQueryItem(name: "format", value: "json"),
        ]
        return components.url
    }

    public func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    public func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        let keyword = GenrePlatformLookupSupport.keyword(seed)
        guard !keyword.isEmpty,
              let searchURL = SearchEndpoints.qq(keyword: keyword,
                                                 limit: GenrePolicies.platformSearchLimit, page: 1) else {
            return GenreLookupOutcome()
        }
        let searchRequest = HTTPRequest(method: .get, url: searchURL,
                                        headers: SearchHTTP.headers(referer: "https://y.qq.com/"))
        do {
            let searchResponse = try await transport.send(searchRequest,
                                                          before: Deadline.after(TimeBudget.genreLookup))
            guard searchResponse.isSuccess else {
                diagnostics.record(GenrePlatformLookupSupport.failureLabel(platform: "qq-search",
                                                                           response: searchResponse),
                                   level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: searchResponse.status))
            }
            guard case .success(let candidates) = QQSearchParser.parse(searchResponse.body),
                  let match = GenrePlatformLookupSupport.bestMatch(seed, candidates: candidates),
                  let detailURL = Self.detailURL(mid: match.platformID) else {
                diagnostics.record("genre-qq-no-match", level: .info)
                return GenreLookupOutcome()
            }
            let detailRequest = HTTPRequest(method: .get, url: detailURL,
                                            headers: SearchHTTP.headers(referer: "https://y.qq.com/"))
            let detailResponse = try await transport.send(detailRequest,
                                                          before: Deadline.after(TimeBudget.genreLookup))
            guard detailResponse.isSuccess else {
                diagnostics.record(GenrePlatformLookupSupport.failureLabel(platform: "qq-detail",
                                                                           response: detailResponse),
                                   level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: detailResponse.status))
            }
            return GenreLookupOutcome(result: Self.parseDetail(detailResponse.body, seed: seed))
        } catch let failure as AppFailure {
            diagnostics.record("genre-qq-\(AppFailureCode.encode(failure))", level: .warning)
            return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(failure))
        } catch {
            diagnostics.record("genre-qq-unknown", level: .warning)
            return GenreLookupOutcome()
        }
    }

    /// 解析歌曲详情：取同录音条目里的平台标签；未知代码/未知流派由 `GenreVocabulary` 丢弃。
    public static func parseDetail(_ body: Data, seed: GenreLookupSeed) -> GenreLookupResult? {
        guard let root = GenrePlatformLookupSupport.jsonObject(body),
              let data = root["data"] as? [[String: Any]] else { return nil }
        for item in data {
            guard let title = item["name"] as? String,
                  let singers = item["singer"] as? [[String: Any]],
                  let interval = item["interval"] as? Int else { continue }
            let artists = singers.compactMap { $0["name"] as? String }
            let album = (item["album"] as? [String: Any])?["name"] as? String ?? ""
            let candidate = RecordingRef(title: title, artists: artists, album: album,
                                         duration: interval > 0 ? TimeInterval(interval) : nil)
            guard IdentityEngine.verdict(seed.recordingRef, candidate).isSame else { continue }
            var raw: [String] = []
            if let genre = item["genre"] as? Int, let name = GenreVocabulary.qqGenre(genre) {
                raw.append(name)
            }
            if let language = item["language"] as? Int,
               let name = GenreVocabulary.qqLanguage(language) {
                raw.append(name)
            }
            var year = (item["time_public"] as? String).flatMap { GenreVocabulary.year(in: $0) }
            if year == nil {
                let albumPayload = item["album"] as? [String: Any]
                year = (albumPayload?["time_public"] as? String).flatMap { GenreVocabulary.year(in: $0) }
            }
            let tags = GenreVocabulary.normalize(raw)
            guard !tags.isEmpty || year != nil else { continue }
            return GenreLookupResult(tags: tags, releaseYear: year, source: .qq)
        }
        return nil
    }
}

// MARK: - 酷狗

/// 酷狗：搜索选同录音 → 读搜索结果自带的 `trans_param.language`（国语/纯音乐等）。
public struct KugouGenreLookup: GenreLookupProviding {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort

    public init(transport: any HTTPTransport, diagnostics: any DiagnosticsPort) {
        self.transport = transport
        self.diagnostics = diagnostics
    }

    public func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    public func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        let keyword = GenrePlatformLookupSupport.keyword(seed)
        guard !keyword.isEmpty,
              let url = SearchEndpoints.kugou(keyword: keyword,
                                              limit: GenrePolicies.platformSearchLimit, page: 1) else {
            return GenreLookupOutcome()
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: SearchHTTP.headers(referer: "https://www.kugou.com/"))
        do {
            let response = try await transport.send(request, before: Deadline.after(TimeBudget.genreLookup))
            guard response.isSuccess else {
                diagnostics.record(GenrePlatformLookupSupport.failureLabel(platform: "kugou",
                                                                           response: response),
                                   level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: response.status))
            }
            guard case .success(let candidates) = KugouSearchParser.parse(response.body),
                  let match = GenrePlatformLookupSupport.bestMatch(seed, candidates: candidates) else {
                diagnostics.record("genre-kugou-no-match", level: .info)
                return GenreLookupOutcome()
            }
            guard let tag = Self.languageTag(in: response.body, hash: match.platformID) else {
                diagnostics.record("genre-kugou-no-language", level: .info)
                return GenreLookupOutcome()
            }
            return GenreLookupOutcome(result: GenreLookupResult(tags: [tag], releaseYear: nil, source: .kugou))
        } catch let failure as AppFailure {
            diagnostics.record("genre-kugou-\(AppFailureCode.encode(failure))", level: .warning)
            return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(failure))
        } catch {
            diagnostics.record("genre-kugou-unknown", level: .warning)
            return GenreLookupOutcome()
        }
    }

    /// 从酷狗搜索响应里按 hash 找到同一首，取 `trans_param.language` → 受控词。
    public static func languageTag(in body: Data, hash: String) -> String? {
        guard let root = GenrePlatformLookupSupport.jsonObject(body),
              let data = root["data"] as? [String: Any],
              let list = data["info"] as? [[String: Any]] else { return nil }
        for item in list where item["hash"] as? String == hash {
            guard let trans = item["trans_param"] as? [String: Any],
                  let raw = trans["language"] as? String,
                  let tag = GenreVocabulary.kugouLanguage(raw) else { return nil }
            return tag
        }
        return nil
    }
}

// MARK: - 网易云

/// 网易云：搜索选同录音 → 读专辑发行时间（年代）与专辑自带 tags（若平台给）。
public struct NeteaseGenreLookup: GenreLookupProviding {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort

    public init(transport: any HTTPTransport, diagnostics: any DiagnosticsPort) {
        self.transport = transport
        self.diagnostics = diagnostics
    }

    public func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    public func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        let keyword = GenrePlatformLookupSupport.keyword(seed)
        guard !keyword.isEmpty,
              let url = SearchEndpoints.netease(keyword: keyword,
                                                limit: GenrePolicies.platformSearchLimit, page: 1) else {
            return GenreLookupOutcome()
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: SearchHTTP.headers(referer: "https://music.163.com/"))
        do {
            let response = try await transport.send(request, before: Deadline.after(TimeBudget.genreLookup))
            guard response.isSuccess else {
                diagnostics.record(GenrePlatformLookupSupport.failureLabel(platform: "netease",
                                                                           response: response),
                                   level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: response.status))
            }
            guard case .success(let candidates) = NeteaseSearchParser.parse(response.body),
                  let match = GenrePlatformLookupSupport.bestMatch(seed, candidates: candidates),
                  let result = Self.parsePayload(response.body, platformID: match.platformID) else {
                diagnostics.record("genre-netease-no-match", level: .info)
                return GenreLookupOutcome()
            }
            return GenreLookupOutcome(result: result)
        } catch let failure as AppFailure {
            diagnostics.record("genre-netease-\(AppFailureCode.encode(failure))", level: .warning)
            return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(failure))
        } catch {
            diagnostics.record("genre-netease-unknown", level: .warning)
            return GenreLookupOutcome()
        }
    }

    public static func parsePayload(_ body: Data, platformID: String) -> GenreLookupResult? {
        guard let root = GenrePlatformLookupSupport.jsonObject(body),
              let result = root["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else { return nil }
        for item in songs {
            guard let identifier = item["id"] as? Int, String(identifier) == platformID else { continue }
            let album = item["album"] as? [String: Any] ?? [:]
            let rawTags = (album["tags"] as? String) ?? ""
            let tags = GenreVocabulary.normalize(rawTags.isEmpty ? [] : [rawTags])
            var year: Int?
            if let millis = (album["publishTime"] as? NSNumber)?.doubleValue {
                year = GenreVocabulary.year(epochMilliseconds: millis)
            } else if let millis = (item["publishTime"] as? NSNumber)?.doubleValue {
                year = GenreVocabulary.year(epochMilliseconds: millis)
            }
            guard !tags.isEmpty || year != nil else { continue }
            return GenreLookupResult(tags: tags, releaseYear: year, source: .netease)
        }
        return nil
    }
}
