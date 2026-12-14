import Foundation
import JZCore
import JZDomain

/// 歌词六源的全部外部接口面（地址/参数/请求头只在这里出现一次）。
public enum LyricsEndpoints {
    static let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    static let kugouUserAgent = "Android14-1070-11070-201-0-Lyric-wifi"

    public static func kuwo(_ track: TrackID) -> URL? {
        let digits = track.raw.filter { $0.isNumber }
        guard !digits.isEmpty else { return nil }
        return url("https://www.kuwo.cn/openapi/v1/www/lyric/getlyric", [
            URLQueryItem(name: "musicId", value: digits),
            URLQueryItem(name: "httpsStatus", value: "1"),
        ])
    }

    public static func netease(_ track: TrackID) -> URL? {
        guard Int(track.raw) != nil else { return nil }
        return url("https://music.163.com/api/song/lyric", [
            URLQueryItem(name: "id", value: track.raw),
            URLQueryItem(name: "lv", value: "-1"),
            URLQueryItem(name: "kv", value: "-1"),
            URLQueryItem(name: "tv", value: "-1"),
            URLQueryItem(name: "yv", value: "-1"),
        ])
    }

    public static func qq(_ track: TrackID) -> URL? {
        guard !track.raw.isEmpty else { return nil }
        return url("https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg", [
            URLQueryItem(name: "songmid", value: track.raw),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "nobase64", value: "1"),
        ])
    }

    public static func lrclibGet(_ track: DisplayedTrack) -> URL? {
        url("https://lrclib.net/api/get", [
            URLQueryItem(name: "artist_name", value: track.artistLine),
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))),
        ])
    }

    public static func lrclibSearch(_ track: DisplayedTrack) -> URL? {
        url("https://lrclib.net/api/search", [
            URLQueryItem(name: "q", value: "\(track.title) \(track.artistLine)"),
        ])
    }

    public static func kugouV1Search(_ track: DisplayedTrack, mid: String,
                                     clientTime: Int) -> URL? {
        let query = KugouSignature.query(
            params: [
                ("duration", String(Int((track.duration * 1000).rounded()))),
                ("hash", track.id.raw),
                ("keyword", "\(track.title) - \(track.artistLine)"),
                ("lrctxt", "1"),
                ("man", "no"),
            ],
            module: "Lyric", mid: mid, clientTime: clientTime
        )
        return URL(string: "https://lyrics.kugou.com/v1/search?" + query)
    }

    public static func kugouV1Download(_ candidate: KugouLyricsCandidate, mid: String,
                                       clientTime: Int) -> URL? {
        let query = KugouSignature.query(
            params: [
                ("accesskey", candidate.accessKey),
                ("charset", "utf8"),
                ("client", "mobi"),
                ("fmt", "krc"),
                ("id", candidate.id),
                ("ver", "1"),
            ],
            module: "Lyric", mid: mid, clientTime: clientTime
        )
        return URL(string: "https://lyrics.kugou.com/download?" + query)
    }

    public static func kugouKrcsSearch(_ track: DisplayedTrack) -> URL? {
        url("https://krcs.kugou.com/search", [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "man", value: "yes"),
            URLQueryItem(name: "client", value: "mobi"),
            URLQueryItem(name: "keyword", value: "\(track.title) - \(track.artistLine)"),
            URLQueryItem(name: "duration", value: String(Int((track.duration * 1000).rounded()))),
            URLQueryItem(name: "hash", value: track.id.raw),
        ])
    }

    public static func kugouKrcsDownload(_ candidate: KugouLyricsCandidate) -> URL? {
        url("https://krcs.kugou.com/download", [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "client", value: "mobi"),
            URLQueryItem(name: "id", value: candidate.id),
            URLQueryItem(name: "accesskey", value: candidate.accessKey),
            URLQueryItem(name: "fmt", value: "krc"),
            URLQueryItem(name: "charset", value: "utf8"),
        ])
    }

    public static func headers(for platform: MusicPlatform) -> [String: String] {
        switch platform {
        case .kuwo:
            return ["Referer": "https://www.kuwo.cn/", "User-Agent": mobileUserAgent]
        case .netease:
            return ["Referer": "https://music.163.com/", "User-Agent": mobileUserAgent]
        case .qq:
            return ["Referer": "https://y.qq.com/", "User-Agent": mobileUserAgent]
        case .kugou:
            return ["User-Agent": kugouUserAgent]
        case .local:
            return [:]
        }
    }

    public static func lrclibHeaders() -> [String: String] {
        ["User-Agent": "JZMusicHelper/v3 (lyrics)"]
    }

    static func kugouMid(clientTime: Int) -> String {
        Digest.md5Hex(String(clientTime))
    }

    private static func url(_ base: String, _ items: [URLQueryItem]) -> URL? {
        guard var components = URLComponents(string: base) else { return nil }
        components.queryItems = items
        return components.url
    }
}
