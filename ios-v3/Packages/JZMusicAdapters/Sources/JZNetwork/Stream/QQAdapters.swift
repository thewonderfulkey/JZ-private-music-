import Foundation
import JZCore
import JZDomain

/// cyapi.top 聚合：按 QQ mid 直取单曲直链。
/// 实测长期只有 96–98k（需求 §7 外部依赖基线），能力声明按实测给 standard。
public struct CyapiQQAdapter: StreamAdapting {
    public let backend: BackendID = "qq.cyapi"
    public let capabilities = StreamCapabilities(platforms: [.qq], maxQuality: .standard)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let url = StreamEndpoints.cyapiQQ(mid: seed.platformID) else { return [] }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders(
                                      referer: StreamEndpoints.qqReferer))
        let backend = self.backend
        let referer = StreamEndpoints.qqReferer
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

/// 落月 v3（vkeys）：按 mid + 质量档直取；带 QQ 加密包判定与 110001 风控重试。
public struct LuoyueQQAdapter: StreamAdapting {
    public let backend: BackendID = "qq.luoyue"
    public let capabilities = StreamCapabilities(platforms: [.qq], maxQuality: .lossless)
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        guard let url = StreamEndpoints.luoyueQQ(mid: seed.platformID, quality: quality) else {
            return []
        }
        let request = HTTPRequest(method: .get, url: url,
                                  headers: StreamEndpoints.jsonHeaders())
        var json = await StreamAdapterSupport.fetchJSON(request, before: deadline,
                                                        attemptBudget: attemptBudget,
                                                        transport: transport)
        // 110001 = 上游风控：旧版隔一下再取一次；额度在 StreamAdapterPolicies，不在适配器里写数。
        var extra = 0
        while StreamAdapterSupport.int(json, "code") == StreamEndpoints.luoyueThrottledCode,
              extra < StreamAdapterPolicies.luoyueExtraAttempts {
            extra += 1
            guard await StreamAdapterSupport.pause(StreamAdapterPolicies.luoyueRetryBackoff) else {
                return []
            }
            json = await StreamAdapterSupport.fetchJSON(request, before: deadline,
                                                        attemptBudget: attemptBudget,
                                                        transport: transport)
        }
        guard let json,
              StreamAdapterSupport.int(json, "code") == 0,
              let data = StreamAdapterSupport.object(json["data"]),
              let candidate = StreamAdapterSupport.candidate(
                  data["url"], backend: backend, quality: quality,
                  referer: StreamEndpoints.qqReferer,
                  declaredDuration: seed.duration) else {
            return []
        }
        return [candidate]
    }
}
