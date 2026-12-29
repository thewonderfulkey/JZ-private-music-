import Foundation
import JZCore
import JZDomain

/// 妖狐酷我：接口只支持按歌名搜索，返回结果必须过身份闸才认（复用 Core 的唯一身份引擎）。
public struct YaohuKuwoAdapter: StreamAdapting {
    public let backend: BackendID = "kuwo.yaohu"
    public let capabilities = StreamCapabilities(platforms: [.kuwo], maxQuality: .lossless,
                                                 searchesByMetadata: true)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        let keyword = StreamEndpoints.searchKeyword(title: seed.title, artists: seed.artists)
        guard let url = StreamEndpoints.yaohuKuwo(keyword: keyword) else { return [] }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.yaohuHeaders())
        guard let json = await StreamAdapterSupport.fetchJSON(request, before: deadline,
                                                              attemptBudget: attemptBudget,
                                                              transport: transport),
              StreamAdapterSupport.int(json, "code") == 200,
              let data = StreamAdapterSupport.object(json["data"]) else {
            return []
        }
        // `name` 是歌名（如「别离开」）；`songtitle` 是展示长串（「别离开 — HENRY刘宪华 * 别离开 * 《征途》电影主题曲」），
        // 直接拿来过身份闸会因多出歌手/专辑/电影名被判不同（2026-12-29 实测《别离开》→ 本腿返回 0 候选）。
        // 字段语义修正：身份只用歌名，`songtitle` 仅作缺 `name` 时兜底。
        let title = StreamAdapterSupport.string(data, "name")
            ?? StreamAdapterSupport.string(data, "songtitle") ?? ""
        let artist = StreamAdapterSupport.string(data, "songname") ?? ""
        let album = StreamAdapterSupport.string(data, "album") ?? ""
        let returned = RecordingRef(title: title,
                                    artists: artist.isEmpty ? [] : [artist],
                                    album: album)
        // 身份闸只有 Core 这一份（歌名/歌手/版本类判定）：不过闸 = 本腿本轮无候选。
        guard IdentityEngine.verdict(seed.recordingRef, returned).isSame else { return [] }
        guard let vipMusic = StreamAdapterSupport.object(data["vipmusic"]),
              let candidate = StreamAdapterSupport.candidate(
                  vipMusic["url"], backend: backend, quality: quality,
                  referer: StreamEndpoints.kuwoReferer,
                  declaredDuration: seed.duration) else {
            return []
        }
        return [candidate]
    }
}

/// 酷我官方 antiserver：按 rid 换成直链，响应体是纯文本 URL。
public struct KuwoOfficialAdapter: StreamAdapting {
    public let backend: BackendID = "kuwo.official"
    public let capabilities = StreamCapabilities(platforms: [.kuwo], maxQuality: .high)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let rid = StreamEndpoints.kuwoRID(from: seed.platformID),
              let url = StreamEndpoints.kuwoOfficial(rid: rid) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.kuwoReferer))
        guard let text = await StreamAdapterSupport.fetchText(request, before: deadline,
                                                              attemptBudget: attemptBudget,
                                                              transport: transport),
              let candidate = StreamAdapterSupport.candidate(
                  text, backend: backend, quality: quality,
                  referer: StreamEndpoints.kuwoReferer,
                  declaredDuration: seed.duration) else {
            return []
        }
        return [candidate]
    }
}

/// ikun 酷我：POST JSON 按 rid 直取。
public struct IkunKuwoAdapter: StreamAdapting {
    public let backend: BackendID = "kuwo.ikun"
    public let capabilities = StreamCapabilities(platforms: [.kuwo], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let rid = StreamEndpoints.kuwoRID(from: seed.platformID),
              let url = StreamEndpoints.ikunKuwoURL() else {
            return []
        }
        let request = HTTPRequest(method: .post, url: url,
                                  headers: StreamEndpoints.ikunHeaders(),
                                  body: StreamEndpoints.ikunKuwoBody(rid: rid,
                                                                     quality: quality))
        let backend = self.backend
        let referer = StreamEndpoints.kuwoReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body),
                  StreamAdapterSupport.int(json, "code") == 200,
                  let candidate = StreamAdapterSupport.candidate(
                      json["url"], backend: backend, quality: quality,
                      referer: referer, declaredDuration: duration) else {
                return []
            }
            return [candidate]
        }
    }
}

/// 星海酷我：按歌名 + rid + 质量档取（旧版走 lx 跳板）。
public struct XinghaiKuwoAdapter: StreamAdapting {
    public let backend: BackendID = "kuwo.xinghai"
    public let capabilities = StreamCapabilities(platforms: [.kuwo], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        let keyword = StreamEndpoints.searchKeyword(title: seed.title, artists: seed.artists)
        guard let rid = StreamEndpoints.kuwoRID(from: seed.platformID),
              let url = StreamEndpoints.xinghaiKuwo(name: keyword, rid: rid,
                                                    quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.kuwoReferer))
        let backend = self.backend
        let referer = StreamEndpoints.kuwoReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body),
                  StreamAdapterSupport.int(json, "code") == 200,
                  let candidate = StreamAdapterSupport.candidate(
                      json["url"], backend: backend, quality: quality,
                      referer: referer, declaredDuration: duration) else {
                return []
            }
            return [candidate]
        }
    }
}

/// 酷狗官方 playInfo：按 hash 直查（需求 §7 记录多为付费/无版权，能力声明保守）。
public struct KugouPlayInfoAdapter: StreamAdapting {
    public let backend: BackendID = "kugou.playinfo"
    public let capabilities = StreamCapabilities(platforms: [.kugou], maxQuality: .high)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let hash = StreamEndpoints.kugouHash(from: seed.platformID),
              let url = StreamEndpoints.kugouPlayInfo(hash: hash) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.kugouReferer))
        let backend = self.backend
        let referer = StreamEndpoints.kugouReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body),
                  let candidate = StreamAdapterSupport.candidate(
                      json["url"], backend: backend, quality: quality,
                      referer: referer, declaredDuration: duration) else {
                return []
            }
            return [candidate]
        }
    }
}

/// 星海酷狗：按 hash + 质量档取（需求 §7 实测最稳的酷狗腿）。
public struct XinghaiKugouAdapter: StreamAdapting {
    public let backend: BackendID = "kugou.xinghai"
    public let capabilities = StreamCapabilities(platforms: [.kugou], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let hash = StreamEndpoints.kugouHash(from: seed.platformID),
              let url = StreamEndpoints.xinghaiKugou(hash: hash, quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.kugouWebReferer))
        let backend = self.backend
        let referer = StreamEndpoints.kugouReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body),
                  StreamAdapterSupport.int(json, "code") == 200,
                  let candidate = StreamAdapterSupport.candidate(
                      json["url"], backend: backend, quality: quality,
                      referer: referer, declaredDuration: duration) else {
                return []
            }
            return [candidate]
        }
    }
}
