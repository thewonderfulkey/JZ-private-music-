import Foundation
import JZCore
import JZDomain

/// 助眠资产的文件端口（JZAudio 实现）：旧版目录名 + 原子写 + mtime/删除/清理。
///
/// 落盘位置（D2 沿用旧目录，升级后旧下载仍可用；与 `LegacyLayout.sleepLibraryDir/sleepCacheDir` 同源）：
/// - 下载：`URL.applicationSupportDirectory/SleepPolicies.downloadFolderName`（排除 iCloud 备份）；
/// - 缓存：`URL.cachesDirectory/SleepPolicies.cacheFolderName`。
///
/// 只做文件层：目录 / 文件读写 / 清理；双层优先级、LRU、下载流程、校验都在 `SleepAssetStore`。
/// 文件名只接受单段（无路径分隔符、`..`）：越界名字 `exists=false`、`url=nil`、`writeAtomically` 抛错；
/// `url` 只对已存在文件返回非 nil；`removeAll` 只删该目录内常规文件（不递归子目录、不删目录、不动另一 area）。
public struct SleepAssetFileLive: SleepAssetFilePort {
    private let fileManager: FileManager
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil,
                fileManager: FileManager = .default) {
        self.diagnostics = diagnostics
        self.fileManager = fileManager
    }

    // MARK: - SleepAssetFilePort

    public func ensureDirectories() async throws(AppFailure) {
        do {
            try fileManager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        } catch {
            diagnostics?.record("sleep.file:directories-failed", level: .error)
            throw AppFailure.unknown("sleep-file-directories")
        }
        excludeDownloadsFromBackup()
    }

    public func list(_ area: SleepAssetArea) async -> [SleepAssetFile] {
        let directory = directory(for: area)
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let urls: [URL]
        do {
            urls = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            diagnostics?.record("sleep.file:list-failed:\(area.rawValue)", level: .warning)
            return []
        }
        var files: [SleepAssetFile] = []
        for url in urls {
            do {
                let values = try url.resourceValues(
                    forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
                )
                guard values.isRegularFile == true, let size = values.fileSize else { continue }
                let modified = values.contentModificationDate ?? Date(timeIntervalSince1970: 0)
                files.append(SleepAssetFile(name: url.lastPathComponent,
                                            bytes: Int64(size),
                                            modifiedAt: modified))
            } catch {
                diagnostics?.record("sleep.file:list-entry-failed:\(url.lastPathComponent)", level: .warning)
                continue
            }
        }
        return files.sorted { $0.name < $1.name }
    }

    public func exists(_ area: SleepAssetArea, name: String) async -> Bool {
        guard let target = fileURL(area, name: name) else { return false }
        return fileManager.fileExists(atPath: target.path)
    }

    public func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure) {
        guard let target = fileURL(area, name: name) else {
            diagnostics?.record("sleep.file:write-invalid-name", level: .error)
            throw AppFailure.unknown("sleep-file-name")
        }
        do {
            try fileManager.createDirectory(at: target.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
            // Data.write(.atomic) = 写临时文件后原子替换，避免半截文件被 mixer/统计读到。
            try data.write(to: target, options: .atomic)
        } catch {
            diagnostics?.record("sleep.file:write-failed:\(name)", level: .error)
            throw Self.mapWriteFailure(error)
        }
    }

    public func touch(_ area: SleepAssetArea, name: String) async {
        guard let target = fileURL(area, name: name),
              fileManager.fileExists(atPath: target.path) else { return }
        do {
            try fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path)
        } catch {
            diagnostics?.record("sleep.file:touch-failed:\(name)", level: .warning)
        }
    }

    public func remove(_ area: SleepAssetArea, name: String) async {
        guard let target = fileURL(area, name: name),
              fileManager.fileExists(atPath: target.path) else { return }
        do {
            try fileManager.removeItem(at: target)
        } catch {
            diagnostics?.record("sleep.file:remove-failed:\(name)", level: .warning)
        }
    }

    public func removeAll(_ area: SleepAssetArea) async {
        let directory = directory(for: area)
        guard fileManager.fileExists(atPath: directory.path) else { return }
        let urls: [URL]
        do {
            urls = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: []
            )
        } catch {
            diagnostics?.record("sleep.file:remove-all-list-failed:\(area.rawValue)", level: .warning)
            return
        }
        for url in urls {
            do {
                let values = try url.resourceValues(forKeys: [.isRegularFileKey])
                guard values.isRegularFile == true else { continue }
                try fileManager.removeItem(at: url)
            } catch {
                diagnostics?.record("sleep.file:remove-all-failed:\(url.lastPathComponent)", level: .warning)
                continue
            }
        }
    }

    public func url(_ area: SleepAssetArea, name: String) async -> URL? {
        guard let target = fileURL(area, name: name),
              fileManager.fileExists(atPath: target.path) else { return nil }
        return target
    }

    // MARK: - 路径与失败映射

    private var downloadsDirectory: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent(SleepPolicies.downloadFolderName, isDirectory: true)
    }

    private var cacheDirectory: URL {
        URL.cachesDirectory
            .appendingPathComponent(SleepPolicies.cacheFolderName, isDirectory: true)
    }

    private func directory(for area: SleepAssetArea) -> URL {
        switch area {
        case .cache: return cacheDirectory
        case .downloads: return downloadsDirectory
        }
    }

    /// 只接受单段文件名（`SleepAssetRules.fileName` 产出的 `<id>.<ext>`）；越界名字一律拒绝。
    private func fileURL(_ area: SleepAssetArea, name: String) -> URL? {
        guard !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.contains("\\") else { return nil }
        return directory(for: area).appendingPathComponent(name, isDirectory: false)
    }

    private func excludeDownloadsFromBackup() {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = downloadsDirectory
        do {
            try target.setResourceValues(values)
        } catch {
            // 排除备份失败不阻断播放/下载（与旧版一致），但必须留诊断痕迹。
            diagnostics?.record("sleep.file:backup-exclusion-failed", level: .warning)
        }
    }

    private static func mapWriteFailure(_ error: Error) -> AppFailure {
        let nsError = error as NSError
        guard nsError.domain == NSCocoaErrorDomain else { return AppFailure.unknown("sleep-file-write") }
        switch CocoaError.Code(rawValue: nsError.code) {
        case .fileWriteOutOfSpace:
            return .diskFull
        case .fileWriteNoPermission, .fileReadNoPermission:
            return .permissionDenied(.files)
        default:
            return AppFailure.unknown("sleep-file-write")
        }
    }
}
