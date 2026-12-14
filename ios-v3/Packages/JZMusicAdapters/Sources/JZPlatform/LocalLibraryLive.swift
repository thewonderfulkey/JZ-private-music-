import AVFoundation
import Foundation
import JZCore
import JZDomain

/// 导入源（`LocalImportSourceing` 唯一实现，FR-LIB-001）：
/// 系统文件选择器给的 URL → 安全作用域读取后拷进暂存；App 目录浏览直接列 `Documents` 与 `Download/Music`。
public actor LocalImportSourceLive: LocalImportSourceing {
    private let baseURL: URL
    private let fileManager: FileManager

    public init(baseURL: URL = URL.documentsDirectory, fileManager: FileManager = .default) {
        self.baseURL = baseURL
        self.fileManager = fileManager
    }

    public func appFolderAudioFiles() async -> [LocalImportCandidate] {
        var candidates: [LocalImportCandidate] = []
        var seen = Set<String>()
        for directory in [baseURL, baseURL.appendingPathComponent(DownloadPolicies.musicDirectory)] {
            guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { continue }
            for name in names {
                guard let container = LocalLibraryPolicies.Import.container(forFileName: name) else {
                    continue
                }
                let url = directory.appendingPathComponent(name)
                guard let bytes = fileBytes(at: url), bytes > 0,
                      bytes <= LocalLibraryPolicies.Import.maxFileBytes,
                      seen.insert(url.path).inserted else {
                    continue
                }
                candidates.append(LocalImportCandidate(url: url, fileName: name, bytes: bytes,
                                                       container: container))
            }
        }
        return candidates.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
    }

    public func stage(_ url: URL) async throws(AppFailure) -> StagedImport {
        let fileName = url.lastPathComponent
        guard let container = LocalLibraryPolicies.Import.container(forFileName: fileName) else {
            throw AppFailure.unknown("import-unsupported-type")
        }
        guard let bytes = fileBytes(at: url), bytes > 0,
              bytes <= LocalLibraryPolicies.Import.maxFileBytes else {
            throw AppFailure.unknown("import-too-large")
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let staging = baseURL.appendingPathComponent(LocalLibraryPolicies.Import.stagingDirectory)
        let target = staging.appendingPathComponent("\(UUID().uuidString)-\(fileName)")
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: url, to: target)
        } catch {
            throw AppFailure.unknown("import-stage")
        }
        return StagedImport(url: target, fileName: fileName, bytes: bytes, container: container)
    }

    public func discardStaged(_ staged: StagedImport) async {
        try? fileManager.removeItem(at: staged.url)
    }

    public func clearStagingArea() async {
        let staging = baseURL.appendingPathComponent(LocalLibraryPolicies.Import.stagingDirectory)
        try? fileManager.removeItem(at: staging)
    }

    private func fileBytes(at url: URL) -> Int64? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.int64Value
    }
}

/// 读标签（`TagReadingPort` 唯一实现）：AVFoundation 读通用元数据 + 时长 + 封面；
/// 读不了返回 `unreadable`（不猜、不丢记录）。
public actor TagReadingLive: TagReadingPort {
    public init() {}

    public func facts(atPath path: String) async -> LocalFileFacts? {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let container = LocalLibraryPolicies.Import.container(forFileName: url.lastPathComponent)
        let asset = AVURLAsset(url: url)
        do {
            let metadata = try await asset.load(.metadata)
            var title: String?
            var artist: String?
            var album: String?
            var hasCover = false
            for item in metadata {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    title = try await item.load(.stringValue)
                case .commonKeyArtist:
                    artist = try await item.load(.stringValue)
                case .commonKeyAlbumName:
                    album = try await item.load(.stringValue)
                case .commonKeyArtwork:
                    hasCover = (try await item.load(.dataValue)) != nil
                default:
                    continue
                }
            }
            let duration = try await asset.load(.duration)
            let seconds = duration.isNumeric ? CMTimeGetSeconds(duration) : nil
            return LocalFileFacts(title: normalized(title), artist: normalized(artist),
                                  album: normalized(album),
                                  duration: (seconds ?? 0) > 0 ? seconds : nil,
                                  hasCover: hasCover, container: container)
        } catch {
            return LocalFileFacts(container: container, unreadable: true)
        }
    }

    public func coverData(atPath path: String) async -> Data? {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let metadata = try? await asset.load(.metadata) else { return nil }
        for item in metadata where item.commonKey == .commonKeyArtwork {
            if let data = try? await item.load(.dataValue) { return data }
        }
        return nil
    }

    private func normalized(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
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
