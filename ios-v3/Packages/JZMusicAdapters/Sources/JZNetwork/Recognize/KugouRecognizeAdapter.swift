import Foundation
import JZCore
import JZDomain

/// 通道失败 → 诊断短标签：只用于 `recognize.channel.<channel>:failure:<token>`，
/// 不参与任何业务判断（文案与状态机归 JZCore/JZDomain）。
enum RecognizeChannelDiagnostic {
    static func failureToken(_ failure: AppFailure) -> String {
        switch failure {
        case .offline: return "offline"
        case .timeout: return "timeout"
        case .cancelled: return "cancelled"
        case .noSource: return "no-source"
        case .identityRejected: return "identity-rejected"
        case .decodeFailed: return "decode-failed"
        case .placeholderRejected: return "placeholder-rejected"
        case .encryptedRejected: return "encrypted-rejected"
        case .fakeHTTP200: return "fake-http-200"
        case .permissionDenied(let kind): return "permission-denied-\(kind.rawValue)"
        case .diskFull: return "disk-full"
        case .fileMissing: return "file-missing"
        case .verifyFailed: return "verify-failed"
        case .interrupted: return "interrupted"
        case .cellularBlocked: return "cellular-blocked"
        case .platformUnavailable(let platform): return "platform-unavailable-\(platform.rawValue)"
        case .httpStatus(let status): return "http-\(status)"
        case .unknown(let reason): return reason
        }
    }
}

/// 酷狗识曲通道（JZNetwork 适配层）。
///
/// 只做 HTTP 组装、错误映射与诊断；签名/参数/解析纯逻辑在 `KugouRecognizeProtocol`（JZDomain，单测覆盖）：
/// - `makeRequest(pcm:nowMillis:)` 给出签名后的 URL 与请求头；body 是裸 PCM（`application/octet-stream` 风格）。
/// - 非 2xx → `.httpStatus`；协议解析失败原样透传；其它传输异常 → `.unknown("recognize-kugou")`。
/// - 诊断：`recognize.channel.kugou:ok=N` / `recognize.channel.kugou:failure:<token>`。
public struct KugouRecognizeAdapter: RecognizeChannelPort {
    public let channel: RecognizeChannel = .kugou
    private let transport: any HTTPTransport
    private let diagnostics: (any DiagnosticsPort)?

    public init(transport: any HTTPTransport, diagnostics: (any DiagnosticsPort)? = nil) {
        self.transport = transport
        self.diagnostics = diagnostics
    }

    public func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure> {
        guard pcm.count >= RecognizePolicies.minimumCaptureBytes else {
            diagnostics?.record("recognize.channel.kugou:failure:short", level: .warning)
            return .failure(.unknown("recognize-kugou-short"))
        }
        let nowMillis = Int(Date().timeIntervalSince1970 * 1000)
        let signed = KugouRecognizeProtocol.makeRequest(pcm: pcm, nowMillis: nowMillis)
        guard let url = signed.url else {
            diagnostics?.record("recognize.channel.kugou:failure:url", level: .warning)
            return .failure(.unknown("recognize-kugou-url"))
        }
        // 裸 PCM 请求体：旧版 `APIClient.postBytes` 固定 octet-stream，协议层 headers 只含 UA/mid/dfid。
        var headers = signed.headers
        headers["Content-Type"] = "application/octet-stream"
        let request = HTTPRequest(method: .post, url: url, headers: headers, body: pcm)
        do {
            let response = try await transport.send(request, before: deadline)
            guard response.isSuccess else {
                diagnostics?.record("recognize.channel.kugou:failure:http-\(response.status)", level: .warning)
                return .failure(.httpStatus(response.status))
            }
            switch KugouRecognizeProtocol.parse(response.body) {
            case .success(let candidates):
                diagnostics?.record("recognize.channel.kugou:ok=\(candidates.count)", level: .info)
                return .success(candidates)
            case .failure(let failure):
                let token = RecognizeChannelDiagnostic.failureToken(failure)
                diagnostics?.record("recognize.channel.kugou:failure:\(token)", level: .warning)
                return .failure(failure)
            }
        } catch let failure as AppFailure {
            let token = RecognizeChannelDiagnostic.failureToken(failure)
            diagnostics?.record("recognize.channel.kugou:failure:\(token)", level: .warning)
            return .failure(failure)
        } catch {
            diagnostics?.record("recognize.channel.kugou:failure:transport", level: .error)
            return .failure(.unknown("recognize-kugou"))
        }
    }
}
