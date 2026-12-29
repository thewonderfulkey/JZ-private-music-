import AVFoundation
import Foundation
import JZCore
import JZDomain

private enum PickerAcquireOutcome {
    case acquired(AcquiredFile)
    case failure(ImportFailure, isMissing: Bool)
}

/// 导入源（`LocalImportSourceing` 唯一实现，M8-6 T4 / 多选文件导入）：
/// - 选择器返回多个文件 URL（`asCopy: true` 的 `Documents/Inbox` 或 tmp 临时副本）：**全部 I/O 都在这里**
///   （属性、iCloud 判定、逐首复制进 staging、成功/取消后清理临时副本）；
/// - 所有 picker URL 一律 `.externalStaged`：不就地认领 Inbox、不递归文件夹；**只复制到 staging，绝不 move 用户源文件**；
/// - 每个源文件独立开/关一次 security scope，避免 690 首把沙盒 token 攒在数组里；
/// - 扫描接口仍保留给盘上文件名避让（排除 Inbox），是否已认领由引擎按记录过滤。
public actor LocalImportSourceLive: LocalImportSourceing {
    let baseURL: URL
    let fileManager: FileManager
    let temporaryURL: URL
    private let importLog: any ImportLogging

    public init(baseURL: URL = URL.documentsDirectory,
                fileManager: FileManager = .default,
                temporaryURL: URL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true),
                importLog: any ImportLogging = NoopImportLog()) {
        self.baseURL = baseURL
        self.fileManager = fileManager
        self.temporaryURL = temporaryURL
        self.importLog = importLog
    }

    // MARK: - App 内已有文件（候选）

    public func appFolderAudioFiles(extraDirectory: URL?) async -> [LocalImportCandidate] {
        let scanned = scanAudioFiles(extraDirectory: extraDirectory)
        let candidates = scanned.compactMap { entry -> LocalImportCandidate? in
            guard let container = LocalLibraryPolicies.Import.container(forFileName: entry.url.lastPathComponent) else {
                return nil
            }
            return LocalImportCandidate(url: entry.url, fileName: entry.url.lastPathComponent,
                                        bytes: entry.bytes, container: container)
        }
        return candidates.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
    }

    public func existingLibraryFileNames(extraDirectory: URL?) async -> Set<String> {
        Set(scanAudioFiles(extraDirectory: extraDirectory).map { $0.url.lastPathComponent })
    }

    private func scanAudioFiles(extraDirectory: URL?) -> [(url: URL, bytes: Int64)] {
        var out: [(url: URL, bytes: Int64)] = []
        var seen = Set<String>()
        for root in libraryRoots(extraDirectory: extraDirectory) {
            guard let enumerator = fileManager.enumerator(
                at: root.url,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                let standardized = url.standardizedFileURL
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: standardized.path, isDirectory: &isDirectory) else { continue }
                if isDirectory.boolValue {
                    let relative = relativePath(standardized, under: root.url)
                    if shouldSkipDirectory(name: standardized.lastPathComponent, relative: relative,
                                           isBaseRoot: root.isBaseRoot) {
                        enumerator.skipDescendants()
                    }
                    continue
                }
                guard LocalLibraryPolicies.Import.container(forFileName: standardized.lastPathComponent) != nil else {
                    continue
                }
                guard seen.insert(standardized.path).inserted else { continue }
                let bytes = (try? standardized.resourceValues(forKeys: [.fileSizeKey]).fileSize)
                    .map { Int64($0) } ?? 0
                out.append((standardized, bytes))
            }
        }
        return out
    }

    private func relativePath(_ url: URL, under root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(rootPath + "/") else { return url.lastPathComponent }
        return String(full.dropFirst(rootPath.count + 1))
    }

    // MARK: - 多选文件：逐首抢进 staging

    /// 旧签名（无自定义保存位置）：保留给既有调用方/旧测试；真实导入走带 `extraDirectory` 的重载。
    public func acquire(_ urls: [URL],
                        onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                        isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        await acquire(urls, extraDirectory: nil, onProgress: onProgress, isCancelled: isCancelled)
    }

    /// 多选文件 URL：每个文件独立开/关一次 security scope，先复制进 `Cache/ImportStaging`；
    /// 成功复制后立刻清掉 Inbox/tmp 的 picker 临时副本；取消/失败也要清掉剩下的临时副本，不留残留。
    /// 进度总数 = 选中的文件数；不递归文件夹（选择器只返回文件）。
    public func acquire(_ urls: [URL],
                        extraDirectory: URL?,
                        onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                        isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        _ = extraDirectory
        var acquired: [AcquiredFile] = []
        var failures: [ImportFailure] = []
        let staging = baseURL.appendingPathComponent(LocalLibraryPolicies.Import.stagingDirectory,
                                                     isDirectory: true)
        let maxBytes = LocalLibraryPolicies.Import.maxFileBytes
        try? fileManager.removeItem(at: staging)

        let work = urls.flatMap { expand($0) }
        await importLog.record("acquire.expanded inputs=\(urls.count) files=\(work.count)")
        let startedAt = Date()
        var consecutiveMissing = 0
        var stoppedEarly = false

        for (index, item) in work.enumerated() {
            if await isCancelled() {
                await importLog.record("acquire.cancelled index=\(index)/\(work.count)")
                stoppedEarly = true
                break
            }
            if LocalLibraryPolicies.Import.shouldStopGrabbing(
                elapsed: Date().timeIntervalSince(startedAt),
                consecutiveMissing: consecutiveMissing) {
                stoppedEarly = true
                await importLog.record("acquire.stop index=\(index)/\(work.count) missing=\(consecutiveMissing)")
                break
            }
            await onProgress(ImportProgress(phase: .acquiring, finished: index,
                                            total: work.count, currentFileName: item.name))
            let outcome = await acquireOne(item, staging: staging, maxBytes: maxBytes)
            switch outcome {
            case .acquired(let file):
                acquired.append(file)
                consecutiveMissing = 0
            case .failure(let failure, let isMissing):
                failures.append(failure)
                consecutiveMissing = isMissing ? consecutiveMissing + 1 : 0
            }
        }

        for item in work {
            await removePickerCopyIfNeeded(item.url, fileName: item.name)
        }
        let missed = max(0, work.count - acquired.count - failures.count)
        await onProgress(ImportProgress(phase: .acquiring,
                                        finished: min(work.count, acquired.count + failures.count),
                                        total: work.count, currentFileName: nil))
        return ImportAcquireResult(files: acquired, failures: failures,
                                   missedCount: missed, abortedEarly: stoppedEarly)
    }

    private func acquireOne(_ item: AcquireWorkItem, staging: URL, maxBytes: Int64) async -> PickerAcquireOutcome {
        let source = item.url
        let scope = source.startAccessingSecurityScopedResource()
        defer { if scope { source.stopAccessingSecurityScopedResource() } }

        let values: URLResourceValues
        do {
            values = try source.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey,
                                                         .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        } catch {
            let ns = error as NSError
            let missing = LocalLibraryPolicies.Import.isMissingFile(domain: ns.domain, code: ns.code)
            let failure = await map(error: ns, fileName: item.name, phase: "read")
            return .failure(failure, isMissing: missing)
        }
        if values.isDirectory == true {
            let failure = ImportFailure(fileName: item.name, reason: .unsupportedType,
                                        detail: "文件夹不能导入；请在系统选择器里多选文件")
            await importLog.record("acquire.fail \(item.name) directory")
            return .failure(failure, isMissing: false)
        }
        guard let container = item.container else {
            let failure = ImportFailure(fileName: item.name, reason: .unsupportedType,
                                        detail: LocalLibraryPolicies.Import.unsupportedDetail(forFileName: item.name))
            await importLog.record("acquire.fail \(item.name) unsupportedType")
            return .failure(failure, isMissing: false)
        }
        if values.isUbiquitousItem == true && values.ubiquitousItemDownloadingStatus == .notDownloaded {
            let failure = ImportFailure(fileName: item.name, reason: .notDownloaded,
                                        detail: "iCloud 占位文件还没下载到本机")
            await importLog.record("acquire.fail \(item.name) notDownloaded")
            return .failure(failure, isMissing: false)
        }
        if values.isRegularFile == false {
            let failure = ImportFailure(fileName: item.name, reason: .unsupportedType,
                                        detail: "不是文件")
            await importLog.record("acquire.fail \(item.name) not-regular-file")
            return .failure(failure, isMissing: false)
        }
        let bytes = Int64(values.fileSize ?? 0)
        if bytes <= 0 {
            let failure = ImportFailure(fileName: item.name, reason: .unreadable, detail: "文件是空的")
            await importLog.record("acquire.fail \(item.name) empty")
            return .failure(failure, isMissing: false)
        }
        if bytes > maxBytes {
            let failure = ImportFailure(fileName: item.name, reason: .tooLarge, detail: "超过 200MB")
            await importLog.record("acquire.fail \(item.name) tooLarge \(bytes)")
            return .failure(failure, isMissing: false)
        }

        let target = staging.appendingPathComponent("\(UUID().uuidString)-\(item.name)")
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: source, to: target)
        } catch {
            let ns = error as NSError
            if fileManager.fileExists(atPath: target.path) {
                try? fileManager.removeItem(at: target)
            }
            let missing = LocalLibraryPolicies.Import.isMissingFile(domain: ns.domain, code: ns.code)
            let failure = await map(error: ns, fileName: item.name, phase: "copy")
            await importLog.record("acquire.copy-failed \(item.name) \(ns.domain)/\(ns.code) \(ns.localizedDescription)")
            return .failure(failure, isMissing: missing)
        }

        await removePickerCopyIfNeeded(source, fileName: item.name)
        await importLog.record("acquire.ok \(item.name) \(bytes) -> \(target.lastPathComponent)")
        return .acquired(AcquiredFile(url: target, originalName: item.name, bytes: bytes,
                                      container: container, ownership: .externalStaged,
                                      origin: item.origin))
    }

    private func removePickerCopyIfNeeded(_ url: URL, fileName: String) async {
        guard LocalLibraryPolicies.Import.isPickerStagingCopy(url, documentsURL: baseURL,
                                                              temporaryURL: temporaryURL) else { return }
        guard fileManager.fileExists(atPath: url.path) else { return }
        do {
            try fileManager.removeItem(at: url)
            await importLog.record("acquire.temp-cleanup \(fileName) ok")
        } catch {
            await importLog.record("acquire.temp-cleanup \(fileName) failed \(error.localizedDescription)")
        }
    }

    public func discardStaged(_ acquired: AcquiredFile) async {
        // 只有外部先抢的暂存可删；`.inPlace` 是用户文件，任何情况下不删。
        guard acquired.ownership == .externalStaged else { return }
        try? fileManager.removeItem(at: acquired.url)
    }

    public func clearStagingArea() async {
        let staging = baseURL.appendingPathComponent(LocalLibraryPolicies.Import.stagingDirectory,
                                                     isDirectory: true)
        try? fileManager.removeItem(at: staging)
    }

    // MARK: - 错误映射（真实 NSError 进日志；用户只看人话 detail）

    private func map(error ns: NSError, fileName: String, phase: String) async -> ImportFailure {
        await importLog.record("acquire.fail \(fileName) phase=\(phase) \(ns.domain)/\(ns.code) \(ns.localizedDescription)")
        if LocalLibraryPolicies.Import.isMissingFile(domain: ns.domain, code: ns.code) {
            return ImportFailure(fileName: fileName, reason: .tempExpired,
                                 detail: "选中的文件已不在原位置")
        }
        if LocalLibraryPolicies.Import.isPermissionDenied(domain: ns.domain, code: ns.code) {
            return ImportFailure(fileName: fileName, reason: .permissionDenied,
                                 detail: "没有读取权限")
        }
        if LocalLibraryPolicies.Import.isOutOfSpace(domain: ns.domain, code: ns.code) {
            return ImportFailure(fileName: fileName, reason: .diskFull,
                                 detail: "存储空间不足")
        }
        if phase == "copy" {
            return ImportFailure(fileName: fileName, reason: .storageFailed,
                                 detail: "复制到暂存失败")
        }
        return ImportFailure(fileName: fileName, reason: .unreadable,
                             detail: "读不了这个文件")
    }
}

/// 读标签（`TagReadingPort` 唯一实现，M8-6 T4）：
/// - **自有解析器优先**：`TagContainerEditor.readDetails`（MP3 ID3 / FLAC Vorbis+PICTURE / M4A ilst），
///   一次读出歌名/歌手/专辑/歌词/封面/时长（旧 v2.4.75：AVFoundation 读不了 FLAC Vorbis Comment）；
/// - **AVFoundation 补缺**：时长、系统能读而自有解析没给的字段/封面（WAV/AAC 等）；
/// - 仍读不了 → `unreadable: true`（不猜；列表保留文件并标不可读）。
public actor TagReadingLive: TagReadingPort {
    public init() {}

    public func facts(atPath path: String) async -> LocalFileFacts? {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let extContainer = LocalLibraryPolicies.Import.container(forFileName: url.lastPathComponent) ?? .unknown

        var facts: LocalFileFacts
        // 映射读：标签解析器需要完整 Data 接口，但只按需触碰标签/帧头页，
        // 不把 887 首（约 7GB）整批读进堆；逐首解析，前一首的映射随作用域释放。
        if let data = try? Data(contentsOf: url, options: .mappedIfSafe) {
            facts = TagContainerEditor.readDetails(data, container: extContainer).facts
        } else {
            facts = LocalFileFacts(container: extContainer, unreadable: true)
        }
        if facts.container == nil || facts.container == .unknown {
            facts.container = extContainer
        }

        let asset = AVURLAsset(url: url)
        if let duration = try? await asset.load(.duration), duration.isNumeric {
            let seconds = CMTimeGetSeconds(duration)
            if seconds > 0 { facts.duration = seconds }
        }
        // 自有解析缺字段时，让 AVFoundation 补（FLAC 读不了时 Auto 仍可能拿到时长/部分字段）。
        if facts.title == nil || facts.artist == nil || facts.album == nil
            || facts.genre == nil || !facts.hasCover {
            if let metadata = try? await asset.load(.metadata) {
                var hasArtwork = false
                for item in metadata {
                    guard let key = item.commonKey else { continue }
                    switch key {
                    case .commonKeyTitle:
                        if facts.title == nil { facts.title = normalized(try? await item.load(.stringValue)) }
                    case .commonKeyArtist:
                        if facts.artist == nil { facts.artist = normalized(try? await item.load(.stringValue)) }
                    case .commonKeyAlbumName:
                        if facts.album == nil { facts.album = normalized(try? await item.load(.stringValue)) }
                    case .commonKeyGenre:
                        if facts.genre == nil { facts.genre = normalized(try? await item.load(.stringValue)) }
                    case .commonKeyArtwork:
                        if (try? await item.load(.dataValue)) != nil { hasArtwork = true }
                    default:
                        continue
                    }
                }
                if hasArtwork { facts.hasCover = true }
            }
        }
        return facts
    }

    public func coverData(atPath path: String) async -> Data? {
        let url = URL(fileURLWithPath: path)
        if let data = try? Data(contentsOf: url, options: .mappedIfSafe) {
            let extContainer = LocalLibraryPolicies.Import.container(forFileName: url.lastPathComponent) ?? .unknown
            let resolved = TagContainerEditor.resolvedContainer(data, fallback: extContainer)
            if let cover = TagContainerEditor.coverData(data, container: resolved), !cover.isEmpty {
                return cover
            }
        }
        // AVFoundation 兜底（WAV/系统能读的容器）。
        let asset = AVURLAsset(url: url)
        guard let metadata = try? await asset.load(.metadata) else { return nil }
        for item in metadata where item.commonKey == .commonKeyArtwork {
            if let data = try? await item.load(.dataValue), !data.isEmpty { return data }
        }
        return nil
    }

    private func normalized(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }
}

/// 导入日志（`ImportLogging` 唯一实现，M8-6 T4）：追加写 `Documents/诊断/import.log` + 进内存诊断。
/// 旧版靠它两轮定案 59s 根因；v3 内存 200 条环不够，picker/acquire/fail 必须落盘。
public actor ImportLogLive: ImportLogging {
    private let baseURL: URL
    private let diagnostics: (any DiagnosticsPort)?
    private let fileManager: FileManager

    public init(baseURL: URL = URL.documentsDirectory,
                diagnostics: (any DiagnosticsPort)? = nil,
                fileManager: FileManager = .default) {
        self.baseURL = baseURL
        self.diagnostics = diagnostics
        self.fileManager = fileManager
    }

    public func record(_ event: String) async {
        diagnostics?.record(event, level: .info)
        let directory = baseURL.appendingPathComponent("诊断", isDirectory: true)
        let url = directory.appendingPathComponent("import.log")
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(stamp)] \(event)\n"
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = Data(line.utf8)
            if fileManager.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            // 日志失败不阻断导入；内存诊断仍有一条。
            diagnostics?.record("import.log-write-failed \(error.localizedDescription)", level: .warning)
        }
    }
}

/// 本地目录快照（`LocalStorageAuditing` 唯一实现，FR-DATA-004）：只读枚举 + 显式删除。
public actor LocalStorageAuditLive: LocalStorageAuditing {
    private let baseURL: URL
    private let fileManager: FileManager

    public init(baseURL: URL = URL.documentsDirectory, fileManager: FileManager = .default) {
        self.baseURL = baseURL
        self.fileManager = fileManager
    }

    public func entries() async -> [LocalFileEntry] {
        var entries: [LocalFileEntry] = []
        for directory in LocalLibraryPolicies.StorageAudit.auditedDirectories {
            let root = baseURL.appendingPathComponent(directory)
            // 不跳过隐藏文件：`.Trash/` 与写回临时文件 `.jz-tag-*.tmp` 都以点开头，
            // 跳过就会让「废纸篓 / 临时文件」两类永远扫不到（FR-DATA-004）。
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                guard let values = try? url.resourceValues(
                    forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
                ), values.isRegularFile == true else { continue }
                entries.append(LocalFileEntry(relativePath: relativePath(for: url),
                                              bytes: Int64(values.fileSize ?? 0),
                                              modifiedAt: values.contentModificationDate ?? .distantPast))
            }
        }
        return entries
    }

    public func directoryBytes() async -> [String: Int64] {
        let entries = await entries()
        var totals: [String: Int64] = [:]
        // 按「受检目录」归并，而不是机械取路径前两段：`.Trash` 只有一层，
        // 取两段会得到 `.Trash/诊断.zip` 这种逐文件键，UI 上 .Trash 永远显示 0.0 MB。
        let directories = LocalLibraryPolicies.StorageAudit.auditedDirectories
            .sorted { $0.count > $1.count }
        for entry in entries {
            if let match = directories.first(where: {
                entry.relativePath == $0 || entry.relativePath.hasPrefix($0 + "/")
            }) {
                totals[match, default: 0] += entry.bytes
            }
        }
        return totals
    }

    public func remove(relativePaths: [String]) async {
        for path in relativePaths {
            try? fileManager.removeItem(at: baseURL.appendingPathComponent(path))
        }
    }

    public func ensureDirectory(_ relativePath: String) async {
        try? fileManager.createDirectory(
            at: baseURL.appendingPathComponent(relativePath),
            withIntermediateDirectories: true
        )
    }

    private func relativePath(for url: URL) -> String {
        let base = baseURL.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(base) else { return full }
        let trimmed = String(full.dropFirst(base.count))
        return trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
    }
}
