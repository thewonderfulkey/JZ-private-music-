import Foundation
import JZCore
import JZDomain

/// 网易识曲通道（JZNetwork 适配层）。
///
/// 流程：11 秒门槛 → 指纹编码（`RecognizeFingerprintEncoding`，真实实现在 JZPlatform）→ 表单请求 → 解析。
/// - 不足 11 秒：记录 `recognize.channel.netease:skipped-short` 并返回 `.success([])`（不请求，旧版门槛一致）。
/// - 指纹缺失/编码失败：记录 `recognize.channel.netease:failure:<原因>` 并返回该 failure，只降级本通道（D-16），
///   引擎继续用酷狗结果；不把指纹失败说成"没听出来"。
/// - 表单构建与响应解析在 `NeteaseRecognizeProtocol`（JZDomain，单测覆盖）；这里只做 HTTP 发送与错误映射。
public struct NeteaseRecognizeAdapter: RecognizeChannelPort {
    public let channel: RecognizeChannel = .netease
    private let transport: any HTTPTransport
    private let fingerprint: any RecognizeFingerprintEncoding
    private let diagnostics: (any DiagnosticsPort)?

    public init(transport: any HTTPTransport,
                fingerprint: any RecognizeFingerprintEncoding,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.transport = transport
        self.fingerprint = fingerprint
        self.diagnostics = diagnostics
    }

    public func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure> {
        guard pcm.count >= RecognizePolicies.minimumNeteaseCaptureBytes else {
            diagnostics?.record("recognize.channel.netease:skipped-short", level: .info)
            return .success([])
        }

        let encoded = await fingerprint.encode(pcm16: pcm, before: deadline)
        let fingerprintValue: String
        switch encoded {
        case .success(let value):
            guard !value.isEmpty else {
                diagnostics?.record("recognize.channel.netease:failure:recognize-fingerprint-empty",
                                    level: .warning)
                return .failure(.unknown("recognize-fingerprint-empty"))
            }
            fingerprintValue = value
        case .failure(let failure):
            let token = RecognizeChannelDiagnostic.failureToken(failure)
            diagnostics?.record("recognize.channel.netease:failure:\(token)", level: .warning)
            return .failure(failure)
        }

        let request = NeteaseRecognizeProtocol.makeRequest(fingerprint: fingerprintValue)
        do {
            let response = try await transport.send(request, before: deadline)
            guard response.isSuccess else {
                diagnostics?.record("recognize.channel.netease:failure:http-\(response.status)", level: .warning)
                return .failure(.httpStatus(response.status))
            }
            switch NeteaseRecognizeProtocol.parse(response.body) {
            case .success(let candidates):
                diagnostics?.record("recognize.channel.netease:ok=\(candidates.count)", level: .info)
                return .success(candidates)
            case .failure(let failure):
                let token = RecognizeChannelDiagnostic.failureToken(failure)
                diagnostics?.record("recognize.channel.netease:failure:\(token)", level: .warning)
                return .failure(failure)
            }
        } catch let failure as AppFailure {
            let token = RecognizeChannelDiagnostic.failureToken(failure)
            diagnostics?.record("recognize.channel.netease:failure:\(token)", level: .warning)
            return .failure(failure)
        } catch {
            diagnostics?.record("recognize.channel.netease:failure:transport", level: .error)
            return .failure(.unknown("recognize-netease"))
        }
    }
}
