import Foundation




















enum DownloadLocation {




    static let defaultFolderName = DownloadPathRules.defaultFolderName


    static let bookmarkKey = "download_folder_bookmark"


    static let folderNameKey = "download_folder_name"

    private static let scopeLock = NSLock()

    private static var openScopes: Set<String> = []



    static func defaultDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(defaultFolderName, isDirectory: true)
    }




    static func makeBookmark(for url: URL) -> Data? {
        try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }


    static func resolve(bookmark: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark,
                                 options: [],
                                 relativeTo: nil,
                                 bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else { return nil }


        return url
    }








    static func currentDirectory() -> URL {
        if let data = UserDefaults.standard.data(forKey: bookmarkKey),
           let external = resolve(bookmark: data) {
            openScope(at: external)
            return external
        }
        if let name = subfolderName(), let dir = ensuredSubfolder(name) {
            return dir
        }
        return ensureDefaultDirectory()
    }


    static func subfolderName() -> String? {
        guard let name = UserDefaults.standard.string(forKey: folderNameKey),
              !name.isEmpty, name != defaultFolderName else { return nil }
        return name
    }


    static func ensuredSubfolder(_ name: String) -> URL? {
        let dir = documentsDirectory().appendingPathComponent(name, isDirectory: true)
        if FileManager.default.fileExists(atPath: dir.path) { return dir }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        } catch {
            return nil
        }
    }


    static func createSubfolder(_ rawName: String) -> URL? {
        guard let name = DownloadPathRules.sanitizedFolderName(rawName) else { return nil }
        return ensuredSubfolder(name)
    }

    static func documentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }


    static var currentLabel: String {
        if let name = UserDefaults.standard.string(forKey: folderNameKey), !name.isEmpty {
            return name
        }
        return defaultFolderName
    }


    static var isCustomFolder: Bool {
        if savedCustomDirectory() != nil { return true }
        return subfolderName() != nil
    }




    static var defaultPathText: String {
        DownloadPathRules.defaultPathText
    }




    static func musicDirectory() -> URL {
        ensuredSubdirectory(DownloadPathRules.musicSubfolder)
    }


    static func lyricsDirectory() -> URL {
        ensuredSubdirectory(DownloadPathRules.lyricsSubfolder)
    }


    static func coverDirectory() -> URL {
        ensuredSubdirectory(DownloadPathRules.coverSubfolder)
    }


    static func ensuredSubdirectory(_ name: String) -> URL {
        let root = currentDirectory()
        let dir = root.appendingPathComponent(name, isDirectory: true)
        if FileManager.default.fileExists(atPath: dir.path) { return dir }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        } catch {
            return root
        }
    }


    static func legacySidecarCandidates() -> [URL] {
        var urls: [URL] = []
        let legacy = documentsDirectory().appendingPathComponent("Music", isDirectory: true)
        if FileManager.default.fileExists(atPath: legacy.path) { urls.append(legacy) }
        return urls
    }


    static func savedCustomDirectory() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        return resolve(bookmark: data)
    }





    static var currentPathText: String {
        if let custom = savedCustomDirectory() { return breadcrumb(for: custom) }
        if let name = subfolderName() { return "文件 › JZ 音乐 › " + name }
        return defaultPathText
    }


    static var currentAbsolutePathText: String {
        if let custom = savedCustomDirectory() { return custom.path }
        if let name = subfolderName() {
            return documentsDirectory().appendingPathComponent(name, isDirectory: true).path
        }
        return defaultDirectory().path
    }


    static func breadcrumb(for url: URL) -> String {
        DownloadPathRules.breadcrumb(path: url.standardizedFileURL.path)
    }




    static func openScope(at directory: URL) {
        guard !isInsideAppContainer(directory) else { return }
        let path = directory.standardizedFileURL.path
        scopeLock.lock()
        let already = openScopes.contains(path)
        if !already { openScopes.insert(path) }
        scopeLock.unlock()
        if !already { _ = directory.startAccessingSecurityScopedResource() }
    }


    static func openScope(forFile fileURL: URL) {
        openScope(at: fileURL.deletingLastPathComponent())
    }





    static func isWritable(_ directory: URL) -> Bool {
        let probe = directory.appendingPathComponent(".jz-write-test-\(UUID().uuidString)")
        let created = FileManager.default.createFile(atPath: probe.path, contents: Data("ok".utf8))
        guard created else { return false }
        try? FileManager.default.removeItem(at: probe)
        return true
    }



    private static func ensureDefaultDirectory() -> URL {
        let dir = defaultDirectory()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func isInsideAppContainer(_ url: URL) -> Bool {
        let home = NSHomeDirectory()
        return url.standardizedFileURL.path.hasPrefix(home)
    }






    static func applyBackupExclusion(_ excluded: Bool) {
        let roots = [currentDirectory(), musicDirectory(), lyricsDirectory(), coverDirectory()]
        for dir in roots {
            var values = URLResourceValues()
            values.isExcludedFromBackup = excluded
            var url = dir
            try? url.setResourceValues(values)

            guard let en = FileManager.default.enumerator(
                at: dir, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var guardCount = 0
            while let f = en.nextObject() as? URL {
                guardCount += 1
                if guardCount > 5000 { break }
                var v = URLResourceValues()
                v.isExcludedFromBackup = excluded
                var target = f
                try? target.setResourceValues(v)
            }
        }
    }
}
