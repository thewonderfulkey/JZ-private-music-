import Foundation
import JZCore
import JZDomain

/// 取流适配器共用工具：发请求、解析 JSON、构造候选。
/// 这里不实现任何嗅探/码率/身份规则——那些只在 JZCore 有唯一一份；
/// 适配器层只负责"拿到接口给的 URL 并把它变成 StreamCandidate"。
enum StreamAdapterSupport {
    typealias JSONObject = [String: Any]

    // MARK: - 网络

    /// 发请求；失败或非 2xx → nil（本腿本轮无候选，不向上抛是 candidates 的签名决定的）。
    /// 瞬态失败在腿 deadline 内自动重试一次（共享 `RetryRunner`）；403/429/cancelled 永不重试。
    static func send(_ request: HTTPRequest, before deadline: Deadline,
                     attemptBudget: Duration,
                     transport: any HTTPTransport) async -> HTTPResponse? {
        let outcome: Result<HTTPResponse, AppFailure> = await RetryRunner.run(
            before: deadline,
            policy: RetryPolicies.policy(attemptBudget: attemptBudget)
        ) { attemptDeadline in
            do {
                let response = try await transport.send(request, before: attemptDeadline)
                return response.isSuccess ? .success(response)
                    : .failure(.httpStatus(response.status))
            } catch let failure as AppFailure {
                // 超时/断网/取消：本腿无候选，引擎会继续看其它腿的返回。
                return .failure(failure)
            } catch {
                return .failure(.unknown("stream-adapter-transport"))
            }
        }
        if case .success(let response) = outcome { return response }
        return nil
    }

    /// 通用流程：请求成功才解析；失败 → 空数组。
    static func run(_ request: HTTPRequest, before deadline: Deadline,
                    attemptBudget: Duration,
                    transport: any HTTPTransport,
                    parse: (HTTPResponse) -> [StreamCandidate]) async -> [StreamCandidate] {
        guard let response = await send(request, before: deadline,
                                        attemptBudget: attemptBudget, transport: transport) else {
            return []
        }
        return parse(response)
    }

    /// 需要先看字段再决定是否重试的接口（落月 110001）用这个。
    static func fetchJSON(_ request: HTTPRequest, before deadline: Deadline,
                          attemptBudget: Duration,
                          transport: any HTTPTransport) async -> JSONObject? {
        guard let response = await send(request, before: deadline,
                                        attemptBudget: attemptBudget, transport: transport) else {
            return nil
        }
        return jsonObject(response.body)
    }

    /// 响应体是纯文本 URL 的接口（酷我官方 antiserver）用这个。
    static func fetchText(_ request: HTTPRequest, before deadline: Deadline,
                          attemptBudget: Duration,
                          transport: any HTTPTransport) async -> String? {
        guard let response = await send(request, before: deadline,
                                        attemptBudget: attemptBudget, transport: transport) else {
            return nil
        }
        let text = String(decoding: response.body, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    // MARK: - 候选构造

    /// 把接口回来的 URL 字段变成候选；不是合法 URL / 是加密包 → nil。
    static func candidate(_ raw: Any?, backend: BackendID, quality: QualityTier,
                          referer: String, declaredDuration: TimeInterval) -> StreamCandidate? {
        guard let text = raw as? String, let url = httpsURL(text) else { return nil }
        // QQ 的 .mgg/.mflac 这类加密包不是可播音频：用 Core 的唯一判定先挡掉，
        // 避免把必然被引擎拒收的地址塞进候选（引擎 sniff 前还会再拦一次）。
        guard !StreamVerifier.isEncryptedPackage(url: url, head: []) else { return nil }
        return StreamCandidate(
            url: url,
            backend: backend,
            declaredQuality: quality,
            declaredDuration: declaredDuration > 0 ? declaredDuration : nil,
            referer: referer,
            headers: StreamEndpoints.mediaHeaders())
    }

    /// 统一 https：接口偶尔回明文地址，这里只改 scheme，不动其余转义。
    static func httpsURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var components = URLComponents(string: trimmed),
              let host = components.host, !host.isEmpty else { return nil }
        components.scheme = "https"
        return components.url
    }

    // MARK: - JSON 取值

    static func jsonObject(_ data: Data) -> JSONObject? {
        do {
            return try JSONSerialization.jsonObject(with: data) as? JSONObject
        } catch {
            // 上游被风控时可能回 HTML/纯文本：本腿无候选。
            return nil
        }
    }

    static func object(_ raw: Any?) -> JSONObject? {
        raw as? JSONObject
    }

    static func objects(_ raw: Any?) -> [JSONObject]? {
        raw as? [JSONObject]
    }

    static func string(_ json: JSONObject?, _ key: String) -> String? {
        guard let value = json?[key] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func int(_ json: JSONObject?, _ key: String) -> Int? {
        switch json?[key] {
        case let value as Int:
            return value
        case let value as NSNumber:
            return value.intValue
        case let value as String:
            return Int(value)
        default:
            return nil
        }
    }

    // MARK: - 重试退避

    /// 等待一段退避时间；整轮被取消（引擎到点收摊）→ false，调用方不再发第二次请求。
    static func pause(_ duration: Duration) async -> Bool {
        do {
            try await ContinuousClock().sleep(for: duration)
            return true
        } catch {
            // 取消即停止重试：返回 false 让调用方退出，不再发无意义请求。
            return false
        }
    }
}
