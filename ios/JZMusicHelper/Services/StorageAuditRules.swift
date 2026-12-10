import Foundation










enum StorageAuditRules {


    static func isTagTempArtifact(_ name: String) -> Bool {
        name.hasPrefix(".tags-") || name.hasPrefix(".embed-")
    }


    static func isAudio(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ImportRules.playableExtensions.contains(ext)
    }






    static func isOrphan(fileName: String, referenced: Set<String>) -> Bool {
        guard !fileName.hasPrefix(".") else { return false }
        guard isAudio(fileName) else { return false }
        return !referenced.contains(fileName)
    }


    static func referencedNames(_ items: [DownloadItem]) -> Set<String> {
        var out = Set<String>()
        for item in items {
            if !item.fileName.isEmpty { out.insert(item.fileName) }
            if let path = item.localPath, !path.isEmpty {
                out.insert((path as NSString).lastPathComponent)
            }
        }
        return out
    }
}
