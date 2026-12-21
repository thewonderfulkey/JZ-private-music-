import AVFoundation
import Foundation
import JZCore
import JZDomain

/// 导入源（`LocalImportSourceing` 唯一实现，M8-6 T4）：
/// - 外部选择器 URL：**全部 I/O 都在这里、`startAccessing` 之后**（属性、iCloud 判定、复制/移动进 staging）；
/// - `acquire` 先全抢进 `Cache/ImportStaging`（40s 预算 / 连续 5 个 ENOENT 熔断），之后引擎再慢慢解析；
/// - App 内目录递归扫描（Documents 根 + Download/Music + 自定义保存位置；排除 Cache/Data/诊断/旁车目录），
///   只返回候选，是否已认领由引擎按记录过滤。
public actor LocalImportSourceLive: LocalImportSourceing {
    private let baseURL: URL
    private let fileManager: FileManager
    private let importLog: any ImportLogging

    /// 相对 Documents 的排除目录：缓存/数据/诊断/旁车（音频不会在这里；`ImportStaging` 另按名字排除）。
    private let excludedRelativePaths: Set<String> = [
        "Cache", "Data", "诊断", ".Trash", "Download/Cover", "Download/Lyrics"
    ]

    public init(baseURL: URL = URL.documentsDirectory,
                fileManager: FileManager = .default,
                importLog: any ImportLogging = NoopImportLog()) {
        self.baseURL = baseURL
        self.fileManager = fileManager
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
        var roots: [URL] = [baseURL]
        if let extra = extraDirectory?.standardizedFileURL {
            let base = baseURL.standardizedFileURL
            let insideBase = extra.path == base.path || extra.path.hasPrefix(base.path + "/")
            if !insideBase { roots.append(extra) }
        }
        var out: [(url: URL, bytes: Int64)] = []
        var seen = Set<String>()
        for root in roots {
            let isBaseRoot = root.standardizedFileURL.path == baseURL.standardizedFileURL.path
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                let standardized = url.standardizedFileURL
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: standardized.path, isDirectory: &isDirectory) else { continue }
                if isDirectory.boolValue {
                    let relative = relativePath(standardized, under: root)
                    if shouldSkipDirectory(name: standardized.lastPathComponent, relative: relative,
                                           isBaseRoot: isBaseRoot) {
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

    private func shouldSkipDirectory(name: String, relative: String, isBaseRoot: Bool) -> Bool {
        if name.hasPrefix(".") || name == "ImportStaging" { return true }
        if isBaseRoot { return excludedRelativePaths.contains(relative) }
        return ["Cover", "Lyrics", "ImportStaging", "Cache", "Data", "诊断"].contains(name)
    }

    // MARK: - 先全抢进 staging

    public func acquire(_ urls: [URL],
                        onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                        isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        var acquired: [AcquiredFile] = []
        var failures: [ImportFailure] = []
        var missed = 0
        var abortedEarly = false
        var consecutiveMissing = 0
        let staging = baseURL.appendingPathComponent(LocalLibraryPolicies.Import.stagingDirectory,
                                                     isDirectory: true)
        let budget = LocalLibraryPolicies.Import.grabBudgetSeconds
        let startedAt = Date()
        let maxBytes = LocalLibraryPolicies.Import.maxFileBytes
        let abortAfter = LocalLibraryPolicies.Import.consecutiveMissingAbort
        // 上次异常退出残留的暂存：新一批开始前清掉，避免占空间/混入扫描（引擎保证同一时刻仅一批）。
        try? fileManager.removeItem(at: staging)

        for (index, url) in urls.enumerated() {
            if await isCancelled() {
                missed = max(0, urls.count - index)
                abortedEarly = true
                break
            }
            if Date().timeIntervalSince(startedAt) >= budget {
                missed = max(0, urls.count - index)
                abortedEarly = true
                await importLog.record("acquire.budget-stop index=\(index) elapsed=\(Int(Date().timeIntervalSince(startedAt)))s")
                break
            }
            await onProgress(ImportProgress(phase: .acquiring, finished: index,
                                            total: urls.count, currentFileName: url.lastPathComponent))

            let name = url.lastPathComponent
            guard let container = LocalLibraryPolicies.Import.container(forFileName: name) else {
                failures.append(ImportFailure(fileName: name, reason: .unsupportedType,
                                              detail: LocalLibraryPolicies.Import.unsupportedDetail(forFileName: name)))
                await importLog.record("acquire.fail \(name) unsupportedType")
                continue
            }

            // 安全作用域：先开，再做任何属性读取/复制；用完立刻关（旧版 r167 的 667 次泄漏不再犯）。
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            // iCloud 占位（未下载）先判：ASCopy 正常情况下会先落盘，但外部/异常时可能仍是占位。
            if let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
               values.isUbiquitousItem == true,
               values.ubiquitousItemDownloadingStatus == .notDownloaded {
                failures.append(ImportFailure(fileName: name, reason: .notDownloaded,
                                              detail: "iCloud 占位文件还没下载到本机"))
                await importLog.record("acquire.fail \(name) notDownloaded")
                continue
            }

            let attributes: URLResourceValues
            do {
                attributes = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            } catch {
                let ns = error as NSError
                let mapped = await map(error: ns, fileName: name, phase: "read")
                failures.append(mapped.failure)
                if mapped.isMissing {
                    consecutiveMissing += 1
                    if consecutiveMissing >= abortAfter {
                        abortedEarly = true
                        missed = max(0, urls.count - index - 1)
                        await importLog.record("acquire.missing-abort count=\(consecutiveMissing) at=\(index)")
                        break
                    }
                } else {
                    consecutiveMissing = 0
                }
                continue
            }
            if attributes.isRegularFile == false {
                failures.append(ImportFailure(fileName: name, reason: .unsupportedType,
                                              detail: "不是文件（文件夹不能直接导入）"))
                await importLog.record("acquire.fail \(name) not-regular-file")
                consecutiveMissing = 0
                continue
            }
            let bytes = Int64(attributes.fileSize ?? 0)
            if bytes <= 0 {
                failures.append(ImportFailure(fileName: name, reason: .unreadable, detail: "文件是空的"))
                await importLog.record("acquire.fail \(name) empty")
                consecutiveMissing = 0
                continue
            }
            if bytes > maxBytes {
                failures.append(ImportFailure(fileName: name, reason: .tooLarge, detail: "超过 200MB"))
                await importLog.record("acquire.fail \(name) tooLarge \(bytes)")
                consecutiveMissing = 0
                continue
            }

            let target = staging.appendingPathComponent("\(UUID().uuidString)-\(name)")
            do {
                try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                if isPickerStagingFile(url) {
                    // 选择器 asCopy 的临时副本：同卷 move，少一次整文件拷贝（也顺手清掉 tmp 副本）。
                    do {
                        try fileManager.moveItem(at: url, to: target)
                    } catch {
                        if fileManager.fileExists(atPath: target.path) {
                            try? fileManager.removeItem(at: target)
                        }
                        try fileManager.copyItem(at: url, to: target)
                    }
                } else {
                    // 用户自己的文件 / 外部 provider：只复制，绝不移动/删除源文件。
                    try fileManager.copyItem(at: url, to: target)
                }
            } catch {
                let ns = error as NSError
                if fileManager.fileExists(atPath: target.path) {
                    try? fileManager.removeItem(at: target)
                }
                let mapped = await map(error: ns, fileName: name, phase: "copy")
                failures.append(mapped.failure)
                await importLog.record("acquire.copy-failed \(name) \(ns.domain)/\(ns.code) \(ns.localizedDescription)")
                consecutiveMissing = 0
                continue
            }

            consecutiveMissing = 0
            acquired.append(AcquiredFile(url: target, originalName: name, bytes: bytes,
                                         container: container, ownership: .externalStaged,
                                         origin: .picker))
            await importLog.record("acquire.ok \(name) \(bytes) -> \(target.lastPathComponent)")
        }

        await onProgress(ImportProgress(phase: .acquiring,
                                        finished: min(urls.count, acquired.count + failures.count),
                                        total: urls.count, currentFileName: nil))
        return ImportAcquireResult(files: acquired, failures: failures,
                                   missedCount: missed, abortedEarly: abortedEarly)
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

    private func map(error ns: NSError, fileName: String, phase: String) async -> (failure: ImportFailure, isMissing: Bool) {
        await importLog.record("acquire.fail \(fileName) phase=\(phase) \(ns.domain)/\(ns.code) \(ns.localizedDescription)")
        if LocalLibraryPolicies.Import.isMissingFile(domain: ns.domain, code: ns.code) {
            return (ImportFailure(fileName: fileName, reason: .tempExpired,
                                  detail: "系统临时副本已不存在"), true)
        }
        if LocalLibraryPolicies.Import.isPermissionDenied(domain: ns.domain, code: ns.code) {
            return (ImportFailure(fileName: fileName, reason: .permissionDenied,
                                  detail: "没有读取权限"), false)
        }
        if LocalLibraryPolicies.Import.isOutOfSpace(domain: ns.domain, code: ns.code) {
            return (ImportFailure(fileName: fileName, reason: .diskFull,
                                  detail: "存储空间不足"), false)
        }
        if phase == "copy" {
            return (ImportFailure(fileName: fileName, reason: .storageFailed,
                                  detail: "复制到暂存失败"), false)
        }
        return (ImportFailure(fileName: fileName, reason: .unreadable,
                              detail: "读不了这个文件"), false)
    }

    private func isPickerStagingFile(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let tmp = NSTemporaryDirectory()
        if !tmp.isEmpty {
            let tmpURL = URL(fileURLWithPath: tmp).standardizedFileURL.path
            let rawTmp = tmp.hasSuffix("/") ? String(tmp.dropLast()) : tmp
            if path.hasPrefix(tmpURL) || path.hasPrefix(rawTmp) {
                return true
            }
        }
        let inbox = baseURL.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.path
        return path.hasPrefix(inbox + "/")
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
        if let data = try? Data(contentsOf: url) {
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
        if facts.title == nil || facts.artist == nil || facts.album == nil || !facts.hasCover {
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
        if let data = try? Data(contentsOf: url) {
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
