import Foundation
import JZCore
import JZDomain

/// 存储组「iCloud 备份」开关（FR-SET-010）：只对 `BackupPolicies.excludedDirectories`
/// 下的目录与其中已有条目设置/读回 `isExcludedFromBackup`，不做其它文件操作。
///
/// 计数口径：`BackupPolicies.excludedDirectories` 的根目录及其下递归枚举到的每个
/// 文件/子目录各算一个 URL；写入标志成功 `applied += 1`，失败 `failed += 1` 并记诊断；
/// 根目录创建失败或目录无法枚举时，该根目录记一次 `failed` 并记诊断。
/// 返回的 `excluded` 是本次请求的状态；实际是否生效用 `readExcludedFromBackup()` 读回。
public struct BackupExclusionLive: BackupExclusionPort {
    private let baseURL: URL
    private let fileManager: FileManager
    private let diagnostics: (any DiagnosticsPort)?

    public init(baseURL: URL? = nil,
                fileManager: FileManager = .default,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.baseURL = baseURL ?? Self.defaultBaseURL(fileManager: fileManager)
        self.fileManager = fileManager
        self.diagnostics = diagnostics
    }

    public func applyExcludedFromBackup(_ excluded: Bool) async -> BackupExclusionStatus {
        var applied = 0
        var failed = 0
        for directory in BackupPolicies.excludedDirectories {
            let root = baseURL.appendingPathComponent(directory, isDirectory: true)
            guard prepareRoot(root, relativePath: directory, failed: &failed) else { continue }
            apply(to: root, relativePath: directory, excluded: excluded,
                  applied: &applied, failed: &failed)
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: nil,
                options: []
            ) else {
                failed += 1
                diagnostics?.record("backup-exclusion.enumerate-failed:\(directory)", level: .warning)
                continue
            }
            for case let url as URL in enumerator {
                apply(to: url, relativePath: relativePath(for: url), excluded: excluded,
                      applied: &applied, failed: &failed)
            }
        }
        return BackupExclusionStatus(excluded: excluded, applied: applied, failed: failed)
    }

    /// 排除目录都不存在 → nil；存在目录全部带排除标志 → true；任一未排除 → false；
    /// 读取失败记诊断并返回 nil。
    public func readExcludedFromBackup() async -> Bool? {
        var foundRoot = false
        var excluded = true
        for directory in BackupPolicies.excludedDirectories {
            let root = baseURL.appendingPathComponent(directory, isDirectory: true)
            guard fileManager.fileExists(atPath: root.path) else { continue }
            foundRoot = true
            do {
                let values = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
                if values.isExcludedFromBackup != true { excluded = false }
            } catch {
                diagnostics?.record("backup-exclusion.read-failed:\(directory):\(error)", level: .warning)
                return nil
            }
        }
        return foundRoot ? excluded : nil
    }

    private func prepareRoot(_ root: URL, relativePath: String, failed: inout Int) -> Bool {
        if fileManager.fileExists(atPath: root.path) { return true }
        do {
            try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
            return true
        } catch {
            failed += 1
            diagnostics?.record("backup-exclusion.create-failed:\(relativePath):\(error)", level: .warning)
            return false
        }
    }

    private func apply(to url: URL, relativePath: String, excluded: Bool,
                       applied: inout Int, failed: inout Int) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = excluded
        var target = url
        do {
            try target.setResourceValues(values)
            applied += 1
        } catch {
            failed += 1
            diagnostics?.record("backup-exclusion.set-failed:\(relativePath):\(error)", level: .warning)
        }
    }

    private func relativePath(for url: URL) -> String {
        let base = baseURL.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(base + "/") else { return url.lastPathComponent }
        return String(full.dropFirst(base.count + 1))
    }

    private static func defaultBaseURL(fileManager: FileManager) -> URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }
}
