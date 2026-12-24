import Foundation
import JZCore
import JZDomain

/// `LocalImportSourceLive` 的文件夹展开/库归属（拆文件满足 G06：主文件与类型行数上限）。
/// 口径与库扫描完全一致：Documents 根 + 自定义保存位置；排除 Cache/Data/诊断/.Trash/
/// Download/Cover/Download/Lyrics/ImportStaging。
private enum LocalLibraryScanRules {
    /// 相对 Documents 的排除目录：缓存/数据/诊断/旁车（音频不会在这里；`ImportStaging` 另按名字排除）。
    static let excludedRelativePaths: Set<String> = [
        "Cache", "Data", "诊断", ".Trash", "Download/Cover", "Download/Lyrics"
    ]
    /// 自定义保存位置里的排除目录名（与旧扫描口径一致）。
    static let excludedDirectoryNames: Set<String> = [
        "Cover", "Lyrics", "ImportStaging", "Cache", "Data", "诊断"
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

    /// 库目录扫描根：Documents 根 + 自定义保存位置（在 Documents 内则不算第二个根）；文件扫描与
    /// 文件夹归属判定共用这一份。比较用解析符号链接后的规范路径（`/var` ↔ `/private/var`），
    /// 与引擎的 `canonicalPath` 口径一致。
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

    /// 选中的文件夹所属的库目录根；不在库目录内（或落在排除目录）返回 nil。
    func containingLibraryRoot(_ folder: URL, extraDirectory: URL?) -> LibraryRoot? {
        let target = canonicalPath(folder)
        for root in libraryRoots(extraDirectory: extraDirectory) {
            let rootPath = root.rootPath
            if target == rootPath { return root }
            guard target.hasPrefix(rootPath + "/") else { continue }
            let relative = String(target.dropFirst(rootPath.count + 1))
            let components = relative.split(separator: "/").map(String.init)
            if components.contains(where: { $0.hasPrefix(".") || $0 == "ImportStaging" }) { return nil }
            if root.isBaseRoot {
                let excluded = LocalLibraryScanRules.excludedRelativePaths
                if excluded.contains(where: { relative == $0 || relative.hasPrefix($0 + "/") }) {
                    return nil
                }
            } else if components.contains(where: { LocalLibraryScanRules.excludedDirectoryNames.contains($0) }) {
                return nil
            }
            return root
        }
        return nil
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

    /// 输入 URL → 工作项：文件保持逐首语义（不支持的仍报 failure）；文件夹递归展开，
    /// 只收支持扩展名的音频（隐藏/包内容/排除目录跳过，其余不支持文件忽略）。
    /// 文件夹归属用库目录扫描口径（`containingLibraryRoot`）：库内 → `.inPlace`，库外 → `.externalStaged`。
    func expand(_ url: URL, extraDirectory: URL?) -> [AcquireWorkItem] {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return [AcquireWorkItem(url: url, name: url.lastPathComponent,
                                    container: LocalLibraryPolicies.Import.container(forFileName: url.lastPathComponent),
                                    bytes: 0, ownership: .externalStaged, origin: .picker)]
        }
        let libraryRoot = containingLibraryRoot(url, extraDirectory: extraDirectory)
        let ownership: ImportOwnership = libraryRoot == nil ? .externalStaged : .inPlace
        let origin: ImportOrigin = libraryRoot == nil ? .picker : .appFolder
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var items: [AcquireWorkItem] = []
        for case let entry as URL in enumerator {
            let standardized = entry.standardizedFileURL
            var entryIsDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: standardized.path, isDirectory: &entryIsDirectory) else { continue }
            if entryIsDirectory.boolValue {
                if let libraryRoot,
                   shouldSkipDirectory(name: standardized.lastPathComponent,
                                       relative: canonicalRelativePath(standardized, under: libraryRoot.rootPath),
                                       isBaseRoot: libraryRoot.isBaseRoot) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard let container = LocalLibraryPolicies.Import.container(forFileName: standardized.lastPathComponent) else {
                continue
            }
            let bytes = (try? standardized.resourceValues(forKeys: [.fileSizeKey]).fileSize)
                .map { Int64($0) } ?? 0
            items.append(AcquireWorkItem(url: standardized, name: standardized.lastPathComponent,
                                         container: container, bytes: bytes,
                                         ownership: ownership, origin: origin))
        }
        return items
    }
}
