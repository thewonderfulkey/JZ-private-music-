import Foundation

/// 播放缓存统计口径（FR-SET-004）：
/// - 有效条目 = 有音频文件且有同名侧车（只看存在性，不解析侧车内容）；
/// - `bytes` 只算音频本体，不含侧车；
/// - 同一 key 出现多个音频文件（异常残留）时按一个条目计数，字节计入该 key 下全部音频文件
///   （`clear()` 会一并删除，统计与实际占用一致）。
public enum MediaCacheUsageRules {
    public struct FileEntry: Equatable, Sendable {
        public let fileName: String
        public let bytes: Int64

        public init(fileName: String, bytes: Int64) {
            self.fileName = fileName
            self.bytes = bytes
        }
    }

    public struct Usage: Equatable, Sendable {
        public let count: Int
        public let bytes: Int64

        public init(count: Int, bytes: Int64) {
            self.count = count
            self.bytes = bytes
        }
    }

    /// 可播容器扩展名（与 `StreamPolicies.playableContainers` 同源，不另写一份）。
    public static let playableExtensions: Set<String> = Set(
        StreamPolicies.playableContainers.map(\.fileExtension)
    )

    public static func usage(files: [FileEntry], sidecarKeys: Set<String>) -> Usage {
        var validKeys = Set<String>()
        var bytes: Int64 = 0
        for file in files {
            let key = key(of: file.fileName)
            let ext = (file.fileName as NSString).pathExtension.lowercased()
            guard playableExtensions.contains(ext), sidecarKeys.contains(key) else { continue }
            validKeys.insert(key)
            bytes += file.bytes
        }
        return Usage(count: validKeys.count, bytes: bytes)
    }

    private static func key(of fileName: String) -> String {
        (fileName as NSString).deletingPathExtension
    }
}
