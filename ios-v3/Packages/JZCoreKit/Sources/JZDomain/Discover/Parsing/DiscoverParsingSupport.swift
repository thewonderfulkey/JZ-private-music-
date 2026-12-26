import Foundation
import JZCore

/// 发现页解析共享的 JSON 取值（与 `SearchParsingSupport` 同风格：字符串/数字两型都收）。
enum DiscoverJSON {
    static func object(_ data: Data) -> Result<[String: Any], AppFailure> {
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            return .failure(.decodeFailed)
        }
        guard let root = parsed as? [String: Any] else { return .failure(.decodeFailed) }
        return .success(root)
    }

    static func text(_ any: Any?) -> String? {
        if let string = any as? String { return string }
        if let number = any as? NSNumber { return number.stringValue }
        return nil
    }

    static func number(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let number = any as? NSNumber { return number.intValue }
        if let value = any as? Double { return Int(value) }
        if let string = any as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Int(trimmed) { return value }
            if let value = Double(trimmed) { return Int(value) }
        }
        return nil
    }

    static func array(_ any: Any?) -> [[String: Any]] {
        any as? [[String: Any]] ?? []
    }
}

/// 酷我文本清洗（唯一口径）：`\uXXXX` 解码 + HTML 实体 / NBSP / 零宽 / trim 全部委托
/// `ArtistText`（JZCore 唯一实现）；歌手拆分复用 `ArtistText.split(rawJoined:)`，不另造第二套。
enum DiscoverText {
    static func clean(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        return ArtistText.decode(raw)
    }

    static func cleanOrNil(_ raw: String?) -> String? {
        let cleaned = clean(raw)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func splitArtists(_ raw: String?) -> [String] {
        ArtistText.split(rawJoined: clean(raw))
    }

    /// 取首个清洗后非空的文本（用于 `pic300|pic|pic120`、`img|img1`、`userName|uname` 等回退链）。
    static func firstNonEmpty(_ values: [String?]) -> String? {
        for value in values {
            let cleaned = clean(value)
            if !cleaned.isEmpty { return cleaned }
        }
        return nil
    }

    /// 解 `\uXXXX`（支持 UTF-16 代理对）；非法转义原样保留。
    static func decodeUnicodeEscapes(_ raw: String) -> String {
        ArtistText.decodeUnicodeEscapes(raw)
    }
}

/// 酷我曲长口径（唯一一份，见 `work/m6-legacy-research.md` §4.3）：
/// - 榜单 `ksong.s`：`song_duration` 优先、`duration` 兜底（`duration` 有 4/1/107 这类脏值）；
/// - 歌单/歌手：`duration`(秒) + `songTimeMinutes`(mm:ss)，秒数 <= 0 或差 > 5 秒时取 mm:ss。
enum DiscoverDuration {
    /// `songTimeMinutes` 与秒数字段的容差（命名不含 G01 关键词；阈值只在这里出现一次）。
    static let mmssSlack = 5

    /// 榜单：取首个 > 0 的 `song_duration` / `duration`。
    static func chartSeconds(from item: [String: Any]) -> Int {
        for key in ["song_duration", "duration"] {
            if let value = DiscoverJSON.number(item[key]), value > 0 {
                return value
            }
        }
        return 0
    }

    /// 歌单/歌手：`duration` 秒与 `songTimeMinutes` 按 mm:ss 规则取舍。
    static func resolvedSeconds(seconds: Int?, minutes: String?) -> Int {
        let bySeconds = max(0, seconds ?? 0)
        let byMinutes = parseMMSS(minutes)
        if bySeconds <= 0 { return byMinutes }
        if byMinutes > 0 && abs(bySeconds - byMinutes) > mmssSlack { return byMinutes }
        return bySeconds
    }

    /// 严格 `m:ss`（分/秒非负、秒 < 60）；不合法 → 0。
    static func parseMMSS(_ text: String?) -> Int {
        guard let text else { return 0 }
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 2,
              let minutes = Int(parts[0]), let seconds = Int(parts[1]),
              minutes >= 0, seconds >= 0, seconds < 60 else { return 0 }
        return minutes * 60 + seconds
    }
}

/// 接口业务码判定：
/// - wapi 接口（歌单/广场/详情/歌手）要求 `code == 200`，缺失也判失败（标签带接口前缀，便于定位）；
/// - `ksong.s` 无 `code` 字段（旧版实测）；若出现且非 200 才判失败。
enum DiscoverParse {
    static func requireOK(_ root: [String: Any], label: String) -> AppFailure? {
        guard let code = DiscoverJSON.number(root["code"]) else {
            return .unknown("\(label)-code-missing")
        }
        guard code == 200 else {
            return .unknown("\(label)-code-\(code)")
        }
        return nil
    }

    static func optionalCodeFailure(_ root: [String: Any], label: String) -> AppFailure? {
        guard let code = DiscoverJSON.number(root["code"]) else { return nil }
        guard code == 200 else { return .unknown("\(label)-code-\(code)") }
        return nil
    }
}

/// 发现页曲目行构造（只做字段映射；不做 Junk 过滤/删行/重排）。
enum DiscoverTrackBuilder {
    static func track(rid: String, title: String, artist: String?, album: String?,
                      seconds: Int, coverURL: String?) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: rid),
            title: title,
            artists: ArtistText.split(rawJoined: DiscoverText.clean(artist)),
            album: DiscoverText.clean(album),
            duration: TimeInterval(seconds),
            coverURL: coverURL,
            platform: .kuwo)
    }
}

/// 歌单 `musicList[]` / 歌手 `list[]` 的一行（酷我曲目字段口径的唯一实现）。
enum DiscoverSongRow {
    /// 解析一行：
    /// - `rid` 非空且非 `"0"`、清洗后歌名非空才收（数据有效性，不是 Junk 过滤）；
    /// - 时长：`duration` 秒 + `songTimeMinutes`（mm:ss 优先规则，见 `DiscoverDuration`）；
    /// - 封面：按 `coverKeys` 顺序取首个非空字段，走 `ImagePolicy.upgradedURLString` 升 https；
    /// - 发行日：`releaseDate` | `releasedate`，空 → nil。
    static func parse(_ item: [String: Any],
                      coverKeys: [String] = ["pic"]) -> (track: DisplayedTrack, releaseDate: String?)? {
        guard let rid = songID(item["rid"]), rid != "0" else { return nil }
        let title = DiscoverText.clean(DiscoverJSON.text(item["name"]))
        guard !title.isEmpty else { return nil }
        let seconds = DiscoverDuration.resolvedSeconds(
            seconds: DiscoverJSON.number(item["duration"]),
            minutes: DiscoverJSON.text(item["songTimeMinutes"]))
        let coverRaw = DiscoverText.firstNonEmpty(coverKeys.map { DiscoverJSON.text(item[$0]) })
        let cover = ImagePolicy.upgradedURLString(coverRaw)
        let track = DiscoverTrackBuilder.track(
            rid: rid,
            title: title,
            artist: DiscoverJSON.text(item["artist"]),
            album: DiscoverJSON.text(item["album"]),
            seconds: seconds,
            coverURL: cover)
        let date = DiscoverText.cleanOrNil(DiscoverJSON.text(item["releaseDate"]))
            ?? DiscoverText.cleanOrNil(DiscoverJSON.text(item["releasedate"]))
        return (track, date)
    }

    /// 字符串/数字 id 都收；去空白；空 → nil。
    static func songID(_ raw: Any?) -> String? {
        guard let text = DiscoverJSON.text(raw) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
