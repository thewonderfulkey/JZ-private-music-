import Foundation


enum MusicPlatform: String, Codable, CaseIterable, Identifiable, Hashable {
    case kuwo = "kuwo"
    case qq = "qq"
    case netease = "netease"
    case kugou = "kugou"

    case local = "local"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .kuwo: return "酷我音乐"
        case .qq: return "QQ音乐"
        case .netease: return "网易云音乐"
        case .kugou: return "酷狗音乐"
        case .local: return "本地文件"
        }
    }

    var shortName: String {
        switch self {
        case .kuwo: return "酷我"
        case .qq: return "QQ"
        case .netease: return "网易"
        case .kugou: return "酷狗"
        case .local: return "本地"
        }
    }
}


enum QualityLevel: String, Codable, CaseIterable, Identifiable, Hashable {
    case standard = "128k"
    case high = "320k"
    case lossless = "lossless"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: return "标准 128k"
        case .high: return "高品 320k"
        case .lossless: return "无损 FLAC"
        }
    }






    var nominalKbps: Int64 {
        switch self {
        case .standard: return 128
        case .high: return 320
        case .lossless: return 0
        }
    }


    func labeled(kbps: Int64) -> String {
        guard kbps > 0 else { return displayName }
        let nominal = nominalKbps
        if nominal == 0 {

            return kbps >= 601 ? displayName : "\(displayName)（实测 \(kbps)k，不够无损）"
        }
        if abs(kbps - nominal) <= 24 { return displayName }
        return "\(displayName)（实测 \(kbps)k）"
    }
}








enum TextClean {

    static func text(_ raw: String) -> String {
        guard !raw.isEmpty else { return raw }
        var s = raw.contains("\\u") ? decodeEscapes(raw) : raw
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"),
            ("&lt;", "<"), ("&gt;", ">"),
            ("\u{00A0}", " "), ("\u{200B}", ""), ("\u{FEFF}", ""),
        ]
        for (from, to) in entities {
            if s.contains(from) { s = s.replacingOccurrences(of: from, with: to) }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }



    static func decodeEscapes(_ raw: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "\\\\u([0-9a-fA-F]{4})") else { return raw }
        let ns = raw as NSString
        let matches = re.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return raw }
        var out = ""
        var cursor = 0
        for m in matches where m.numberOfRanges == 2 {
            let start = m.range.location
            if start > cursor {
                out += ns.substring(with: NSRange(location: cursor, length: start - cursor))
            }
            let hex = ns.substring(with: m.range(at: 1))
            if let code = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(code) {
                out.unicodeScalars.append(scalar)
            } else {
                out += ns.substring(with: m.range)
            }
            cursor = start + m.range.length
        }
        if cursor < ns.length {
            out += ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
        }
        return out
    }
}












enum OriginalMark: Int, Codable, Hashable, Sendable {
    case unknown = 0
    case original = 1
    case cover = 2

    case variant = 4
}






enum OriginalForm: String, Codable, Hashable, Sendable {

    case unknown

    case studio

    case live

    case clip
}


struct OriginalInfo: Codable, Hashable, Sendable {

    var source: String
    var mark: OriginalMark

    var artist: String

    var title: String

    var platformID: String

    var form: OriginalForm = .unknown


    var primary: Bool = true

    init(source: String, mark: OriginalMark,
         artist: String = "", title: String = "", platformID: String = "",
         form: OriginalForm = .unknown, primary: Bool = true) {
        self.source = source
        self.mark = mark
        self.artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.platformID = platformID
        self.form = form
        self.primary = primary
    }



    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        mark = try c.decodeIfPresent(OriginalMark.self, forKey: .mark) ?? .unknown
        artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        platformID = try c.decodeIfPresent(String.self, forKey: .platformID) ?? ""
        form = try c.decodeIfPresent(OriginalForm.self, forKey: .form) ?? .unknown
        primary = try c.decodeIfPresent(Bool.self, forKey: .primary) ?? true
    }


    var hasOriginalTarget: Bool { !artist.isEmpty || !platformID.isEmpty }
}




struct Song: Identifiable, Codable, Hashable, Sendable {
    let platform: MusicPlatform
    let platformID: String
    let name: String
    let singer: String
    let album: String
    let duration: TimeInterval
    let picURL: String?






    let meta: MetaProvenance?

    let original: OriginalInfo?

    var id: String { "\(platform.rawValue)_\(platformID)" }


    init(platform: MusicPlatform, platformID: String, name: String, singer: String,
         album: String, duration: TimeInterval, picURL: String?,
         meta: MetaProvenance? = nil,
         original: OriginalInfo? = nil) {
        self.platform = platform
        self.platformID = platformID
        self.name = name
        self.singer = singer
        self.album = album
        self.duration = duration
        self.picURL = picURL
        self.meta = meta
        self.original = original
    }



    func with(name: String? = nil, singer: String? = nil, album: String? = nil,
              picURL: String?? = nil, meta: MetaProvenance? = nil,
              original: OriginalInfo? = nil) -> Song {
        Song(platform: platform,
             platformID: platformID,
             name: name ?? self.name,
             singer: singer ?? self.singer,
             album: album ?? self.album,
             duration: duration,
             picURL: picURL ?? self.picURL,
             meta: meta ?? self.meta,
             original: original ?? self.original)
    }


    var coverRevision: Int { meta?.coverRevision ?? 0 }


    var metaSource: MetaSource { meta?.source ?? .unmatched }

    var metaSourceLabel: String { meta?.source.label ?? MetaSource.unmatched.label }



    static func == (lhs: Song, rhs: Song) -> Bool {
        lhs.platform == rhs.platform && lhs.platformID == rhs.platformID
            && lhs.name == rhs.name && lhs.singer == rhs.singer
            && lhs.album == rhs.album && lhs.duration == rhs.duration
            && lhs.picURL == rhs.picURL
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(platform.rawValue)
        hasher.combine(platformID)
        hasher.combine(name)
        hasher.combine(singer)
        hasher.combine(album)
    }


    var durationSec: Int { Int(duration.rounded()) }


    var searchKeyword: String {
        let kw = "\(name) \(singer)".trimmingCharacters(in: .whitespacesAndNewlines)
        return kw.isEmpty ? name : kw
    }


    var searchKeywordCompact: String {
        (name + singer).trimmingCharacters(in: .whitespacesAndNewlines)
    }


    var durationText: String {
        guard duration > 0 else { return "--:--" }
        let m = Int(duration) / 60
        let s = Int(duration) % 60
        return String(format: "%02d:%02d", m, s)
    }







    static func make(platform: MusicPlatform, platformID: String, name: String,
                     singer: String, album: String, duration: TimeInterval,
                     picURL: String?, meta: MetaProvenance? = nil,
                     original: OriginalInfo? = nil) -> Song {
        Song(platform: platform,
             platformID: platformID,
             name: TextClean.text(name),
             singer: TextClean.text(singer),
             album: TextClean.text(album),
             duration: duration,
             picURL: picURL,
             meta: meta,
             original: original)
    }
}









struct FavoriteFingerprint: Codable, Equatable {
    let bytes: Int64
    let durationSec: Int
    let kbps: Int64
    let capturedAt: Date
}

enum FavoriteIdentity {





    static let minContentBytes: Int64 = 300_000





    static func isSameFile(_ a: FavoriteFingerprint, _ b: FavoriteFingerprint) -> Bool {
        guard a.bytes >= minContentBytes, b.bytes >= minContentBytes else { return false }
        guard a.bytes == b.bytes else { return false }
        return abs(a.durationSec - b.durationSec) <= 1
    }


    static func isUsable(bytes: Int64, durationSec: Int) -> Bool {
        guard bytes >= minContentBytes else { return false }

        let placeholderWindow: ClosedRange<Int64> = 150_000...210_000
        if placeholderWindow.contains(bytes) { return false }
        return durationSec > 0
    }
}
