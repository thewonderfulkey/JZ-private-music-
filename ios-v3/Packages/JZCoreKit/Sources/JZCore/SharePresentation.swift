import Foundation

/// 系统分享的载荷（JZCore 只描述，真正弹 UIActivityViewController 的实现放 JZPlatform）。
public enum SharePresentationRequest: Equatable, Sendable {
    /// 分享卡片 PNG；实现端写临时 PNG、交给系统分享，结束后自行清理。
    case imagePNG(Data, suggestedFileName: String)
    /// 分享音频文件 URL；调用方负责在完成后清理（已下载同档文件永不删）。
    case audioFile(URL)
}

/// 系统分享 presenter 端口（可注入：真实路径 UIKit，demo 假件记录调用并回调完成）。
/// `completion(true)` = 用户完成分享，`completion(false)` = 取消/无法弹出；两种情况都必须回调，
/// 用于清理临时文件（卡片 PNG 由 presenter 自己清；音频临时文件由调用方清）。
@MainActor
public protocol SharePresenting: Sendable {
    func present(_ request: SharePresentationRequest,
                 completion: @escaping @Sendable (Bool) -> Void)
}
