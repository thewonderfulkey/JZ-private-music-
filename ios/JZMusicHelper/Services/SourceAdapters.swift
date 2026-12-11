import Foundation







enum UrlNormalizer {
    static func upgraded(_ raw: String) -> String {
        guard raw.lowercased().hasPrefix("http://") else { return raw }
        return "https://" + raw.dropFirst("http://".count)
    }
}







enum StreamVerifier {

    struct AudioFacts {

        let container: String

        let totalBytes: Int64


        var rangeOK: Bool = false
    }












    static func inspect(_ urlString: String, timeout: TimeInterval = NetTimeouts.sniff) async -> AudioFacts? {
        guard let url = URL(string: urlString) else { return nil }
        let referer = referer(forHost: url.host)

        var get = URLRequest(url: url)
        get.timeoutInterval = timeout
        get.cachePolicy = .reloadIgnoringLocalCacheData
        get.setValue("bytes=0-4095", forHTTPHeaderField: "Range")
        get.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        get.setValue(referer, forHTTPHeaderField: "Referer")


        if let peeked = (await withTimeoutOrNil(timeout + 1, { await peek(get) }) ?? nil),
           let facts = facts(from: peeked.0, head: peeked.1),
           facts.container != "unknown" || facts.totalBytes > 0 {
            return facts
        }

        try? await Task.sleep(nanoseconds: 200_000_000)
        if let peeked = (await withTimeoutOrNil(timeout + 1, { await peek(get) }) ?? nil),
           let facts = facts(from: peeked.0, head: peeked.1),
           facts.container != "unknown" || facts.totalBytes > 0 {
            return facts
        }


        var head = URLRequest(url: url)
        head.httpMethod = "HEAD"
        head.timeoutInterval = NetTimeouts.probe
        head.cachePolicy = .reloadIgnoringLocalCacheData
        head.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        head.setValue(referer, forHTTPHeaderField: "Referer")
        if let (_, response) = try? await URLSession.shared.data(for: head),
           let resp = response as? HTTPURLResponse,
           let facts = facts(from: resp, head: Data()), facts.totalBytes > 0 {
            return facts
        }
        return nil
    }


    static func referer(forHost host: String?) -> String {
        let h = (host ?? "").lowercased()
        if h.contains("126.net") || h.contains("163.com") { return "https://music.163.com/" }
        if h.contains("kuwo") { return "https://www.kuwo.cn/" }
        if h.contains("kugou") { return "https://m.kugou.com/" }
        if h.contains("qq.com") || h.contains("gtimg") || h.contains("stream.qqmusic") { return "https://y.qq.com/" }
        return "https://music.qq.com/"
    }


    private static func peek(_ request: URLRequest) async -> (HTTPURLResponse, Data)? {
        let delegate = PeekDelegate()
        let result = await delegate.run(request)
        delegate.cleanup()
        return result
    }


    static func facts(from http: HTTPURLResponse, head: Data) -> AudioFacts? {
        let code = http.statusCode
        guard (200..<300).contains(code) || code == 206 else { return nil }
        var total: Int64 = 0
        let contentRange = http.value(forHTTPHeaderField: "Content-Range") ?? ""
        if let slash = contentRange.lastIndex(of: "/") {
            total = Int64(contentRange[contentRange.index(after: slash)...]) ?? 0
        }
        if total == 0, let len = http.value(forHTTPHeaderField: "Content-Length") {
            total = Int64(len) ?? 0
        }
        let container = sniffHead([UInt8](head.prefix(16)))
        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()

        let looksAudio = contentType.hasPrefix("audio/")
            || contentType.contains("octet-stream")
            || container != "unknown"
            || (total > 0 && code == 206)
        guard looksAudio else { return nil }
        return AudioFacts(container: container, totalBytes: total,
                          rangeOK: code == 206 || !contentRange.isEmpty)
    }
    static func isAudio(_ urlString: String, timeout: TimeInterval = NetTimeouts.standard) async -> Bool {
        await inspect(urlString, timeout: timeout) != nil
    }








    static func sniffHead(_ b: [UInt8]) -> String {
        guard !b.isEmpty else { return "unknown" }
        func at(_ i: Int) -> UInt8 { i < b.count ? b[i] : 0 }
        func has(_ s: String, from: Int = 0) -> Bool {
            let bytes = Array(s.utf8)
            guard b.count >= from + bytes.count else { return false }
            for (k, v) in bytes.enumerated() where at(from + k) != v { return false }
            return true
        }



        if has("fLaC") { return "flac" }
        if has("OggS") { return "ogg" }
        if has("RIFF") { return "wav" }
        if b.count >= 8, has("ftyp", from: 4) { return "m4a" }
        for offset in 1..<b.count {
            if has("fLaC", from: offset) { return "flac" }
            if has("OggS", from: offset) { return "ogg" }
            if has("RIFF", from: offset) { return "wav" }
            if has("ftyp", from: offset) { return "m4a" }
        }


        if b.count >= 3, has("ID3") { return "mp3" }
        if b.count >= 2, at(0) == 0xFF, [0xFB, 0xF3, 0xF2, 0xFA].contains(at(1)) { return "mp3" }
        return "unknown"
    }
}







private final class PeekDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {

    private let lock = NSLock()
    private var head = Data()
    private var http: HTTPURLResponse?
    private var task: URLSessionDataTask?
    private var continuation: CheckedContinuation<(HTTPURLResponse, Data)?, Never>?
    private var finished = false

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = NetTimeouts.media
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    func run(_ request: URLRequest) async -> (HTTPURLResponse, Data)? {
        await withCheckedContinuation { continuation in
            let task = session.dataTask(with: request)
            lock.lock()
            self.continuation = continuation
            self.task = task
            lock.unlock()
            task.resume()
        }
    }


    func cleanup() {
        lock.lock()
        finished = true
        let task = self.task
        continuation = nil
        lock.unlock()
        task?.cancel()
        session.invalidateAndCancel()
    }

    private func complete() {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let cont = continuation
        continuation = nil
        let result: (HTTPURLResponse, Data)? = http.map { ($0, head) }
        let task = self.task
        lock.unlock()
        task?.cancel()
        cont?.resume(returning: result)
    }



    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        http = response as? HTTPURLResponse
        lock.unlock()
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        head.append(data)
        let enough = head.count >= 16
        lock.unlock()
        if enough { complete() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        if http == nil { http = task.response as? HTTPURLResponse }
        lock.unlock()
        complete()
    }
}



enum QualityFacts {








    static let losslessFloorKbps: Int64 = 601

    static let highBandKbps: ClosedRange<Int64> = 256...600
    static let standardBandKbps: ClosedRange<Int64> = 48...255


    static func of(_ facts: StreamVerifier.AudioFacts, durationSec: Int) -> (QualityLevel, String) {
        let ext = extOf(facts.container)
        if facts.container == "flac" || facts.container == "wav" { return (.lossless, ext) }
        let kb = kbps(facts.totalBytes, durationSec)


        return (quality(container: facts.container, kbps: kb), ext)
    }

    static func extOf(_ container: String) -> String {
        switch container {
        case "flac": return "flac"
        case "wav": return "wav"
        case "m4a": return "m4a"
        case "ogg": return "ogg"
        default: return "mp3"
        }
    }

    static func kbps(_ totalBytes: Int64, _ durationSec: Int) -> Int64 {
        guard durationSec > 0, totalBytes > 0 else { return 0 }
        return totalBytes * 8 / Int64(durationSec) / 1000
    }


    static func quality(container: String, kbps kb: Int64) -> QualityLevel {
        if container == "flac" || container == "wav" { return .lossless }
        if kb >= losslessFloorKbps { return .lossless }
        return highBandKbps.contains(kb) ? .high : .standard
    }






    static func matches(_ want: QualityLevel, container: String, kbps kb: Int64) -> Bool {
        let isLosslessContainer = container == "flac" || container == "wav"
        switch want {
        case .lossless:
            return isLosslessContainer || kb >= losslessFloorKbps
        case .high:
            return !isLosslessContainer && highBandKbps.contains(kb)
        case .standard:
            return !isLosslessContainer && standardBandKbps.contains(kb)
        }
    }
}


protocol StreamSourceAdapter: Sendable {
    var name: String { get }
    var platform: MusicPlatform { get }
    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource
}

extension QualityLevel {

    var levelName: String {
        switch self {
        case .standard: return "standard"
        case .high: return "exhigh"
        case .lossless: return "lossless"
        }
    }
}



struct CyapiQQAdapter: StreamSourceAdapter {
    let name = "cyapi QQ"
    let platform: MusicPlatform = .qq

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let url = "https://cyapi.top/API/qq_music.php"
            + "?apikey=1ffdf5733f5d538760e63d7e46ba17438d9f7b9dfc18c51be1109386fd74c3a1"
            + "&type=json&mid=\(song.platformID)"
        let json = try await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://y.qq.com/"], timeout: 12)
        guard let raw = json["url"] as? String, !raw.isEmpty else {
            throw APIError.parse("cyapi 未返回 URL")
        }

        guard !StreamEncryptionRules.isEncrypted(raw) else {
            throw APIError.parse("cyapi 回的是 QQ 加密包（.mgg）")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "VIP 全量 \(fmt)（实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}




















struct LuoyueQQAdapter: StreamSourceAdapter {
    let name = "落月 QQ"
    let platform: MusicPlatform = .qq




    static func vkeysQuality(_ q: QualityLevel) -> Int {
        switch q {
        case .standard: return 6
        case .high: return 8
        case .lossless: return 10
        }
    }



    static func isEncryptedQQ(_ url: String) -> Bool { StreamEncryptionRules.isEncrypted(url) }









    static func parseV3(_ json: [String: Any]) throws -> String {
        let code = (json["code"] as? Int) ?? Int((json["code"] as? String) ?? "") ?? -1
        guard code == 0 else {
            let msg = (json["message"] as? String) ?? ""
            throw APIError.parse("落月 v3 code=\(code) \(msg)")
        }
        let data = json["data"] as? [String: Any] ?? [:]
        guard let raw = data["url"] as? String, !raw.isEmpty else {
            let msg = (data["message"] as? String) ?? "空"
            throw APIError.parse("落月 v3 无 url（\(msg)）")
        }
        return raw
    }


    static func fetchLink(song: Song, quality: QualityLevel) async throws -> [String: Any] {
        let url = "https://api.vkeys.cn/music/tencent/song/link"
            + "?mid=\(song.platformID)&quality=\(Self.vkeysQuality(quality))"
        return try await APIClient.shared.getJSON(
            url, headers: ["Accept": "application/json"], timeout: 10)
    }






    static func shouldRetryOnce(code: Int) -> Bool { code == 110001 }

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        var json = try await Self.fetchLink(song: song, quality: quality)
        var code = (json["code"] as? Int) ?? -1

        if Self.shouldRetryOnce(code: code) {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if let again = try? await Self.fetchLink(song: song, quality: quality) {
                let c2 = (again["code"] as? Int) ?? -1
                if c2 == 0 { json = again; code = 0 }
            }
        }
        if code != 0 {

            let msg = (json["message"] as? String) ?? ""
            if let cool = BackendHealthRules.cooldownSeconds(apiCode: code, message: msg,
                                                              httpStatus: nil) {
                BackendHealth.shared.block(name, seconds: cool)
            }
            throw APIError.parse("落月 v3 code=\(code) \(msg)")
        }
        let raw = try Self.parseV3(json)
        BackendHealth.shared.clear(name)
        guard !Self.isEncryptedQQ(raw) else {
            throw APIError.parse("落月 回的是 QQ 加密包（.mgg）")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }

        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "聚合直链（实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }





    static func parse(_ json: [String: Any]) throws -> String {
        let code = (json["code"] as? Int) ?? Int((json["code"] as? String) ?? "") ?? -1
        guard code == 200 else {
            let msg = (json["message"] as? String) ?? ""
            throw APIError.parse("落月 code=\(code) \(msg)")
        }
        let data = json["data"]
        let raw: String?
        if let dict = data as? [String: Any] {
            raw = dict["url"] as? String
        } else if let s = data as? String {

            raw = s
        } else {
            raw = nil
        }
        guard let url = raw, !url.isEmpty else {
            throw APIError.parse("落月 未返回 URL")
        }
        return url
    }
}



struct GdstudioNeteaseAdapter: StreamSourceAdapter {
    let name = "gdstudio 网易"
    let platform: MusicPlatform = .netease

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let br: String
        switch quality {
        case .standard: br = "128"
        case .high: br = "320"
        case .lossless: br = "740"
        }
        let url = "https://music-api.gdstudio.xyz/api.php"
            + "?use_xbridge3=true&loader_name=forest&need_sec_link=1&sec_link_scene=im&theme=light"
            + "&types=url&source=netease&id=\(song.platformID)&br=\(br)"
        let json = try await APIClient.shared.getJSON(
            url, headers: ["User-Agent": "LX-Music-Mobile"], timeout: 8)
        guard let raw = json["url"] as? String, !raw.isEmpty else {
            throw APIError.parse("gdstudio 未返回 URL")
        }
        let stream = UrlNormalizer.upgraded(raw)




        let apiBr = (json["br"] as? Int) ?? ((json["br"] as? NSNumber)?.intValue ?? 0)
        let apiSize = Int64((json["size"] as? Int) ?? ((json["size"] as? NSNumber)?.intValue ?? 0))

        let facts = await StreamVerifier.inspect(stream)
        let total = facts?.totalBytes ?? apiSize
        let container = facts?.container ?? "unknown"
        let calcKbps = QualityFacts.kbps(total, song.durationSec)
        let kb = calcKbps > 0 ? calcKbps : Int64(apiBr)
        guard total > 0 || kb > 0 else { throw APIError.httpStatus(0) }

        let q = QualityFacts.quality(container: container, kbps: kb)
        let fmt = QualityFacts.extOf(container)
        let note = facts == nil ? "VIP 全量（探测失败，按接口自报 br=\(apiBr)）" : "VIP 全量 mp3/FLAC（实测标注）"
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: note, directId: true,
                            kbps: kb, totalBytes: total, rangeOK: facts?.rangeOK ?? false)
    }
}














struct NeteasePlayerAdapter: StreamSourceAdapter {
    let name = "网易官方"
    let platform: MusicPlatform = .netease


    static func brParam(_ q: QualityLevel) -> Int {
        switch q {
        case .lossless: return 999_000
        case .high: return 320_000
        case .standard: return 128_000
        }
    }


    static func url(ids: String, br: Int) -> String {
        "https://music.163.com/api/song/enhance/player/url?ids=%5B\(ids)%5D&br=\(br)"
    }



    static func streamURL(from json: [String: Any]) -> String {
        guard let data = json["data"] as? [[String: Any]], let first = data.first,
              let url = first["url"] as? String, !url.isEmpty else { return "" }
        return url
    }

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let id = song.platformID.filter { $0.isNumber }
        guard !id.isEmpty else { throw APIError.parse("网易官方：id 非法") }
        let json = try await APIClient.shared.getJSON(
            Self.url(ids: id, br: Self.brParam(quality)),
            headers: ["Referer": "https://music.163.com/"], timeout: 10)
        if let code = json["code"] as? Int, code != 200 {
            throw APIError.parse("网易官方 code=\(code)")
        }
        var stream = Self.streamURL(from: json)
        guard !stream.isEmpty else { throw APIError.parse("网易官方未返回 URL（版权受限/需登录态）") }
        stream = UrlNormalizer.upgraded(stream)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "网易官方播放地址（按 id 直查，实测标注）",
                            directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}










struct OiapiNeteaseAdapter: StreamSourceAdapter {
    let name = "oiapi 网易"
    let platform: MusicPlatform = .netease





    static func streamURL(from json: [String: Any]) -> String {
        if let data = json["data"] as? [String: Any] {
            if let items = data["items"] as? [[String: Any]],
               let url = items.first?["url"] as? String, !url.isEmpty {
                return url
            }
            if let url = data["url"] as? String, !url.isEmpty { return url }
        }
        if let data = json["data"] as? [[String: Any]],
           let url = data.first?["url"] as? String, !url.isEmpty {
            return url
        }
        if let url = json["url"] as? String, !url.isEmpty { return url }
        return ""
    }

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let url = "https://oiapi.net/api/Music_163"
            + "?key=oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575"
            + "&type=json&level=\(quality.levelName)&n=1&id=\(song.platformID)"
        let json = try await APIClient.shared.getJSON(url, timeout: 12)
        if (json["code"] as? Int) != 0 { throw APIError.parse("oiapi 网易 code != 0") }
        var stream = Self.streamURL(from: json)
        guard !stream.isEmpty else { throw APIError.parse("oiapi 网易未返回 URL") }
        stream = UrlNormalizer.upgraded(stream)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "ID 直查（溯音 key 版，实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}




struct YaohuKuwoAdapter: StreamSourceAdapter {
    let name = "妖狐酷我"
    let platform: MusicPlatform = .kuwo

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {



        var keys: [String] = []
        let primary = NameMatch.yaohuSearchKey(name: song.name, singer: song.singer)
        if !primary.isEmpty { keys.append(primary) }
        let stripped = SearchQueryVariants.strippedTitle(song.name)
        let hint = SearchQueryVariants.artistHint(from: song.name)
        if let hint, !stripped.isEmpty {
            let alt = "\(stripped) \(hint)"
            if !keys.contains(alt) { keys.append(alt) }
        }
        if !stripped.isEmpty, stripped != song.name, !keys.contains(stripped) {
            keys.append(stripped)
        }
        guard !keys.isEmpty else { throw APIError.parse("妖狐酷我：无歌名") }

        func fetch(_ key: String) async throws -> [String: Any] {
            let url = "https://api.yaohud.cn/api/music/kuwo"
                + "?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=\(APIClient.encode(key))&n=1"
            return try await APIClient.shared.getJSON(
                url, headers: ["X-Client-Software": "lx"], timeout: 12)
        }

        var picked: [String: Any]?
        var lastReason = "妖狐酷我：没搜到"
        for key in keys.prefix(2) {
            let json = try await fetch(key)
            let apiCode = (json["code"] as? Int) ?? -1
            let apiMsg = (json["msg"] as? String) ?? (json["message"] as? String) ?? ""
            if apiCode != 200 {


                if let cool = BackendHealthRules.cooldownSeconds(apiCode: apiCode, message: apiMsg,
                                                                  httpStatus: nil) {
                    BackendHealth.shared.block(name, seconds: cool)
                }
                throw APIError.parse("妖狐酷我 code=\(apiCode) \(apiMsg)")
            }
            BackendHealth.shared.clear(name)
            guard let d = json["data"] as? [String: Any] else {
                lastReason = "妖狐酷我无 data"
                continue
            }

            let respSong = (d["songtitle"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (d["name"] as? String ?? "")
            let respSinger = d["songname"] as? String ?? ""
            let titlePart = NameMatch.yaohuTitle(respSong)
            let singerOK = NameMatch.singerMatches(song.singer, respSinger)
                || (hint.map { NameMatch.singerMatches($0, respSinger) } ?? false)




            let respAlbum = (d["album"] as? String) ?? ""
            var singerAccepted = singerOK
            if !singerOK {
                let probe = Song.make(platform: .kuwo, platformID: "yaohu:\(respSong)",
                                      name: titlePart, singer: respSinger, album: respAlbum,
                                      duration: 0, picURL: nil)
                singerAccepted = NameMatch.singerMismatchBridgedByTitle(src: song, cand: probe)
            }
            guard NameMatch.titleMatches(song.name, titlePart)
                    || NameMatch.titleMatches(stripped, titlePart),
                  singerAccepted else {



                lastReason = "妖狐酷我身份不符：\(respSinger)" + (respAlbum.isEmpty ? ""
                    : " · 专辑 \(respAlbum)")
                continue
            }


            let candVer = NameMatch.versionClass(titlePart)
            if !candVer.isSubset(of: NameMatch.versionClass(song.name)) {
                lastReason = "妖狐酷我返回版本变体：\(titlePart)"
                continue
            }
            picked = d
            break
        }
        guard let data = picked else { throw APIError.parse(lastReason) }
        guard let vm = data["vipmusic"] as? [String: Any],
              let rawStream = vm["url"] as? String, !rawStream.isEmpty else {
            throw APIError.parse("妖狐酷我未返回 URL")
        }
        let stream = UrlNormalizer.upgraded(rawStream)
        let declared = vm["level"] as? String ?? "?"
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "官方直链（按歌名搜索，自报 \(declared)）",
                            directId: false,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}





struct KugouPlayInfoAdapter: StreamSourceAdapter {
    let name = "酷狗官方"
    let platform: MusicPlatform = .kugou

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let hash = song.platformID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hash.isEmpty else { throw APIError.parse("酷狗：无 hash") }
        let url = "https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=\(hash)"
        let json = try await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://m.kugou.com/"], timeout: 12)
        guard let raw = json["url"] as? String, !raw.isEmpty else {
            throw APIError.parse("酷狗未返回 URL（errcode \(json["errcode"] ?? -1)）")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "酷狗官方 playInfo（hash 直查）", directId: false,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}












struct KuwoOfficialAdapter: StreamSourceAdapter {
    let name = "酷我官方"
    let platform: MusicPlatform = .kuwo

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let rawID = song.platformID.trimmingCharacters(in: .whitespacesAndNewlines)
        let rid = rawID.hasPrefix("MUSIC_") ? String(rawID.dropFirst("MUSIC_".count)) : rawID
        guard !rid.isEmpty, rid.allSatisfy({ $0.isNumber }) else {
            throw APIError.parse("酷我官方：rid 非法")
        }
        let url = "https://antiserver.kuwo.cn/anti.s?type=convert_url&format=mp3"
            + "&response=url&rid=MUSIC_\(rid)"
        let rawText = try await APIClient.shared.getString(
            url, headers: ["Referer": "https://www.kuwo.cn/"], timeout: 10)
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard text.lowercased().hasPrefix("http") else {
            throw APIError.parse("酷我官方未返回地址")
        }
        let stream = UrlNormalizer.upgraded(text)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "官方直链（rid 直查，实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}










struct IkunKuwoAdapter: StreamSourceAdapter {
    let name = "ikun 酷我"
    let platform: MusicPlatform = .kuwo

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let rawID = song.platformID.trimmingCharacters(in: .whitespacesAndNewlines)
        let rid = rawID.hasPrefix("MUSIC_") ? String(rawID.dropFirst("MUSIC_".count)) : rawID
        guard !rid.isEmpty, rid.allSatisfy({ $0.isNumber }) else {
            throw APIError.parse("ikun 酷我：rid 非法")
        }
        let q = quality == .lossless ? "flac" : "320k"
        let body = "{\"source\":\"kw\",\"musicId\":\"\(rid)\",\"quality\":\"\(q)\"}"
        let json = try await APIClient.shared.postJSON(
            "https://c.wwwweb.top/music/url", body: body, timeout: 15)
        let apiCode = (json["code"] as? Int) ?? -1
        let apiMsg = (json["message"] as? String) ?? ""
        guard apiCode == 200 else {
            if let cool = BackendHealthRules.cooldownSeconds(apiCode: apiCode, message: apiMsg,
                                                              httpStatus: nil) {
                BackendHealth.shared.block(name, seconds: cool)
            }
            throw APIError.parse("ikun 酷我 code=\(apiCode) \(apiMsg)")
        }
        guard let raw = json["url"] as? String, !raw.isEmpty else {
            throw APIError.parse("ikun 酷我未返回 URL")
        }
        guard !StreamEncryptionRules.isEncrypted(raw) else {
            throw APIError.parse("ikun 回的是加密包")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (qq, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        BackendHealth.shared.clear(name)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: qq,
                            format: fmt, note: "聚合直链（按 rid 直取，实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}









struct XinghaiKuwoAdapter: StreamSourceAdapter {
    let name = "星海酷我"
    let platform: MusicPlatform = .kuwo

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let rawID = song.platformID.trimmingCharacters(in: .whitespacesAndNewlines)
        let rid = rawID.hasPrefix("MUSIC_") ? String(rawID.dropFirst("MUSIC_".count)) : rawID
        guard !rid.isEmpty, rid.allSatisfy({ $0.isNumber }) else {
            throw APIError.parse("星海酷我：rid 非法")
        }
        let q = quality == .lossless ? "flac" : "320kmp3"
        let name = song.searchKeyword
        let url = "https://yy.zddyr.top/lx/api/?source=kw"
            + "&name=\(APIClient.encode(name))&id=\(rid)&quality=\(q)"
        let json = try await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://www.kuwo.cn/"], timeout: 12)
        let apiCode = (json["code"] as? Int) ?? -1
        let apiMsg = (json["msg"] as? String) ?? ""
        guard apiCode == 200, let raw = json["url"] as? String, !raw.isEmpty else {
            if let cool = BackendHealthRules.cooldownSeconds(apiCode: apiCode, message: apiMsg,
                                                              httpStatus: nil) {
                BackendHealth.shared.block(self.name, seconds: cool)
            }
            throw APIError.parse("星海酷我 code=\(apiCode) \(apiMsg)")
        }
        guard !StreamEncryptionRules.isEncrypted(raw) else {
            throw APIError.parse("星海酷我 回的是加密包")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (qq, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        BackendHealth.shared.clear(self.name)
        return StreamSource(url: stream, backendName: self.name, platform: platform, quality: qq,
                            format: fmt, note: "聚合直链（星海跳板，实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}


















struct XinghaiKugouAdapter: StreamSourceAdapter {
    let name = "星海酷狗"
    let platform: MusicPlatform = .kugou


    static func qualityParam(_ q: QualityLevel) -> String {
        switch q {
        case .standard: return "128k"
        case .high: return "320k"
        case .lossless: return "flac"
        }
    }

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let hash = song.platformID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        guard hash.count == 32, hash.allSatisfy({ $0.isHexDigit }) else {
            throw APIError.parse("星海酷狗：hash 非法")
        }
        let url = "https://yy.zddyr.top/lx/api/?source=kg"
            + "&quality=\(Self.qualityParam(quality))&mainHash=\(hash)"
        let json = try await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://www.kugou.com/"], timeout: 12)
        let apiCode = (json["code"] as? Int) ?? -1
        let apiMsg = (json["msg"] as? String) ?? ""
        guard apiCode == 200, let raw = json["url"] as? String, !raw.isEmpty else {
            if let cool = BackendHealthRules.cooldownSeconds(apiCode: apiCode, message: apiMsg,
                                                             httpStatus: nil) {
                BackendHealth.shared.block(name, seconds: cool)
            }
            throw APIError.parse("星海酷狗 code=\(apiCode) \(apiMsg)")
        }
        guard !StreamEncryptionRules.isEncrypted(raw) else {
            throw APIError.parse("星海酷狗 回的是加密包")
        }
        let stream = UrlNormalizer.upgraded(raw)
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        BackendHealth.shared.clear(name)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "聚合直链（酷狗 hash 直查，实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}












enum MetingStreamRules {

    static let minBytes: Int64 = 1_000_000


    static func looksLikeAudio(container: String, totalBytes: Int64) -> Bool {
        guard totalBytes >= minBytes else { return false }
        return ["mp3", "flac", "m4a", "ogg", "wav"].contains(container)
    }
}

struct MetingNeteaseAdapter: StreamSourceAdapter {
    let name = "meting 网易"
    let platform: MusicPlatform = .netease

    func resolve(song: Song, quality: QualityLevel) async throws -> StreamSource {
        let id = song.platformID.filter { $0.isNumber }
        guard !id.isEmpty else { throw APIError.parse("meting 网易：id 非法") }


        let stream = "https://api.qijieya.cn/meting/?server=netease&type=url&id=\(id)"
        guard let facts = await StreamVerifier.inspect(stream) else {
            throw APIError.httpStatus(0)
        }
        guard MetingStreamRules.looksLikeAudio(container: facts.container,
                                               totalBytes: facts.totalBytes) else {
            throw APIError.parse("meting 网易：不是音频（\(facts.container) / \(facts.totalBytes) B）")
        }
        let (q, fmt) = QualityFacts.of(facts, durationSec: song.durationSec)
        BackendHealth.shared.clear(name)
        return StreamSource(url: stream, backendName: name, platform: platform, quality: q,
                            format: fmt, note: "meting 直吐字节（实测标注）", directId: true,
                            kbps: QualityFacts.kbps(facts.totalBytes, song.durationSec),
                            totalBytes: facts.totalBytes, rangeOK: facts.rangeOK)
    }
}


enum SourceRegistry {

    static let all: [StreamSourceAdapter] = [
        CyapiQQAdapter(),



        LuoyueQQAdapter(),


        NeteasePlayerAdapter(),
        GdstudioNeteaseAdapter(),
        OiapiNeteaseAdapter(),
        YaohuKuwoAdapter(),
        KuwoOfficialAdapter(),



        IkunKuwoAdapter(),
        XinghaiKuwoAdapter(),




        XinghaiKugouAdapter(),
        MetingNeteaseAdapter(),
        KugouPlayInfoAdapter(),
    ]


    static func adapters(for song: Song) -> [StreamSourceAdapter] {
        var seen = Set<String>()
        var out: [StreamSourceAdapter] = []
        for a in all where a.platform == song.platform {
            if seen.insert(a.name).inserted { out.append(a) }
        }
        return out
    }
}
