import Foundation
import JZCore

/// 下载文件落盘端口（Domain 不直接碰 FileManager；测试用内存实现）。
public protocol DownloadFilePort: Sendable {
    func write(_ data: Data, fileName: String) async throws(AppFailure) -> URL
    func exists(at path: String) async -> Bool
    func remove(at path: String) async
}
