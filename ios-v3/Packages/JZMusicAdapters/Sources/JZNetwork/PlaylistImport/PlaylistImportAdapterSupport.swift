import Foundation
import JZCore
import JZDomain

/// 歌单导入适配器共享取数/状态码映射（不写文件、不碰缓存；403/429 立即停、不重试）。
enum PlaylistImportAdapterSupport {
    static func stepDeadline(_ budget: Duration, cappedBy total: Deadline) -> Deadline {
        Deadline.after(budget).capped(by: total)
    }

    static func fetch(_ url: URL?, headers: [String: String], before deadline: Deadline,
                      transport: any HTTPTransport) async -> Result<HTTPResponse, AppFailure> {
        guard let url else { return .failure(.unknown("playlist-url-invalid")) }
        do { try deadline.check() } catch { return .failure(.timeout) }
        do {
            let response = try await transport.send(
                HTTPRequest(method: .get, url: url, headers: headers), before: deadline)
            if ImportPolicies.rateLimitStatuses.contains(response.status) {
                return .failure(.unknown(ImportFailureCode.rateLimited))
            }
            guard ImportPolicies.successStatusRange.contains(response.status) else {
                return .failure(.httpStatus(response.status))
            }
            return .success(response)
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("playlist-transport"))
        }
    }

    static func chunks<T>(_ items: [T], size: Int) -> [[T]] {
        guard size > 0, !items.isEmpty else { return [] }
        var out: [[T]] = []
        var index = 0
        while index < items.count {
            let end = min(index + size, items.count)
            out.append(Array(items[index..<end]))
            index = end
        }
        return out
    }

    /// 软失败：可回退（解码/业务空/打不开）；硬失败（网络/超时/限流/HTTP 状态）不回退或优先报。
    static func isSoft(_ failure: AppFailure) -> Bool {
        switch failure {
        case .decodeFailed, .unknown(ImportFailureCode.unavailable), .unknown(ImportFailureCode.empty):
            return true
        default:
            return false
        }
    }

    /// 可选步骤（酷狗 info）遇到这些失败必须停：取消/离线/超时/限流。
    static func mustStopOptional(_ failure: AppFailure) -> Bool {
        switch failure {
        case .cancelled, .offline, .timeout:
            return true
        case .unknown(let code):
            return code == ImportFailureCode.rateLimited
        default:
            return false
        }
    }

    static func htmlString(_ data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }
}
