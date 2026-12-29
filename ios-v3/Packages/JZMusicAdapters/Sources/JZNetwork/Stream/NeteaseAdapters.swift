import Foundation
import JZCore
import JZDomain

/// gdstudio 网易：按 id + 码率档直取（需求 §7 实测最稳的一条腿）。
public struct GdstudioNeteaseAdapter: StreamAdapting {
    public let backend: BackendID = "netease.gdstudio"
    public let capabilities = StreamCapabilities(platforms: [.netease], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let id = StreamEndpoints.neteaseDigits(from: seed.platformID),
              let url = StreamEndpoints.gdstudioNetease(id: id, quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.gdstudioHeaders())
        let backend = self.backend
        let referer = StreamEndpoints.neteaseReferer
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

/// 网易官方 player 接口：按 id 直查，一个响应里可能带多条 data（1~N 条候选）。
public struct NeteasePlayerAdapter: StreamAdapting {
    public let backend: BackendID = "netease.player"
    public let capabilities = StreamCapabilities(platforms: [.netease], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let id = StreamEndpoints.neteaseDigits(from: seed.platformID),
              let url = StreamEndpoints.neteasePlayer(id: id, quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.neteaseReferer))
        let backend = self.backend
        let referer = StreamEndpoints.neteaseReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body) else { return [] }
            if let code = StreamAdapterSupport.int(json, "code"), code != 200 {
                return []
            }
            let entries = StreamAdapterSupport.objects(json["data"]) ?? []
            return entries.compactMap { entry in
                StreamAdapterSupport.candidate(entry["url"], backend: backend,
                                               quality: quality, referer: referer,
                                               declaredDuration: duration)
            }
        }
    }
}

/// oiapi 网易（溯音 key 版）：一个响应可能给 items/url 多种形状（1~N 条候选）。
/// 需求 §7 记录它多为 30 秒试听（"假活"）：是否可播由引擎的验真闸判定，适配器不另写规则。
public struct OiapiNeteaseAdapter: StreamAdapting {
    public let backend: BackendID = "netease.oiapi"
    public let capabilities = StreamCapabilities(platforms: [.netease], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let id = StreamEndpoints.neteaseDigits(from: seed.platformID),
              let url = StreamEndpoints.oiapiNetease(id: id, quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders())
        let backend = self.backend
        let referer = StreamEndpoints.neteaseReferer
        let duration = seed.duration
        return await StreamAdapterSupport.run(request, before: deadline,
                                              attemptBudget: attemptBudget,
                                              transport: transport) { response in
            guard let json = StreamAdapterSupport.jsonObject(response.body),
                  StreamAdapterSupport.int(json, "code") == 0 else {
                return []
            }
            return Self.urlStrings(in: json).compactMap { raw in
                StreamAdapterSupport.candidate(raw, backend: backend, quality: quality,
                                               referer: referer, declaredDuration: duration)
            }
        }
    }

    /// 旧版 oiapi 响应形状：data.items[].url / data.url / data[].url / 顶层 url。
    private static func urlStrings(in json: StreamAdapterSupport.JSONObject) -> [String] {
        var out: [String] = []
        if let data = StreamAdapterSupport.object(json["data"]) {
            if let items = StreamAdapterSupport.objects(data["items"]) {
                out.append(contentsOf: items.compactMap { StreamAdapterSupport.string($0, "url") })
            }
            if let url = StreamAdapterSupport.string(data, "url") { out.append(url) }
        }
        if let list = StreamAdapterSupport.objects(json["data"]) {
            out.append(contentsOf: list.compactMap { StreamAdapterSupport.string($0, "url") })
        }
        if let url = StreamAdapterSupport.string(json, "url") { out.append(url) }
        return out
    }
}

/// meting 网易：接口 302 到音频字节，候选就是这条入口 URL 本身。
/// 本腿不需要额外请求（transport 保留是为了注册表统一构造）；字节是否可播由引擎 sniff。
public struct MetingNeteaseAdapter: StreamAdapting {
    public let backend: BackendID = "netease.meting"
    public let capabilities = StreamCapabilities(platforms: [.netease], maxQuality: .high)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let id = StreamEndpoints.neteaseDigits(from: seed.platformID),
              let url = StreamEndpoints.metingNetease(id: id),
              let candidate = StreamAdapterSupport.candidate(
                  url.absoluteString, backend: backend, quality: quality,
                  referer: StreamEndpoints.neteaseReferer,
                  declaredDuration: seed.duration) else {
            return []
        }
        return [candidate]
    }
}
