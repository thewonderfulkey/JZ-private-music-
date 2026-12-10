import Foundation





struct StreamSource: Identifiable, Codable, Hashable, Sendable {
    let url: String
    let backendName: String
    let platform: MusicPlatform
    let quality: QualityLevel
    let format: String
    let note: String
    var directId: Bool = false
    var kbps: Int64 = 0
    var totalBytes: Int64 = 0


    var rangeOK: Bool? = nil







    var matchedName: String? = nil
    var matchedSinger: String? = nil
    var matchedPlatformID: String? = nil
    var matchedDurationSec: Double? = nil

    var id: String { "\(platform.rawValue)_\(backendName)_\(quality.rawValue)" }


    func matched(_ song: Song) -> StreamSource {
        var copy = self
        copy.matchedName = song.name
        copy.matchedSinger = song.singer
        copy.matchedPlatformID = song.platformID
        copy.matchedDurationSec = song.duration
        return copy
    }


    static func kbps(totalBytes: Int64, durationSec: Int) -> Int64 {
        guard durationSec > 0, totalBytes > 0 else { return 0 }
        return totalBytes * 8 / Int64(durationSec) / 1000
    }
}


enum DownloadStatus: String, Codable {
    case pending
    case downloading
    case completed
    case failed
    case cancelled
}





enum CompanionState: String, Codable {

    case pending

    case running

    case done

    case failed

    case confirm
}






enum SongFileState: String, Codable {

    case inSync

    case sidecarOnly

    case missing

    case unsupported




    case fileMissing
}



enum FieldTruth: String, Codable {

    case ok

    case differs

    case missing

    case empty
}



struct SongFileTruth: Codable, Hashable {
    var title: FieldTruth = .empty
    var artist: FieldTruth = .empty
    var album: FieldTruth = .empty
    var cover: FieldTruth = .empty
    var lyrics: FieldTruth = .empty

    var hasCoverSidecar = false
    var hasLyricsSidecar = false

    var unsupported = false

    var note: String?


    var problems: [String] {
        if unsupported { return [note ?? "这个容器写不了标签（只能靠旁车）"] }
        var out: [String] = []
        func add(_ field: FieldTruth, _ name: String) {
            switch field {
            case .missing: out.append("\(name)没写进文件")
            case .differs: out.append("\(name)还是旧值")
            case .ok, .empty: break
            }
        }
        add(title, "歌名")
        add(artist, "歌手")
        add(album, "专辑")
        add(cover, "封面")
        add(lyrics, "歌词")
        return out
    }

    var isAligned: Bool { problems.isEmpty }


    var state: SongFileState {
        if unsupported { return .unsupported }
        if isAligned { return .inSync }
        if cover != .ok, !hasCoverSidecar { return .missing }
        return .sidecarOnly
    }


    var compact: String {
        "title=\(title.rawValue) artist=\(artist.rawValue) album=\(album.rawValue)"
            + " cover=\(cover.rawValue) lyrics=\(lyrics.rawValue)"
    }


    var fieldRows: [(name: String, truth: FieldTruth)] {
        [("歌名", title), ("歌手", artist), ("专辑", album), ("封面", cover), ("歌词", lyrics)]
    }
}

struct DownloadItem: Identifiable, Codable, Hashable {
    let id: UUID


    var song: Song
    let streamURL: String
    let backendName: String

    var quality: QualityLevel
    var fileName: String
    var localPath: String?
    var status: DownloadStatus
    var progress: Double
    var receivedBytes: Int64
    var totalBytes: Int64


    var expectedBytes: Int64?
    var createdAt: Date
    var finishedAt: Date?
    var errorMessage: String?


    var actualNote: String?



    var companionsNote: String?


    var origin: String?

    var contentHash: String?


    var companionState: CompanionState?

    var companionAttempts: Int?

    var companionNextAt: Date?

    var companionReason: String?

    var matchSuggest: Song?


    var fileTruth: SongFileTruth?




    var fileMissing: Bool?









    var matchedName: String?
    var matchedSinger: String?
    var matchedPlatformID: String?
    var matchedDurationSec: Double?

    var fileDurationSec: Double?



    var fileState: SongFileState? {
        if fileMissing == true { return .fileMissing }
        return fileTruth?.state
    }

    init(id: UUID = UUID(),
         song: Song,
         streamURL: String,
         backendName: String,
         quality: QualityLevel,
         fileName: String = "",
         localPath: String? = nil,
         status: DownloadStatus = .pending,
         progress: Double = 0,
         receivedBytes: Int64 = 0,
         totalBytes: Int64 = 0,
         expectedBytes: Int64? = nil,
         createdAt: Date = Date(),
         finishedAt: Date? = nil,
         errorMessage: String? = nil,
         actualNote: String? = nil,
         companionsNote: String? = nil,
         origin: String? = nil,
         contentHash: String? = nil,
         companionState: CompanionState? = nil,
         companionAttempts: Int? = nil,
         companionNextAt: Date? = nil,
         companionReason: String? = nil,
         matchSuggest: Song? = nil,
         fileTruth: SongFileTruth? = nil,
         matchedName: String? = nil,
         matchedSinger: String? = nil,
         matchedPlatformID: String? = nil,
         matchedDurationSec: Double? = nil,
         fileDurationSec: Double? = nil) {
        self.id = id
        self.song = song
        self.streamURL = streamURL
        self.backendName = backendName
        self.quality = quality
        self.fileName = fileName
        self.localPath = localPath
        self.status = status
        self.progress = progress
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
        self.expectedBytes = expectedBytes
        self.createdAt = createdAt
        self.finishedAt = finishedAt
        self.errorMessage = errorMessage
        self.actualNote = actualNote
        self.companionsNote = companionsNote
        self.origin = origin
        self.contentHash = contentHash
        self.companionState = companionState
        self.companionAttempts = companionAttempts
        self.companionNextAt = companionNextAt
        self.companionReason = companionReason
        self.matchSuggest = matchSuggest
        self.fileTruth = fileTruth
        self.matchedName = matchedName
        self.matchedSinger = matchedSinger
        self.matchedPlatformID = matchedPlatformID
        self.matchedDurationSec = matchedDurationSec
        self.fileDurationSec = fileDurationSec
    }

    var progressText: String {
        guard totalBytes > 0 else { return "--%" }
        return String(format: "%.0f%%", progress * 100)
    }

    var sizeText: String {
        ByteText.human(totalBytes)
    }








    static func newestFirst(_ items: [DownloadItem]) -> [DownloadItem] {
        items.enumerated()
            .sorted { a, b in
                if a.element.createdAt != b.element.createdAt {
                    return a.element.createdAt > b.element.createdAt
                }
                return a.offset > b.offset
            }
            .map(\.element)
    }
}





enum BatchSelection {


    static func isAllSelected(picked: Set<UUID>, visible: [UUID]) -> Bool {
        guard !visible.isEmpty else { return false }
        return visible.allSatisfy { picked.contains($0) }
    }




    static func togglingAll(picked: Set<UUID>, visible: [UUID]) -> Set<UUID> {
        if isAllSelected(picked: picked, visible: visible) {
            return picked.subtracting(visible)
        }
        return picked.union(visible)
    }


    static func toggling(_ picked: Set<UUID>, _ id: UUID) -> Set<UUID> {
        picked.contains(id) ? picked.subtracting([id]) : picked.union([id])
    }


    static func pruning(_ picked: Set<UUID>, visible: [UUID]) -> Set<UUID> {
        picked.intersection(visible)
    }






    static func isBarVisible(selectMode: Bool, pickedCount: Int) -> Bool {
        selectMode && pickedCount > 0
    }
}








enum ByteText {



    static func human(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 MB" }
        let value = Double(bytes)
        if value >= 1_000_000_000 { return trim(String(format: "%.2f", value / 1_000_000_000)) + " GB" }
        if value >= 1_000_000 { return trim(String(format: "%.1f", value / 1_000_000)) + " MB" }
        if value >= 1_000 { return String(format: "%.0f", value / 1_000) + " KB" }
        return "\(bytes) B"
    }


    private static func trim(_ s: String) -> String {
        var out = s
        while out.contains("."), out.hasSuffix("0") { out.removeLast() }
        if out.hasSuffix(".") { out.removeLast() }
        return out
    }
}














struct DownloadPageSlices: Equatable {
    var ongoing: [DownloadItem]
    var failed: [DownloadItem]
    var finished: [DownloadItem]
    var shown: Int
    var total: Int

    var hasMore: Bool { shown < total }
    var hidden: Int { max(0, total - shown) }


    var allIDs: Set<UUID> { Set((ongoing + failed + finished).map(\.id)) }
}

enum DownloadListPaging {


    static let firstPage = 80



    static let pageStep = 24



    static let firstFrame = 8

    static let fillTarget = 80

    static let fillChunk = 4




    static func failedQuota(budget: Int, failedCount: Int) -> Int {
        guard budget > 0, failedCount > 0 else { return 0 }
        if budget < 20 { return min(failedCount, max(1, budget / 4)) }
        let share = max(budget / 4, min(20, budget))
        return min(failedCount, share)
    }


    static func nextFillLimit(_ current: Int, target: Int, chunk: Int = fillChunk) -> Int {
        guard target > 0, chunk > 0 else { return max(0, current) }
        return min(target, max(0, current) + chunk)
    }

    static func slices(ongoing: [DownloadItem],
                       failed: [DownloadItem],
                       finished: [DownloadItem],
                       limit: Int) -> DownloadPageSlices {
        let budget = max(0, limit)


        let o = ongoing

        let f: [DownloadItem]
        let d: [DownloadItem]
        let remaining = max(0, budget - o.count)
        if remaining > 0 {
            f = Array(failed.prefix(failedQuota(budget: remaining, failedCount: failed.count)))
            d = Array(finished.prefix(max(0, remaining - f.count)))
        } else {
            f = []
            d = []
        }

        return DownloadPageSlices(ongoing: o, failed: f, finished: d,
                                  shown: o.count + f.count + d.count,
                                  total: ongoing.count + failed.count + finished.count)
    }


    static func nextLimit(_ current: Int, total: Int) -> Int {
        min(max(0, total), max(0, current) + pageStep)
    }




    static func renderedIDs(ongoing: [DownloadItem],
                            failed: [DownloadItem],
                            finished: [DownloadItem],
                            limit: Int) -> Set<UUID> {
        slices(ongoing: ongoing, failed: failed, finished: finished, limit: limit).allIDs
    }
}




















enum DownloadRowSwipe: String, CaseIterable {

    case delete
    case edit


    static let trailingOrder: [DownloadRowSwipe] = [.delete, .edit]

    var title: String {
        switch self {
        case .delete: return "删除"
        case .edit: return "歌曲信息"
        }
    }

    var symbol: String {
        switch self {
        case .delete: return "trash"
        case .edit: return "pencil"
        }
    }



    var isDestructive: Bool { self == .delete }
}






enum DownloadFileIndex {


    static func build(names: [String]) -> [String: [String]] {
        var out: [String: [String]] = [:]
        out.reserveCapacity(names.count)
        for name in names {
            let base = (name as NSString).deletingPathExtension
            out[base, default: []].append(name)
        }
        return out
    }



    static func match(fileName: String, in index: [String: [String]]) -> String? {
        guard !fileName.isEmpty else { return nil }
        let base = (fileName as NSString).deletingPathExtension
        guard let candidates = index[base], !candidates.isEmpty else { return nil }
        if candidates.contains(fileName) { return fileName }
        return candidates.sorted().first
    }
}








struct DownloadCacheSignature: Equatable {
    var songID: String
    var status: DownloadStatus
    var localPath: String?
    var fileName: String

    init(songID: String, status: DownloadStatus, localPath: String?, fileName: String) {
        self.songID = songID
        self.status = status
        self.localPath = localPath
        self.fileName = fileName
    }

    init(_ item: DownloadItem) {
        self.init(songID: item.song.id,
                  status: item.status,
                  localPath: item.localPath,
                  fileName: item.fileName)
    }
}






struct DownloadRowFacts: Equatable {
    var filePath: String?
    var coverPath: String?
}


struct SearchHistoryItem: Identifiable, Codable, Hashable {
    let id: UUID
    let keyword: String
    let createdAt: Date

    init(id: UUID = UUID(), keyword: String, createdAt: Date = Date()) {
        self.id = id
        self.keyword = keyword
        self.createdAt = createdAt
    }
}
