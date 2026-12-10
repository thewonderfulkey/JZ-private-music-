import Foundation
















enum MetaSource: String, Codable, Hashable, Sendable {

    case tag

    case filenameGuess

    case matched

    case manual

    case unmatched

    var label: String {
        switch self {
        case .tag: return "标签"
        case .filenameGuess: return "文件名推测"
        case .matched: return "联网匹配"
        case .manual: return "手动编辑"
        case .unmatched: return "未匹配"
        }
    }
}

enum MetaField: String, Codable, Hashable, CaseIterable, Sendable {
    case name, singer, album, cover

    var label: String {
        switch self {
        case .name: return "歌名"
        case .singer: return "歌手"
        case .album: return "专辑"
        case .cover: return "封面"
        }
    }
}


struct MetaProvenance: Codable, Hashable, Sendable {

    var source: MetaSource = .unmatched

    var locked: [MetaField] = []

    var matchedPlatform: String?

    var matchedID: String?

    var score: Double = 0

    var coverStale: Bool = false

    var coverRevision: Int = 0

    init(source: MetaSource = .unmatched,
         locked: [MetaField] = [],
         matchedPlatform: String? = nil,
         matchedID: String? = nil,
         score: Double = 0,
         coverStale: Bool = false,
         coverRevision: Int = 0) {
        self.source = source
        self.locked = locked
        self.matchedPlatform = matchedPlatform
        self.matchedID = matchedID
        self.score = score
        self.coverStale = coverStale
        self.coverRevision = coverRevision
    }

    func isLocked(_ field: MetaField) -> Bool { locked.contains(field) }

    mutating func lock(_ field: MetaField) {
        if !locked.contains(field) { locked.append(field) }
    }

    mutating func unlock(_ field: MetaField) {
        locked.removeAll { $0 == field }
    }


    var logTag: String {
        if let p = matchedPlatform, !p.isEmpty, source == .matched { return "matched:\(p)" }
        return source.rawValue
    }


    static func needsFill(_ song: Song) -> Bool {
        let meta = song.meta
        if song.name.isEmpty || song.singer.isEmpty || song.album.isEmpty { return true }
        return meta == nil || meta?.source == .unmatched || meta?.source == .tag
            || meta?.matchedID == nil
    }
}
