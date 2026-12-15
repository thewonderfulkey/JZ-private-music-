import Foundation
import JZCore
import JZDomain

/// 发现页文件缓存（`Library/Caches/Discover/`）：同步读给首帧 prime，异步原子写。
/// 只做文件 I/O；日键/编解码/校验在 Domain 的 `DiscoverCacheCodec`。
public struct DiscoverCacheLive: DiscoverCacheBacking, Sendable {
    public let directory: URL

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent(DiscoverCacheLocation.folderName,
                                                          isDirectory: true)
        }
    }

    public func readSync(_ fileName: String) -> Data? {
        do {
            return try Data(contentsOf: url(for: fileName))
        } catch {
            return nil
        }
    }

    public func write(_ data: Data, fileName: String) async throws(AppFailure) {
        let target = url(for: fileName)
        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
        } catch {
            throw AppFailure.unknown("discover-cache-write")
        }
    }

    public func remove(fileName: String) async {
        do {
            try FileManager.default.removeItem(at: url(for: fileName))
        } catch {
            // 文件不存在/已删：缓存删除是尽力而为，不向上报错
        }
    }

    public func listFileNames() -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: directory.path)
                .filter { $0.hasSuffix(".json") }
                .sorted()
        } catch {
            return []
        }
    }

    private func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }
}
