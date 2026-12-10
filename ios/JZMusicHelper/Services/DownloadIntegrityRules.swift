import Foundation















enum DownloadIntegrityRules {






    static let durationToleranceSec: Double = 1.5


    struct Facts: Equatable {

        let container: String

        let durationSec: Double?
        let bytes: Int64

        init(container: String, durationSec: Double?, bytes: Int64) {
            self.container = container
            self.durationSec = durationSec
            self.bytes = bytes
        }
    }

    enum Verdict: Equatable {

        case ok(Double)

        case reject(String)
    }


    static func isKnownContainer(_ c: String) -> Bool {
        ["mp3", "m4a", "flac", "wav", "ogg", "aac", "aif", "aiff", "caf"]
            .contains(c.lowercased())
    }








    static func check(facts: Facts,
                      displayedTitle: String, displayedSinger: String,
                      displayedDurationSec: Int,
                      matchedName: String?, matchedSinger: String?,
                      expectedBytes: Int64,
                      isLossless: Bool = false) -> Verdict {

        guard isKnownContainer(facts.container) else {
            return .reject("文件头认不出音频容器（\(facts.container)），已删除")
        }

        guard let fileSec = facts.durationSec, fileSec > 1 else {
            return .reject("文件里读不出可信长度，无法确认是不是这首，已删除")
        }

        if expectedBytes > 0,
           !DownloadGuard.isComplete(actual: facts.bytes, expected: expectedBytes) {
            return .reject("文件不完整（\(DownloadGuard.sizeText(facts.bytes)) / "
                           + "预期 \(DownloadGuard.sizeText(expectedBytes))），已删除")
        }


        if isLossless, displayedDurationSec >= 120, facts.bytes < 10_000_000 {
            return .reject("无损文件只有 \(facts.bytes / 1_048_576)MB"
                           + "（\(displayedDurationSec)s 的歌应 ≥10MB），不完整")
        }

        if displayedDurationSec > 0 {
            let diff = abs(fileSec - Double(displayedDurationSec))
            guard diff <= durationToleranceSec else {
                return .reject("文件只有 \(timeText(fileSec))、曲目 "
                               + "\(timeText(Double(displayedDurationSec)))"
                               + "（差 \(Int(diff.rounded())) 秒）—— 不是这首歌，已删除")
            }
        }

        if let name = matchedName, !name.isEmpty {
            let displayed = Song.make(platform: .netease, platformID: "displayed",
                                      name: displayedTitle, singer: displayedSinger,
                                      album: "", duration: Double(displayedDurationSec),
                                      picURL: nil)
            let candidate = Song.make(platform: .netease, platformID: "source:\(name)",
                                      name: name, singer: matchedSinger ?? displayedSinger,
                                      album: "", duration: fileSec, picURL: nil)
            guard NameMatch.sameRecording(src: displayed, cand: candidate) else {
                return .reject("这条源其实是《\(name)》，不是《\(displayedTitle)》，已删除")
            }
        }
        return .ok(fileSec)
    }


    static func timeText(_ sec: Double) -> String {
        let t = max(0, Int(sec.rounded()))
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}











enum DownloadRejections {

    private static let key = "download_rejected_sources_v1"
    private static let ttl: TimeInterval = 7 * 24 * 3600
    private static let limit = 200

    private struct Entry: Codable {
        let fp: String
        let reason: String
        let at: Date
    }








    static func fingerprint(songID: String, url: String, totalBytes: Int64) -> String {
        let host = URL(string: url)?.host?.lowercased() ?? "-"
        return "\(songID)|\(host)|\(totalBytes)"
    }

    static func fingerprint(_ src: StreamSource, song: Song) -> String {
        fingerprint(songID: song.id, url: src.url, totalBytes: src.totalBytes)
    }

    static func isRejected(songID: String, url: String, totalBytes: Int64) -> Bool {
        isRejected(fingerprint: fingerprint(songID: songID, url: url, totalBytes: totalBytes))
    }

    static func isRejected(_ src: StreamSource, song: Song) -> Bool {
        isRejected(fingerprint: Self.fingerprint(src, song: song))
    }

    static func isRejected(fingerprint fp: String) -> Bool {
        let now = Date()
        return load().contains { $0.fp == fp && now.timeIntervalSince($0.at) < ttl }
    }

    static func reject(_ src: StreamSource, song: Song, reason: String) {
        reject(fingerprint: Self.fingerprint(src, song: song), reason: reason)
    }

    static func reject(songID: String, url: String, totalBytes: Int64, reason: String) {
        reject(fingerprint: fingerprint(songID: songID, url: url, totalBytes: totalBytes),
               reason: reason)
    }

    static func reject(fingerprint fp: String, reason: String) {
        var all = load().filter { Date().timeIntervalSince($0.at) < ttl }
        all.removeAll { $0.fp == fp }
        all.append(Entry(fp: fp, reason: reason, at: Date()))
        if all.count > limit { all = Array(all.suffix(limit)) }
        save(all)
    }


    static func reasons() -> [String] { load().map(\.reason) }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    private static func load() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let rows = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return rows
    }

    private static func save(_ rows: [Entry]) {
        guard let data = try? JSONEncoder().encode(rows) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}









enum DownloadHeadProbe {

    struct Verdict {
        let ok: Bool
        let reason: String
        let durationSec: Double?
    }


    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.timeoutInterval = NetTimeouts.standard
        r.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        r.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
        r.setValue("bytes=0-262143", forHTTPHeaderField: "Range")
        return r
    }


    static func check(_ src: StreamSource, song: Song) async -> Verdict? {
        guard let url = URL(string: src.url) else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: request(url)) else {
            return nil
        }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return nil
        }



        guard http.statusCode == 206 else { return nil }
        guard data.count >= 256 else { return nil }
        let head = data.prefix(262_144)
        let container = StreamVerifier.sniffHead([UInt8](head.prefix(16)))
        guard let fileSec = MediaIndexRules.duration(head: Data(head), container: container,
                                                     totalBytes: src.totalBytes) else {
            return nil
        }
        guard song.duration > 1 else { return Verdict(ok: true, reason: "", durationSec: fileSec) }
        let diff = abs(fileSec - song.duration)
        guard diff <= DownloadIntegrityRules.durationToleranceSec else {
            return Verdict(ok: false,
                           reason: "文件头只有 \(DownloadIntegrityRules.timeText(fileSec))、曲目 "
                             + "\(DownloadIntegrityRules.timeText(song.duration))"
                             + "（差 \(Int(diff.rounded())) 秒）—— 不是这首歌，没下载",
                           durationSec: fileSec)
        }
        return Verdict(ok: true, reason: "", durationSec: fileSec)
    }
}
