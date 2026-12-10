import Foundation
















struct StorageAuditReport {
    struct Section: Identifiable {
        let id: String
        let title: String
        let bytes: Int64
        let files: Int
    }

    struct FileEntry: Identifiable {
        let id: String
        let name: String
        let bytes: Int64
        let url: URL
    }

    var sections: [Section] = []

    var libraryBytes: Int64 = 0
    var libraryCount: Int = 0

    var orphans: [FileEntry] = []

    var tempArtifacts: [FileEntry] = []

    var stagingBytes: Int64 = 0
    var stagingFiles: Int = 0
    var stagingPath: String = ""




    var staleTmpFiles: [FileEntry] = []




    var trashBytes: Int64 = 0
    var trashFiles: Int = 0
    var trashURL: URL?

    var orphanBytes: Int64 { orphans.reduce(0) { $0 + $1.bytes } }
    var tempBytes: Int64 { tempArtifacts.reduce(0) { $0 + $1.bytes } }



    var totalBytes: Int64 { sections.reduce(0) { $0 + $1.bytes } + stagingBytes }


    var audioBytes: Int64 = 0
    var audioFiles: Int = 0



    var overheadBytes: Int64 { max(0, totalBytes - audioBytes) }


    var audioWasteBytes: Int64 { max(0, audioBytes - libraryBytes) }


    var wasteBytes: Int64 { max(0, totalBytes - libraryBytes) }
}

enum StorageAudit {


    static func run(items: [DownloadItem]) async -> StorageAuditReport {
        await Task.detached(priority: .userInitiated) { () -> StorageAuditReport in
            var report = StorageAuditReport()
            report.libraryCount = items.count
            report.libraryBytes = items.reduce(0) { $0 + $1.totalBytes }

            let fm = FileManager.default
            let docs = DownloadLocation.documentsDirectory()
            let music = DownloadLocation.musicDirectory()
            let root = DownloadLocation.currentDirectory()
            let staging = DownloadManager.importStagingDirectory()







            var seen = Set<String>()
            @discardableResult
            func addSection(_ title: String, _ url: URL) -> (Int64, Int) {
                let path = url.standardizedFileURL.path
                guard seen.insert(path).inserted else { return (0, 0) }
                let (bytes, files) = measure(url)
                report.sections.append(.init(id: path, title: title, bytes: bytes, files: files))
                return (bytes, files)
            }

            let lyrics = DownloadLocation.lyricsDirectory()
            let covers = DownloadLocation.coverDirectory()
            let (rootTotal, _) = measure(root)
            let audio = addSection("音频（Music）", music)
            report.audioBytes = audio.0
            report.audioFiles = audio.1
            let cover = addSection("封面（Cover）", covers)
            let lyric = addSection("歌词（Lyrics）", lyrics)
            let restOfRoot = max(0, rootTotal - audio.0 - cover.0 - lyric.0)
            if restOfRoot > 1_000_000 {
                report.sections.append(.init(id: root.path + "#rest", title: "下载目录里其它文件",
                                             bytes: restOfRoot, files: 0))
            }

            if let loose = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: [.isDirectoryKey],
                                                       options: []) {
                for url in loose where !isDirectory(url) {
                    let seg = url.lastPathComponent
                    seen.insert(url.standardizedFileURL.path)
                    report.sections.append(.init(id: url.path, title: "根目录散落：\(seg)",
                                                 bytes: size(of: url), files: 1))
                }
                for url in loose where isDirectory(url) {
                    let path = url.standardizedFileURL.path
                    if path == root.standardizedFileURL.path || path == staging.standardizedFileURL.path {
                        continue
                    }
                    addSection(displayName(for: url.lastPathComponent), url)
                }
            }
            addSection("Library（缓存 / 偏好 / 数据库）",
                       URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library"))
            addSection("tmp（系统临时）",
                       URL(fileURLWithPath: NSTemporaryDirectory()))


            let stagingCount = countFiles(staging)
            report.stagingFiles = stagingCount.files
            report.stagingBytes = stagingCount.bytes
            report.stagingPath = staging.path


            let referenced = StorageAuditRules.referencedNames(items)
            if let files = try? fm.contentsOfDirectory(at: music, includingPropertiesForKeys: nil,
                                                       options: []) {
                for url in files where StorageAuditRules.isOrphan(fileName: url.lastPathComponent,
                                                                 referenced: referenced) {
                    report.orphans.append(.init(id: url.path, name: url.lastPathComponent,
                                                bytes: size(of: url), url: url))
                }
                report.orphans.sort { $0.bytes > $1.bytes }
            }




            let trash = docs.appendingPathComponent(".Trash", isDirectory: true)
            if fm.fileExists(atPath: trash.path) {
                let m = countFiles(trash)
                report.trashBytes = m.bytes
                report.trashFiles = m.files
                report.trashURL = trash
            }


            if let en = fm.enumerator(at: docs, includingPropertiesForKeys: [.isRegularFileKey],
                                      options: [.skipsPackageDescendants]) {
                for case let url as URL in en
                where StorageAuditRules.isTagTempArtifact(url.lastPathComponent) {
                    report.tempArtifacts.append(.init(id: url.path, name: url.lastPathComponent,
                                                      bytes: size(of: url), url: url))
                }
            }
            report.tempArtifacts.sort { $0.bytes > $1.bytes }


            let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            let cutoff = Date().addingTimeInterval(-3600)
            if let en = fm.enumerator(at: tmp,
                                      includingPropertiesForKeys: [.isRegularFileKey,
                                                                   .contentModificationDateKey],
                                      options: [.skipsPackageDescendants]) {
                for case let url as URL in en {
                    let v = try? url.resourceValues(forKeys: [.isRegularFileKey,
                                                              .contentModificationDateKey])
                    guard v?.isRegularFile == true else { continue }
                    guard let modified = v?.contentModificationDate, modified < cutoff else { continue }
                    report.staleTmpFiles.append(.init(id: url.path, name: url.lastPathComponent,
                                                      bytes: size(of: url), url: url))
                }
            }
            report.staleTmpFiles.sort { $0.bytes > $1.bytes }
            return report
        }.value
    }




    @discardableResult
    static func delete(_ entries: [StorageAuditReport.FileEntry]) -> Int64 {
        var freed: Int64 = 0
        let fm = FileManager.default
        for entry in entries {
            let before = size(of: entry.url)
            if (try? fm.removeItem(at: entry.url)) != nil { freed += before }
        }
        return freed
    }





    @discardableResult
    static func clearTrash() -> Int64 {
        let trash = DownloadLocation.documentsDirectory()
            .appendingPathComponent(".Trash", isDirectory: true)
        let before = countFiles(trash).bytes
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: trash, includingPropertiesForKeys: nil) else { return 0 }
        for f in files { try? FileManager.default.removeItem(at: f) }
        return max(0, before - countFiles(trash).bytes)
    }


    @discardableResult
    static func clearStaging() -> Int64 {
        let dir = DownloadManager.importStagingDirectory()
        let before = countFiles(dir).bytes
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir,
                                                                     includingPropertiesForKeys: nil) else {
            return 0
        }
        for f in files { try? FileManager.default.removeItem(at: f) }
        return max(0, before - countFiles(dir).bytes)
    }



    private static func displayName(for folder: String) -> String {
        switch folder {
        case "ImportStaging": return "导入暂存（ImportStaging）"
        case "Inbox": return "其他 App 送来（Inbox）"
        case "诊断": return "诊断日志"
        case ".Trash": return "「文件」App 废纸篓（.Trash）"
        default: return folder
        }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    private static func size(of url: URL) -> Int64 {
        let v = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
        if let allocated = v?.totalFileAllocatedSize { return Int64(allocated) }
        return Int64(v?.fileSize ?? 0)
    }


    private static func measure(_ url: URL) -> (bytes: Int64, files: Int) {
        guard isDirectory(url) else { return (size(of: url), 1) }
        return countFiles(url)
    }

    private static func countFiles(_ dir: URL) -> (bytes: Int64, files: Int) {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: dir,
                                     includingPropertiesForKeys: [.isRegularFileKey,
                                                                  .totalFileAllocatedSizeKey,
                                                                  .fileSizeKey],
                                     options: [.skipsPackageDescendants]) else { return (0, 0) }
        var bytes: Int64 = 0
        var files = 0
        for case let url as URL in en {
            let v = try? url.resourceValues(forKeys: [.isRegularFileKey,
                                                      .totalFileAllocatedSizeKey,
                                                      .fileSizeKey])
            guard v?.isRegularFile == true else { continue }
            files += 1
            if let allocated = v?.totalFileAllocatedSize {
                bytes += Int64(allocated)
            } else {
                bytes += Int64(v?.fileSize ?? 0)
            }
        }
        return (bytes, files)
    }
}
