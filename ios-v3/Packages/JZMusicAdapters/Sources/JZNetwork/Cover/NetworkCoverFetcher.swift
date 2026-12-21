import Foundation
import JZCore
import JZDomain

/// 封面兜底的 live 取数实现（JZNetwork；与用户搜索/榜单共用同一 `HTTPTransport` 网络层）。
///
/// 腿：
/// - `.samePlatformDetail`：网易 `/api/song/detail?ids=[id]`（同 ID 精确封面；1 次 HTTP）；
/// - `.qq` / `.kugou`：复用现有 `QQSearchAdapter` / `KugouSearchAdapter`（同一解析器；`recordHistory=false`）；
/// - `.itunes`：iTunes Search `country=tw`→`hk`，artwork 100→600、http→https（公开兜底；最多 2 次 HTTP）。
/// 只返回候选（身份字段 + URL）；是否贴图由 `CoverMatch` 严格身份闸决定，本类不写记录、不碰 UI。
public struct NetworkCoverFetcher: CoverSourceFetching {
    private let transport: any HTTPTransport
    private let diagnostics: (any DiagnosticsPort)?
    private let networkStatus: (any NetworkStatusPort)?
    private let localCoverLocator: (@Sendable (DisplayedTrack) async -> String?)?
    private let qqAdapter: QQSearchAdapter
    private let kugouAdapter: KugouSearchAdapter
    private let itunesCountries: [String]

    public init(transport: any HTTPTransport,
                diagnostics: (any DiagnosticsPort)? = nil,
                networkStatus: (any NetworkStatusPort)? = nil,
                localCoverLocator: (@Sendable (DisplayedTrack) async -> String?)? = nil,
                itunesCountries: [String] = ["tw", "hk"]) {
        self.transport = transport
        self.diagnostics = diagnostics
        self.networkStatus = networkStatus
        self.localCoverLocator = localCoverLocator
        self.qqAdapter = QQSearchAdapter(transport: transport)
        self.kugouAdapter = KugouSearchAdapter(transport: transport)
        self.itunesCountries = itunesCountries
    }

    // MARK: - CoverSourceFetching

    public func isOffline() async -> Bool {
        guard let networkStatus else { return false }
        return await networkStatus.isOffline()
    }

    public func localCoverPath(for track: DisplayedTrack) async -> String? {
        guard let localCoverLocator else { return nil }
        return await localCoverLocator(track)
    }

    public func candidates(for track: DisplayedTrack, leg: CoverLeg,
                           before deadline: Deadline) async -> CoverLegResult {
        diagnostics?.record("cover.leg:\(leg.rawValue)", level: .info)
        switch leg {
        case .samePlatformDetail:
            return await neteaseSamePlatformDetail(for: track, before: deadline)
        case .qq:
            return await search(track: track, adapter: qqAdapter, label: "qq", before: deadline)
        case .kugou:
            return await search(track: track, adapter: kugouAdapter, label: "kugou", before: deadline)
        case .itunes:
            return await itunesCandidates(for: track, before: deadline)
        }
    }

    // MARK: - 同平台精确补图（网易）

    private func neteaseSamePlatformDetail(for track: DisplayedTrack,
                                           before deadline: Deadline) async -> CoverLegResult {
        guard track.platform == .netease, !track.id.raw.isEmpty,
              track.id.raw.allSatisfy(\.isNumber) else {
            return CoverLegResult()
        }
        var components = URLComponents(string: "https://music.163.com/api/song/detail")
        components?.queryItems = [URLQueryItem(name: "ids", value: "[\(track.id.raw)]")]
        guard let url = components?.url else { return CoverLegResult() }
        let headers = SearchHTTP.headers(referer: "https://music.163.com/")
        switch await getJSON(url: url, headers: headers, before: deadline) {
        case .failure(let failure):
            return CoverLegResult(failure: failure)
        case .success(let root):
            guard let songs = root["songs"] as? [[String: Any]] else { return CoverLegResult() }
            for item in songs {
                let rawID: String
                if let number = item["id"] as? NSNumber { rawID = number.stringValue }
                else if let text = item["id"] as? String { rawID = text }
                else { continue }
                guard rawID == track.id.raw else { continue }
                guard let album = item["album"] as? [String: Any],
                      let pic = album["picUrl"] as? String,
                      let normalized = CoverMatch.acceptableRemoteURL(pic) else { continue }
                // 同 ID 精确命中的候选：身份字段直接取源曲（同一条网易记录），URL 取 detail 返回。
                let candidate = DisplayedTrack(
                    id: track.id,
                    title: track.title,
                    artists: track.artists,
                    album: track.album,
                    duration: track.duration,
                    coverURL: normalized,
                    platform: track.platform)
                return CoverLegResult(candidates: [candidate])
            }
            return CoverLegResult()
        }
    }

    // MARK: - 跨源搜索（复用现有适配器）

    private func search(track: DisplayedTrack, adapter: any SearchAdapting, label: String,
                        before deadline: Deadline) async -> CoverLegResult {
        let text = searchKeyword(for: track)
        guard !text.isEmpty else { return CoverLegResult() }
        let request = SearchRequest(text: text, scope: .all, page: 1,
                                    limit: CoverPolicy.searchLimit, recordHistory: false)
        let result = await adapter.search(request, before: deadline)
        let candidates = result.candidates.map(\.displayedTrack)
        if let failure = result.failure, candidates.isEmpty {
            diagnostics?.record("cover.leg-failed:\(label):\(failure)", level: .info)
            return CoverLegResult(candidates: [], failure: failure)
        }
        return CoverLegResult(candidates: candidates)
    }

    private func searchKeyword(for track: DisplayedTrack) -> String {
        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artists = track.artists
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let artistLine = artists.joined(separator: " ")
        return artistLine.isEmpty ? title : "\(title) \(artistLine)"
    }

    // MARK: - iTunes 兜底（tw→hk；公开接口；1–2 次 HTTP）

    private func itunesCandidates(for track: DisplayedTrack,
                                  before deadline: Deadline) async -> CoverLegResult {
        var all: [DisplayedTrack] = []
        var lastFailure: AppFailure?
        for country in itunesCountries {
            if deadline.remaining <= .zero { break }
            let result = await fetchITunes(track: track, country: country, before: deadline)
            switch result {
            case .failure(let failure):
                lastFailure = failure
                continue
            case .success(let candidates):
                all.append(contentsOf: candidates)
                // 旧版 `ITunesCover.fetch`：tw 有命中即停；tw 无匹配才试 hk。
                if CoverMatch.pickFirstCoverURL(from: candidates, for: track) != nil {
                    return CoverLegResult(candidates: all)
                }
            }
        }
        return CoverLegResult(candidates: all,
                              failure: all.isEmpty ? lastFailure : nil)
    }

    private func fetchITunes(track: DisplayedTrack, country: String,
                             before deadline: Deadline) async -> Result<[DisplayedTrack], AppFailure> {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        let term = searchKeyword(for: track)
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: String(CoverPolicy.searchLimit)),
            URLQueryItem(name: "country", value: country),
        ]
        guard let url = components?.url else { return .success([]) }
        switch await getJSON(url: url, headers: ["User-Agent": ImagePolicy.requestUserAgent,
                                                "Accept": "application/json"],
                             before: deadline) {
        case .failure(let failure):
            diagnostics?.record("cover.itunes-failed:\(country):\(failure)", level: .info)
            return .failure(failure)
        case .success(let root):
            let items = root["results"] as? [[String: Any]] ?? []
            var out: [DisplayedTrack] = []
            for (index, item) in items.enumerated() {
                guard let name = item["trackName"] as? String, !name.isEmpty,
                      let artist = item["artistName"] as? String, !artist.isEmpty,
                      let art = item["artworkUrl100"] as? String,
                      let normalized = CoverMatch.acceptableRemoteURL(itunesLargeArtwork(art)) else {
                    continue
                }
                let album = item["collectionName"] as? String ?? ""
                let millis = (item["trackTimeMillis"] as? NSNumber)?.doubleValue ?? 0
                let rawID: String
                if let id = item["trackId"] as? NSNumber { rawID = id.stringValue }
                else { rawID = "\(track.id.raw)-itunes-\(country)-\(index)" }
                out.append(DisplayedTrack(
                    id: TrackID(platform: "itunes", raw: rawID),
                    title: name,
                    artists: splitArtists(artist),
                    album: album,
                    duration: millis / 1000.0,
                    coverURL: normalized,
                    platform: .local))
            }
            return .success(out)
        }
    }

    /// iTunes `artworkUrl100` → `600x600bb`；http→https（旧版 `ITunesCover.largeArtwork` 口径）。
    private func itunesLargeArtwork(_ raw: String) -> String {
        var out = raw
        if out.contains("100x100bb") {
            out = out.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        } else if out.contains("100x100") {
            out = out.replacingOccurrences(of: "100x100", with: "600x600")
        }
        if out.hasPrefix("http://") { out = "https://" + out.dropFirst("http://".count) }
        return out
    }

    private func splitArtists(_ raw: String) -> [String] {
        var out: [String] = []
        var buffer = String()
        let separators = Set("/&、,，;；|".map { $0 })
        for character in raw {
            if separators.contains(character) {
                let token = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !token.isEmpty { out.append(token) }
                buffer.removeAll(keepingCapacity: true)
            } else {
                buffer.append(character)
            }
        }
        let tail = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { out.append(tail) }
        return out.isEmpty ? [raw] : out
    }

    // MARK: - JSON 传输（同一 HTTPTransport；失败映射 AppFailure）

    private func getJSON(url: URL, headers: [String: String],
                         before deadline: Deadline) async -> Result<[String: Any], AppFailure> {
        let request = HTTPRequest(method: .get, url: url, headers: headers)
        do {
            let response = try await transport.send(request, before: deadline)
            guard response.isSuccess else { return .failure(.httpStatus(response.status)) }
            guard let object = try? JSONSerialization.jsonObject(with: response.body),
                  let root = object as? [String: Any] else {
                return .failure(.decodeFailed)
            }
            return .success(root)
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("cover-transport"))
        }
    }
}
