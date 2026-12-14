import Foundation
import JZCore

/// 旧版 `Documents/downloads.json` 里定位文件所需的字段（只读，用于保护尚未迁移的旧下载）。
///
/// 新版的下载记录在 `Data/Downloads.json`；旧版记录要到 M9 才迁移。在那之前，旧记录引用的
/// 音频与旁车仍属于用户文件，绝不能被「存储自检」当成孤儿清掉（FR-DATA-004「安全清理」）。
public struct LegacyDownloadReference: Decodable, Sendable, Equatable {
    public let fileName: String?
    public let localPath: String?

    public init(fileName: String?, localPath: String?) {
        self.fileName = fileName
        self.localPath = localPath
    }
}

/// 存储自检规则（FR-DATA-004）：全项目唯一一份「什么算垃圾」的纯判定。
///
/// 类别优先级：导入暂存 → 临时文件 → 废纸篓 → 孤儿（音频）。
/// 孤儿只认「没有记录认领」且体积达阈值的音频；旧版记录引用到的音频与旁车都算有人认领。
public enum StorageAuditRules {
    /// 解析旧版下载记录（只取 fileName / localPath）；坏 JSON 明确失败，调用方据此保守跳过孤儿判定。
    public static func legacyReferences(from data: Data) throws(AppFailure) -> [LegacyDownloadReference] {
        do {
            return try JSONDecoder().decode([LegacyDownloadReference].self, from: data)
        } catch {
            throw AppFailure.decodeFailed
        }
    }

    /// 新版下载记录认领的相对路径（音频 + 封面/歌词旁车）。
    public static func recordKnownPaths(_ records: [DownloadItem]) -> Set<String> {
        var known = Set<String>()
        for item in records {
            if let path = item.localPath { known.insert(path) }
            if let fileName = item.fileName {
                known.insert(LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName))
                known.insert(LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName))
            }
        }
        return known
    }

    /// 旧版记录引用到的相对路径集合（音频路径 + 封面/歌词旁车），与新版记录一起构成「已知文件」。
    public static func legacyKnownPaths(_ references: [LegacyDownloadReference]) -> Set<String> {
        var known = Set<String>()
        for reference in references {
            var names: [String] = []
            if let localPath = reference.localPath, !localPath.isEmpty {
                let relative = LegacyLayout.containerRelativePath(localPath)
                let name = (relative as NSString).lastPathComponent
                if !name.isEmpty { names.append(name) }
                if relative.hasPrefix(DownloadPolicies.musicDirectory + "/")
                    || relative.hasPrefix(DownloadPolicies.coverDirectory + "/")
                    || relative.hasPrefix(DownloadPolicies.lyricsDirectory + "/") {
                    known.insert(relative)
                }
            }
            if let fileName = reference.fileName, !fileName.isEmpty {
                let name = (LegacyLayout.containerRelativePath(fileName) as NSString).lastPathComponent
                if !name.isEmpty { names.append(name) }
            }
            for name in names {
                if LocalLibraryPolicies.Import.container(forFileName: name) != nil {
                    known.insert(DownloadPolicies.musicDirectory + "/" + name)
                }
                known.insert(LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: name))
                known.insert(LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: name))
            }
        }
        return known
    }

    /// 一条文件相对路径属于哪类垃圾；`nil` = 正常文件/歌曲，不参与清理。
    /// - Parameter includeOrphans: 旧版记录存在却读不了时传 `false`：证明不了「没人认领」就不判孤儿。
    public static func category(relativePath: String, bytes: Int64,
                                knownPaths: Set<String>,
                                includeOrphans: Bool = true) -> StorageAuditCategory? {
        let lower = relativePath.lowercased()
        let name = (relativePath as NSString).lastPathComponent
        if lower.hasPrefix(LocalLibraryPolicies.Import.stagingDirectory.lowercased() + "/")
            || lower.hasPrefix("importstaging/") {
            return .staging
        }
        if name.hasSuffix(".tmp") || lower.contains("/tmp/") {
            return .tmp
        }
        if lower.contains("trash") {
            return .trash
        }
        // 隐藏文件（如 `.jz-tag-*.tmp`）已在上面归类；其余隐藏文件不按孤儿判。
        guard !name.hasPrefix(".") else { return nil }
        guard includeOrphans else { return nil }
        guard isAuditedMediaPath(relativePath),
              !knownPaths.contains(relativePath),
              bytes >= LocalLibraryPolicies.StorageAudit.orphanMinBytes else { return nil }
        return .orphans
    }

    static func isAuditedMediaPath(_ path: String) -> Bool {
        path.hasPrefix(DownloadPolicies.musicDirectory + "/")
            || path.hasPrefix(DownloadPolicies.coverDirectory + "/")
            || path.hasPrefix(DownloadPolicies.lyricsDirectory + "/")
    }
}
