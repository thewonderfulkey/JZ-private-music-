import Foundation
import JZCore
import JZDomain

/// 下载落盘（`DownloadFilePort` 的唯一实现）。
///
/// 默认目录 `Documents/Download/Music`；自选目录用 security-scoped bookmark 存在 `SettingsStore`，
/// 解析失败回默认并记诊断（不把用户卡在坏书签上）。路径约定：`/` 开头是绝对路径，
/// 否则相对 Documents（迁移后的旧记录也是这个基准，见 `LegacyLayout.containerRelativePath`）。
public actor DownloadFileWriter: ImportFilePorting {
    private struct DirectoryState {
        let url: URL
        let storagePath: String
        let displayName: String
        let isDefault: Bool
    }

    private let settings: SettingsStore
    private let diagnostics: (any DiagnosticsPort)?
    private var openScopes: [String: URL] = [:]
    private var customDirectory: URL?
    private var bookmarkFailureRecorded = false

    public init(settings: SettingsStore, diagnostics: (any DiagnosticsPort)? = nil) {
        self.settings = settings
        self.diagnostics = diagnostics
    }

    // MARK: - DownloadFilePort

    public func destinationPath(for fileName: String) async -> String {
        let state = currentDirectory()
        if state.storagePath.hasPrefix("/") {
            return state.url.appendingPathComponent(fileName).path
        }
        return state.storagePath + "/" + fileName
    }

    public func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String {
        let target = fileURL(for: path)
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: target.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            if manager.fileExists(atPath: target.path) {
                try manager.removeItem(at: target)
            }
            do {
                try manager.moveItem(at: tempURL, to: target)
            } catch {
                // 系统临时目录与自选保存位置可能不在同一卷：先复制、再删临时文件。
                try manager.copyItem(at: tempURL, to: target)
                removeTemporaryFile(tempURL)
            }
            return path
        } catch {
            diagnostics?.record("download.adopt-failed", level: .error)
            throw Self.map(error, tag: "download-adopt")
        }
    }

    /// 导入专用：落新文件；目标已存在 → 显式冲突（不删除、不覆盖）。
    /// 下载引擎仍走 `adopt`（重下覆盖语义不变），导入不共用覆盖路径。
    public func commitNew(tempURL: URL, path: String) async throws(AppFailure) -> String {
        let target = fileURL(for: path)
        let manager = FileManager.default
        if manager.fileExists(atPath: target.path) {
            throw AppFailure.unknown("destination-exists")
        }
        do {
            try manager.createDirectory(at: target.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            if manager.fileExists(atPath: target.path) {
                throw AppFailure.unknown("destination-exists")
            }
            do {
                try manager.moveItem(at: tempURL, to: target)
            } catch {
                if manager.fileExists(atPath: target.path) {
                    throw AppFailure.unknown("destination-exists")
                }
                try manager.copyItem(at: tempURL, to: target)
                removeTemporaryFile(tempURL)
            }
            return path
        } catch let failure as AppFailure {
            throw failure
        } catch {
            diagnostics?.record("download.commit-new-failed", level: .error)
            throw Self.map(error, tag: "download-commit")
        }
    }

    /// 读旁车/已有文件（就地认领保留旧歌词用）。
    public func read(at path: String) async -> Data? {
        try? Data(contentsOf: fileURL(for: path))
    }

    /// Documents 根目录（JZDomain 的路径解析经此端口拿，不硬编码 Apple-only API）。
    public func baseDirectoryURL() async -> URL {
        documentsDirectory
    }

    public func write(_ data: Data, path: String) async throws(AppFailure) -> String {
        let target = fileURL(for: path)
        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            return path
        } catch {
            diagnostics?.record("download.write-failed", level: .error)
            throw Self.map(error, tag: "download-write")
        }
    }

    public func exists(at path: String) async -> Bool {
        FileManager.default.fileExists(atPath: fileURL(for: path).path)
    }

    public func size(at path: String) async -> Int64? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL(for: path).path)
            return (attributes[.size] as? NSNumber)?.int64Value
        } catch {
            return nil
        }
    }

    public func head(at path: String, bytes: Int) async -> [UInt8] {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: fileURL(for: path))
        } catch {
            diagnostics?.record("download.head-open-failed", level: .warning)
            return []
        }
        defer {
            do {
                try handle.close()
            } catch {
                diagnostics?.record("download.head-close-failed", level: .warning)
            }
        }
        do {
            let data = try handle.read(upToCount: max(0, bytes)) ?? Data()
            return [UInt8](data)
        } catch {
            diagnostics?.record("download.head-read-failed", level: .warning)
            return []
        }
    }

    public func remove(at path: String) async {
        let target = fileURL(for: path)
        // 主下载删除口绝不碰分享临时根：临时文件只走 removeShareTemp/cleanupShareTemps。
        if isInsideShareTempRoot(target.standardized) {
            diagnostics?.record("download.remove-share-temp-refused", level: .warning)
            return
        }
        guard FileManager.default.fileExists(atPath: target.path) else { return }
        do {
            try FileManager.default.removeItem(at: target)
        } catch {
            diagnostics?.record("download.remove-failed", level: .warning)
        }
    }

    public func url(for path: String) async -> URL? {
        let target = fileURL(for: path)
        return FileManager.default.fileExists(atPath: target.path) ? target : nil
    }

    public func saveLocation() async -> DownloadSaveLocation {
        let state = currentDirectory()
        return DownloadSaveLocation(displayName: state.displayName,
                                    path: state.storagePath,
                                    isDefault: state.isDefault)
    }

    public func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        let path = url.standardizedFileURL.path
        let alreadyOpen = openScopes[path] != nil
        let scopeStarted = alreadyOpen ? false : url.startAccessingSecurityScopedResource()
        func releaseScope() {
            if scopeStarted {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            releaseScope()
            diagnostics?.record("download.save-location-mkdir-failed", level: .error)
            throw AppFailure.permissionDenied(.files)
        }
        do {
            try probeWritable(url)
        } catch {
            releaseScope()
            throw error
        }
        let bookmark: Data
        do {
            bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
        } catch {
            releaseScope()
            diagnostics?.record("download.bookmark-create-failed", level: .error)
            throw AppFailure.unknown("download-bookmark")
        }
        settings.set(.downloadFolderBookmark, .data(bookmark))
        settings.set(.downloadFolderName, .string(url.lastPathComponent))
        do {
            try await settings.flush()
        } catch {
            diagnostics?.record("download.save-location-flush-failed", level: .warning)
        }
        if scopeStarted {
            openScopes[path] = url
        }
        closeScopes(keeping: path)
        customDirectory = url
        bookmarkFailureRecorded = false
        return DownloadSaveLocation(displayName: url.lastPathComponent,
                                    path: url.path,
                                    isDefault: false)
    }

    public func resetSaveLocation() async {
        settings.set(.downloadFolderBookmark, .data(Data()))
        settings.set(.downloadFolderName, .string(""))
        do {
            try await settings.flush()
        } catch {
            diagnostics?.record("download.save-location-reset-flush-failed", level: .warning)
        }
        customDirectory = nil
        bookmarkFailureRecorded = false
        closeScopes(keeping: nil)
    }

    // MARK: - 保存位置

    /// 自选目录的书签解析一次就缓存；每次动绝对路径先走到这里，确保 security scope 已打开。
    private func storedDirectory() -> URL? {
        if let customDirectory {
            return customDirectory
        }
        let bookmark = settings.data(.downloadFolderBookmark)
        guard !bookmark.isEmpty else { return nil }
        do {
            var isStale = false
            let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                              bookmarkDataIsStale: &isStale)
            guard isDirectory(url) else {
                recordBookmarkFailure("download.save-location-missing")
                return nil
            }
            openScope(url)
            if isStale {
                refreshBookmark(url)
            }
            customDirectory = url
            bookmarkFailureRecorded = false
            return url
        } catch {
            recordBookmarkFailure("download.save-location-unreadable")
            return nil
        }
    }

    /// 坏书签只记一次诊断，别让每个文件操作都刷一条。
    private func recordBookmarkFailure(_ event: String) {
        guard !bookmarkFailureRecorded else { return }
        bookmarkFailureRecorded = true
        diagnostics?.record(event, level: .warning)
    }

    private func currentDirectory() -> DirectoryState {
        guard let url = storedDirectory() else { return defaultDirectory() }
        let name = settings.string(.downloadFolderName)
        return DirectoryState(url: url, storagePath: url.path,
                              displayName: name.isEmpty ? url.lastPathComponent : name,
                              isDefault: false)
    }

    private func defaultDirectory() -> DirectoryState {
        DirectoryState(url: documentsDirectory.appendingPathComponent(DownloadPolicies.musicDirectory,
                                                                      isDirectory: true),
                       storagePath: DownloadPolicies.musicDirectory,
                       displayName: defaultLabel,
                       isDefault: true)
    }

    private var defaultLabel: String {
        "JZ 音乐/" + DownloadPolicies.musicDirectory
    }

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    private func fileURL(for path: String) -> URL {
        guard path.hasPrefix("/") else {
            return documentsDirectory.appendingPathComponent(path)
        }
        // 自定义保存位置在 App 容器外：动它之前把 scope 打开，否则冷启动后文件会被当成丢失。
        _ = storedDirectory()
        return URL(fileURLWithPath: path)
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        return exists && isDirectory.boolValue
    }

    // MARK: - Security scope 与探针

    private func openScope(_ url: URL) {
        let path = url.standardizedFileURL.path
        guard openScopes[path] == nil else { return }
        if url.startAccessingSecurityScopedResource() {
            openScopes[path] = url
        }
    }

    private func closeScopes(keeping keep: String?) {
        for (path, url) in Array(openScopes) {
            guard path != keep else { continue }
            url.stopAccessingSecurityScopedResource()
            openScopes[path] = nil
        }
    }

    private func refreshBookmark(_ url: URL) {
        do {
            let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil,
                                                relativeTo: nil)
            settings.set(.downloadFolderBookmark, .data(bookmark))
        } catch {
            diagnostics?.record("download.bookmark-refresh-failed", level: .warning)
        }
    }

    /// 试写一个探针文件证明目录真的可写（书签能解析 ≠ 有写权限）。
    private func probeWritable(_ directory: URL) throws(AppFailure) {
        let probe = directory.appendingPathComponent(".jz-download-probe-" + UUID().uuidString)
        do {
            try Data("ok".utf8).write(to: probe, options: .atomic)
        } catch {
            diagnostics?.record("download.save-location-unwritable", level: .warning)
            throw AppFailure.permissionDenied(.files)
        }
        removeTemporaryFile(probe)
    }

    private func removeTemporaryFile(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            diagnostics?.record("download.temp-cleanup-failed", level: .warning)
        }
    }

    // MARK: - 失败映射

    private static func map(_ error: Error, tag: String) -> AppFailure {
        if let failure = error as? AppFailure {
            return failure
        }
        let nsError = error as NSError
        guard nsError.domain == NSCocoaErrorDomain else {
            return AppFailure.unknown(tag)
        }
        switch CocoaError.Code(rawValue: nsError.code) {
        case .fileWriteOutOfSpace:
            return .diskFull
        case .fileWriteNoPermission, .fileReadNoPermission:
            return .permissionDenied(.files)
        case .fileNoSuchFile, .fileReadNoSuchFile:
            return .fileMissing
        default:
            return AppFailure.unknown(tag)
        }
    }
}

// MARK: - T106 分享临时文件（独立系统临时目录，绝不写用户下载目录）

extension DownloadFileWriter {
    /// 系统临时目录下 `JZShare/<requestID>/<fileName>`；只有这一处生成分享临时路径。
    public func shareTempPath(for requestID: DownloadID, fileName: String) async -> String {
        let directory = shareTempRoot().appendingPathComponent(requestID.rawValue.uuidString,
                                                              isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            diagnostics?.record("share.temp-mkdir-failed", level: .error)
        }
        return directory.appendingPathComponent(Self.safeShareFileName(fileName)).path
    }

    /// T108：把播放缓存等已有音频复制进分享临时目录（绝不改源文件、不重新取流）。
    @discardableResult
    public func copyIntoShareTemp(from source: URL, to path: String) async -> Bool {
        guard path.hasPrefix("/") else {
            diagnostics?.record("share.copy-outside-root", level: .warning)
            return false
        }
        let destination = URL(fileURLWithPath: path).standardized
        guard isInsideShareTempRoot(destination) else {
            diagnostics?.record("share.copy-outside-root dest=\(destination.path)"
                                + " root=\(shareTempRoot().path)", level: .warning)
            return false
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: source.path) else {
            diagnostics?.record("share.copy-source-missing", level: .warning)
            return false
        }
        do {
            try manager.createDirectory(at: destination.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.copyItem(at: source, to: destination)
            return true
        } catch {
            diagnostics?.record("share.copy-failed", level: .error)
            return false
        }
    }

    /// 只允许删除分享临时根目录内的文件；越界路径（用户下载文件等）拒绝并返回 false。
    @discardableResult
    public func removeShareTemp(at path: String) async -> Bool {
        guard path.hasPrefix("/") else {
            diagnostics?.record("share.remove-outside-root", level: .warning)
            return false
        }
        let target = URL(fileURLWithPath: path).standardized
        guard isInsideShareTempRoot(target) else {
            diagnostics?.record("share.remove-outside-root target=\(target.path)"
                                + " root=\(shareTempRoot().path)", level: .warning)
            return false
        }
        guard FileManager.default.fileExists(atPath: target.path) else { return false }
        do {
            try FileManager.default.removeItem(at: target)
            return true
        } catch {
            diagnostics?.record("share.remove-failed", level: .warning)
            return false
        }
    }

    /// 启动清理遗留分享临时目录（只清 `JZShare` 根，不碰用户下载目录）。
    public func cleanupShareTemps() async {
        let root = shareTempRoot()
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        do {
            try FileManager.default.removeItem(at: root)
        } catch {
            diagnostics?.record("share.cleanup-failed", level: .warning)
        }
    }

    func shareTempRoot() -> URL {
        // T108：只做词法标准化（`.standardized`），不用 `.standardizedFileURL`——后者对
        // 已存在的目录会解析 `/var → /private/var`、对尚不存在的目标文件不解析，
        // 复制前按路径判越界会误判 out-of-root（真机 20:27:33 share.copy-outside-root）。
        FileManager.default.temporaryDirectory
            .appendingPathComponent(SharePolicies.temporaryDirectoryName, isDirectory: true)
            .standardized
    }

    func isInsideShareTempRoot(_ url: URL) -> Bool {
        let root = shareTempRoot().path
        let target = url.standardized.path
        return target.hasPrefix(root + "/")
    }

    /// 只取最后一段文件名；空/`.`/`..` 一律换成安全名，杜绝 `../` 逃出临时根。
    private static func safeShareFileName(_ raw: String) -> String {
        let candidate = (raw as NSString).lastPathComponent
        if candidate.isEmpty || candidate == "." || candidate == ".." {
            return "share-audio.bin"
        }
        return candidate
    }
}
