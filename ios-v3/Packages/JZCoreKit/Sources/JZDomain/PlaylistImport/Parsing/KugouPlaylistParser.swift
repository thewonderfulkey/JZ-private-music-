import Foundation
import JZCore

/// 酷狗歌单元信息（`special/info`；可选，失败不致命）。
public struct KugouPlaylistInfo: Equatable, Sendable {
    public let name: String
    public let creator: String
    public let coverURL: String?

    public init(name: String, creator: String, coverURL: String?) {
        self.name = name
        self.creator = creator
        self.coverURL = coverURL
    }
}

/// 酷狗曲目页（`special/song`，1-based，每页 100；`receivedCount` 为接口原始条数，用于判结束页）。
public struct KugouSongsPage: Equatable, Sendable {
    public let songs: [Track]
    public let total: Int?
    public let receivedCount: Int

    public init(songs: [Track], total: Int?, receivedCount: Int) {
        self.songs = songs
        self.total = total
        self.receivedCount = receivedCount
    }
}

/// 酷狗 gcid H5 页内联 state 抠出的关键信息（只此一处读 HTML）。
public struct KugouGcidInfo: Equatable, Sendable {
    /// 数字 `specialid`；新导入用它归一 `sourceID`（同歌单 gcid/数字链接互相替换）。
    public let specialID: String
    public let name: String?
    public let coverURL: String?

    public init(specialID: String, name: String?, coverURL: String?) {
        self.specialID = specialID
        self.name = name
        self.coverURL = coverURL
    }
}

/// 酷狗歌单解析（纯函数）：
/// - numeric：`special/info` + `special/song`（`hash`/`filename`/`duration`/`union_cover`）；
/// - gcid：H5 内联 state 的 `"specialid"`/`"name"`/`"cover"`（name/cover 可能是 `\uXXXX`/`\/` 转义）；
/// - `filename` 按第一个 `" - "` 切歌手/歌名；`album` 旧版为空；`hash` 去重只留第一次。
public enum KugouPlaylistParser {
    // MARK: 元信息

    public static func parseInfo(_ data: Data) -> Result<KugouPlaylistInfo, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.decodeFailed)
            }
            let name = DiscoverText.clean(DiscoverJSON.text(payload["specialname"]))
            guard !name.isEmpty else { return .failure(.decodeFailed) }
            let creator = DiscoverText.clean(DiscoverJSON.text(payload["nickname"]))
            let rawCover = DiscoverJSON.text(payload["imgurl"]) ?? DiscoverJSON.text(payload["cover"])
            return .success(KugouPlaylistInfo(
                name: name,
                creator: creator,
                coverURL: ImportRules.kugouCoverURL(rawCover)))
        }
    }

    // MARK: 曲目页

    public static func parseSongs(_ data: Data, specialID: String) -> Result<KugouSongsPage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let status = DiscoverJSON.number(root["status"]), status != 1 {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.decodeFailed)
            }
            let rawItems = DiscoverJSON.array(payload["info"])
            var tracks: [Track] = []
            tracks.reserveCapacity(rawItems.count)
            for item in rawItems {
                guard let hash = DiscoverJSON.text(item["hash"])?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !hash.isEmpty else { continue }
                // 先按原始 filename 切（保留开头的 " - " 情形），再分别清洗转义/HTML 实体。
                let split = ImportRules.splitKugouFilename(DiscoverJSON.text(item["filename"]) ?? "")
                let title = DiscoverText.clean(split.title)
                guard !title.isEmpty else { continue }
                let artist = DiscoverText.clean(split.artist)
                let duration = TimeInterval(DiscoverJSON.number(item["duration"]) ?? 0)
                let trans = item["trans_param"] as? [String: Any]
                let cover = ImportRules.kugouCoverURL(DiscoverJSON.text(trans?["union_cover"]))
                tracks.append(ImportRules.makeTrack(
                    platform: .kugou,
                    platformID: hash,
                    title: title,
                    artists: ArtistText.split(rawJoined: artist),
                    album: "",
                    duration: duration,
                    coverURL: cover))
            }
            let deduped = ImportRules.dedupeTracks(tracks)
            return .success(KugouSongsPage(
                songs: deduped,
                total: DiscoverJSON.number(payload["total"]),
                receivedCount: rawItems.count))
        }
    }

    // MARK: gcid H5

    public static func parseGcid(_ html: String) -> KugouGcidInfo? {
        guard let rawID = firstGroup(specialIDRegex, in: html),
              rawID.contains(where: { $0 != "0" }) else { return nil }
        let rawName = firstGroup(nameRegex, in: html)
        let rawCover = firstGroup(coverRegex, in: html)
        let name = rawName.map { DiscoverText.clean(unescapeInline($0)) }
        let cover = rawCover.flatMap { raw -> String? in
            ImportRules.kugouCoverURL(DiscoverText.clean(unescapeInline(raw)))
        }
        return KugouGcidInfo(specialID: rawID,
                             name: (name?.isEmpty ?? true) ? nil : name,
                             coverURL: cover)
    }

    // MARK: 内部

    // 静态字面量正则：编译期固定 pattern；不用 `try?`（G03），构造失败只能算代码错误。
    private static let specialIDRegex = try! NSRegularExpression(
        pattern: "\"specialid\"\\s*:\\s*\"?(\\d+)\"?")
    private static let nameRegex = try! NSRegularExpression(
        pattern: "\"name\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
    private static let coverRegex = try! NSRegularExpression(
        pattern: "\"cover\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")

    private static func unescapeInline(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\\/", with: "/")
    }

    private static func firstGroup(_ regex: NSRegularExpression, in text: String) -> String? {
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }
}
