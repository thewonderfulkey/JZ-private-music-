import Foundation
import JZCore
import JZDomain

/// `LocalImportSourceLive` 的扫描根与 picker 文件展开（拆文件满足 G06：主文件与类型行数上限）。
/// picker 只接受系统多选的文件 URL：一律 `.externalStaged` / `.picker`，不递归文件夹、不判库内就地。
private enum LocalLibraryScanRules {
    /// 相对 Documents 的排除目录：缓存/数据/诊断/旁车/系统 Inbox（临时副本不进入库扫描）。
    static let excludedRelativePaths: Set<String> = [
        "Cache", "Data", "诊断", ".Trash", "Download/Cover", "Download/Lyrics", "Inbox"
    ]
    /// 自定义保存位置里的排除目录名（与库扫描口径一致）。
    static let excludedDirectoryNames: Set<String> = [
        "Cover", "Lyrics", "ImportStaging", "Cache", "Data", "诊断", "Inbox"
    ]
}

extension LocalImportSourceLive {
    struct LibraryRoot {
        let url: URL
        let rootPath: String
        let isBaseRoot: Bool
    }

    struct AcquireWorkItem {
        let url: URL
        let name: String
        let container: AudioContainer?
        let bytes: Int64
        let ownership: ImportOwnership
        let origin: ImportOrigin
    }

    /// 库目录扫描根：Documents 根 + 自定义保存位置（在 Documents 内则不算第二个根）。
    /// 比较用解析符号链接后的规范路径（`/var` ↔ `/private/var`），与引擎的 `canonicalPath` 口径一致。
    func libraryRoots(extraDirectory: URL?) -> [LibraryRoot] {
        let base = baseURL.standardizedFileURL
        var roots = [LibraryRoot(url: base, rootPath: canonicalPath(base), isBaseRoot: true)]
        if let extra = extraDirectory?.standardizedFileURL {
            let extraPath = canonicalPath(extra)
            let basePath = roots[0].rootPath
            let insideBase = extraPath == basePath || extraPath.hasPrefix(basePath + "/")
            if !insideBase {
                roots.append(LibraryRoot(url: extra, rootPath: extraPath, isBaseRoot: false))
            }
        }
        return roots
    }

    func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    func canonicalRelativePath(_ url: URL, under rootPath: String) -> String {
        let full = canonicalPath(url)
        guard full.hasPrefix(rootPath + "/") else { return url.lastPathComponent }
        return String(full.dropFirst(rootPath.count + 1))
    }

    func shouldSkipDirectory(name: String, relative: String, isBaseRoot: Bool) -> Bool {
        if name.hasPrefix(".") || name == "ImportStaging" { return true }
        if isBaseRoot { return LocalLibraryScanRules.excludedRelativePaths.contains(relative) }
        return LocalLibraryScanRules.excludedDirectoryNames.contains(name)
    }

    /// 选择器返回的每个 URL 当作外部文件；Inbox/tmp 副本也走暂存再清理，绝不就地认领。
    func expand(_ url: URL) -> [AcquireWorkItem] {
        let standardized = url.standardizedFileURL
        return [AcquireWorkItem(url: standardized,
                                name: standardized.lastPathComponent,
                                container: LocalLibraryPolicies.Import.container(forFileName: standardized.lastPathComponent),
                                bytes: 0,
                                ownership: .externalStaged,
                                origin: .picker)]
    }
}
