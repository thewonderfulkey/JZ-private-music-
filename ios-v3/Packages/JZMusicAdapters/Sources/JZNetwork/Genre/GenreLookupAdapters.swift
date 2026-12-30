import Foundation
import JZCore
import JZDomain

/// iTunes Search API 曲风兜底（T82）：免费无 key；只在缺标签时按需查询，
/// 返回曲目必须经 `IdentityEngine` 同录音判定才采用；未知流派由 `GenreVocabulary` 丢弃。
public struct ITunesGenreLookup: GenreLookupProviding {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort
    private let country: String

    public init(transport: any HTTPTransport, diagnostics: any DiagnosticsPort,
                country: String = GenrePolicies.iTunesStorefront) {
        self.transport = transport
        self.diagnostics = diagnostics
        self.country = country
    }

    public func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    public func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        let term = (seed.artists + [seed.title])
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: " ")
        guard !term.isEmpty, let url = Self.searchURL(term: term, country: country) else {
            return GenreLookupOutcome()
        }
        let request = HTTPRequest(method: .get, url: url)
        do {
            let response = try await transport.send(request, before: Deadline.after(TimeBudget.genreLookup))
            guard response.isSuccess else {
                diagnostics.record("genre-itunes-http-\(response.status)", level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: response.status))
            }
            if let result = Self.parse(response.body, seed: seed) {
                return GenreLookupOutcome(result: result)
            }
            diagnostics.record("genre-itunes-no-match", level: .info)
            return GenreLookupOutcome()
        } catch let failure as AppFailure {
            diagnostics.record("genre-itunes-\(AppFailureCode.encode(failure))", level: .warning)
            return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(failure))
        } catch {
            diagnostics.record("genre-itunes-unknown", level: .warning)
            return GenreLookupOutcome()
        }
    }

    public static func searchURL(term: String, country: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/search"
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "5"),
            URLQueryItem(name: "country", value: country),
        ]
        return components.url
    }

    /// 解析 iTunes Search 响应：逐条过身份闸；取第一条同录音的 `primaryGenreName` 与 `releaseDate`。
    public static func parse(_ body: Data, seed: GenreLookupSeed) -> GenreLookupResult? {
        guard let payload = decode(body) else { return nil }
        for item in payload.results {
            guard let title = item.trackName, let artist = item.artistName else { continue }
            let duration = item.trackTimeMillis.map {
                TimeInterval($0) / GenrePolicies.millisecondsPerSecond
            }
            let candidate = RecordingRef(title: title, artists: [artist],
                                         album: item.collectionName ?? "", duration: duration)
            guard IdentityEngine.verdict(seed.recordingRef, candidate).isSame else { continue }
            var rawTags: [String] = []
            if let genre = item.primaryGenreName, !genre.isEmpty { rawTags.append(genre) }
            let tags = GenreVocabulary.normalize(rawTags)
            let year = item.releaseDate.flatMap { GenreVocabulary.year(in: $0) }
            guard !tags.isEmpty || year != nil else { continue }
            return GenreLookupResult(tags: tags, releaseYear: year, source: .itunes)
        }
        return nil
    }

    private struct Payload: Decodable {
        struct Item: Decodable {
            let trackName: String?
            let artistName: String?
            let collectionName: String?
            let primaryGenreName: String?
            let releaseDate: String?
            let trackTimeMillis: Int?
        }
        let results: [Item]
    }

    private static func decode(_ body: Data) -> Payload? {
        do {
            return try JSONDecoder().decode(Payload.self, from: body)
        } catch {
            return nil
        }
    }
}

/// Last.fm `track.getTopTags` 曲风补全（T82，预留：未拿到 API key 时 `lookup` 直接返回 nil、零请求）。
public struct LastFMGenreLookup: GenreLookupProviding {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort
    private let apiKey: String

    public init(transport: any HTTPTransport, diagnostics: any DiagnosticsPort, apiKey: String) {
        self.transport = transport
        self.diagnostics = diagnostics
        self.apiKey = apiKey
    }

    /// 没有 key 视为未启用（不发起任何网络请求）。
    public var isEnabled: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    public func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        guard isEnabled, !seed.title.isEmpty, !seed.artists.isEmpty,
              let url = Self.tagsURL(title: seed.title, artist: seed.artists.joined(separator: " / "),
                                     apiKey: apiKey) else { return GenreLookupOutcome() }
        let request = HTTPRequest(method: .get, url: url)
        do {
            let response = try await transport.send(request, before: Deadline.after(TimeBudget.genreLookup))
            guard response.isSuccess else {
                diagnostics.record("genre-lastfm-http-\(response.status)", level: .warning)
                return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(status: response.status))
            }
            let tags = GenreVocabulary.normalize(Self.parse(response.body))
            guard !tags.isEmpty else {
                diagnostics.record("genre-lastfm-no-match", level: .info)
                return GenreLookupOutcome()
            }
            return GenreLookupOutcome(result: GenreLookupResult(tags: tags, releaseYear: nil, source: .lastFM))
        } catch let failure as AppFailure {
            diagnostics.record("genre-lastfm-\(AppFailureCode.encode(failure))", level: .warning)
            return GenreLookupOutcome(rateLimited: GenrePolicies.isRateLimited(failure))
        } catch {
            diagnostics.record("genre-lastfm-unknown", level: .warning)
            return GenreLookupOutcome()
        }
    }

    public static func tagsURL(title: String, artist: String, apiKey: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "ws.audioscrobbler.com"
        components.path = "/2.0/"
        components.queryItems = [
            URLQueryItem(name: "method", value: "track.gettoptags"),
            URLQueryItem(name: "artist", value: artist),
            URLQueryItem(name: "track", value: title),
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "autocorrect", value: "1"),
        ]
        return components.url
    }

    /// 解析 `toptags.tag[].name`，按返回顺序取前若干个候选（归一化与上限仍由 `GenreVocabulary` 把守）。
    public static func parse(_ body: Data) -> [String] {
        guard let payload = decode(body) else { return [] }
        let names = payload.toptags.tag.compactMap { tag -> String? in
            guard let name = tag.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return nil }
            return name
        }
        return Array(names.prefix(GenrePolicies.lastFMCandidateTagCount))
    }

    private struct Payload: Decodable {
        struct TopTags: Decodable {
            struct Tag: Decodable {
                let name: String?
            }
            let tag: [Tag]
        }
        let toptags: TopTags
    }

    private static func decode(_ body: Data) -> Payload? {
        do {
            return try JSONDecoder().decode(Payload.self, from: body)
        } catch {
            return nil
        }
    }
}
