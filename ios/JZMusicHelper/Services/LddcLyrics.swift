import Foundation



































enum LddcLyrics {

    private static let kgSalt = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"


    private final class DiagBox: @unchecked Sendable {
        private let lock = NSLock()
        private var text = ""
        func set(_ value: String) { lock.lock(); text = value; lock.unlock() }
        func get() -> String { lock.lock(); defer { lock.unlock() }; return text }
    }
    private static let diagBox = DiagBox()


    private static let kgChannelBox = DiagBox()

    static func noteDiag(_ text: String) { diagBox.set(text) }
    static func lastDiagnostics() -> String { diagBox.get() }






    enum MissKind: String, Sendable {
        case none = ""
        case noCandidates = "酷狗连候选都没搜到"
        case rejectedIdentity = "候选都过不了身份闸（只有别的版本/别人唱的）"

        case instrumental = "最接近音源时长的版本是纯音乐"
        case fetchFailed = "候选对得上，但取词接口没返回词"
    }
    private static let missBox = DiagBox()
    static func noteMiss(_ kind: MissKind) { missBox.set(kind.rawValue) }
    static func lastMiss() -> MissKind { MissKind(rawValue: missBox.get()) ?? .none }
    static func noteKgChannel(_ text: String) { kgChannelBox.set(text) }
    static func lastKgChannel() -> String { kgChannelBox.get() }
    private static let netTimeout: TimeInterval = NetTimeouts.standard

    static let kgChannelDeadline: TimeInterval = 3.5

    static let kgAttemptTimeout: TimeInterval = 2.5

    static let kgFastFailureSeconds: TimeInterval = 1.2

    static let kgSearchTimeout: TimeInterval = NetTimeouts.search

    static let chainBudgetSeconds: TimeInterval = 5.5
    private static let minScore = LddcMatch.minScore



    struct Candidate: Sendable {
        let source: String
        let title: String
        let artist: String
        let durationSec: Int
        var kgId: String? = nil
        var kgHash: String? = nil
        var qqId: String? = nil
        var qqSinger: String? = nil
        var qqAlbum: String? = nil
    }




    static func withDeadline<T: Sendable>(seconds: Double,
                                          operation: @escaping @Sendable () async -> T) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.05, seconds) * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }









    static func fetch(song: Song, audioSec: Int = 0) async -> LyricsResult? {
        let title = song.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = LyricsCleaning.cleanArtist(song.singer)
        guard !title.isEmpty else { return nil }
        let target = audioSec > 0 ? audioSec : song.durationSec

        noteMiss(.none)
        let candidates = await searchCandidates(title: title, artist: artist)
        guard !candidates.isEmpty else {
            noteDiag("酷狗搜「\(title) \(artist)」0 条候选")
            noteMiss(.noCandidates)
            return nil
        }
        guard let picked = await pickBest(candidates: candidates, title: title,
                                          artist: artist, targetSec: target) else { return nil }
        return result(picked, song: song)
    }





    private static func searchCandidates(title: String, artist: String) async -> [Candidate] {
        await withTaskGroup(of: [Candidate].self) { group in
            group.addTask { await searchKg(title: title, artist: artist) }
            group.addTask {
                await withDeadline(seconds: 2.5) { await searchQq(title: title, artist: artist) } ?? []
            }
            var out: [Candidate] = []
            for await list in group { out += list }
            return out
        }
    }


    private static func result(_ picked: Picked, song: Song) -> LyricsResult {
        let aligned = LyricsCleaning.alignedToAudio(picked.lines, declaredMs: picked.declaredMs,
                                                    audioSec: song.durationSec)
        let kind = picked.lines.contains(where: { $0.hasWordTiming }) ? "逐字" : "行级"
        return LyricsResult(lines: aligned.lines, source: "LDDC · " + kind, matchNote: picked.note)
    }


    struct Picked: Sendable {
        let lines: [LyricLine]
        let declaredMs: Int

        var note: String = ""
    }


    struct Ranked: Sendable {
        let candidate: Candidate
        let score: Double
        let titleScore: Double
        let artistScore: Double
        let durationDelta: Int
    }


    private final class NoteBox: @unchecked Sendable {
        private let lock = NSLock()
        private var text = ""
        func set(_ v: String) { lock.lock(); text = v; lock.unlock() }
        func get() -> String { lock.lock(); defer { lock.unlock() }; return text }
    }
    private static let rejectBox = NoteBox()









    static func rank(_ candidates: [Candidate], title: String, artist: String,
                     targetSec: Int) -> [Ranked] {
        var kept: [Ranked] = []
        var rejected: [String] = []
        for cand in candidates {
            if let why = LddcMatch.identityRejection(queryTitle: title, queryArtist: artist,
                                                     candidateTitle: cand.title,
                                                     candidateArtist: cand.artist,
                                                     targetSec: targetSec,
                                                     candidateSec: cand.durationSec) {
                rejected.append("\(cand.title)：\(why)")
                continue
            }
            let ts = LddcMatch.titleScore(title, cand.title)
            let as_ = LddcMatch.artistScore(artist, cand.artist)
            let score = LddcMatch.score(title: title, candidateTitle: cand.title,
                                        artist: artist, candidateArtist: cand.artist)
            guard score > LddcMatch.minScore else { continue }
            kept.append(Ranked(candidate: cand, score: score, titleScore: ts, artistScore: as_,
                               durationDelta: (targetSec > 0 && cand.durationSec > 0)
                                   ? abs(targetSec - cand.durationSec) : Int.max))
        }
        kept.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.durationDelta < b.durationDelta
        }
        rejectBox.set(rejected.prefix(3).joined(separator: "；"))
        return kept
    }






    static func pickBest(candidates: [Candidate], title: String, artist: String,
                         targetSec: Int) async -> Picked? {
        let ranked = rank(candidates, title: title, artist: artist, targetSec: targetSec)
        var failures = 0
        for item in ranked.prefix(2) {
            for pass in 1...2 {
                failures += 1
                if let one = await fetchOne(item.candidate, songTitle: title, songArtist: artist) {
                    noteDiag("候选 \(candidates.count) 条，第 \(failures) 次取到词")
                    let note = "《\(item.candidate.title)》· \(item.candidate.artist)"
                        + " · 目标 \(targetSec)s / 候选 \(item.candidate.durationSec)s"
                        + " · 标题 \(Int(item.titleScore)) · 歌手 \(Int(item.artistScore))"
                        + " · 合计 \(Int(item.score))"
                        + (pass > 1 ? "（第 \(pass) 次尝试）" : "")
                    return Picked(lines: one.lines, declaredMs: one.meta.durationMs, note: note)
                }
                if pass == 1 {

                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
            }
        }

        if let near = await nearMissPick(candidates: candidates, title: title,
                                         artist: artist, targetSec: targetSec) {
            return near
        }
        if ranked.isEmpty {
            let blocked = rejectBox.get()
            noteDiag("候选 \(candidates.count) 条，没有一条过身份闸（\(blocked.isEmpty ? "分数不够" : blocked)）")
            let instrumental = LddcMatch.closestIsInstrumental(
                queryTitle: title, targetSec: targetSec,
                candidates: candidates.map { (title: $0.title, durationSec: $0.durationSec) })
            noteMiss(instrumental ? .instrumental : .rejectedIdentity)
            return nil
        }
        var diag = "候选 \(candidates.count) 条（最高 \(Int(ranked[0].score)) 分），前 \(failures) 次都没取到词"
        let channel = lastKgChannel()
        if !channel.isEmpty { diag += "，" + channel }
        noteDiag(diag)
        return nil
    }








    private static func nearMissPick(candidates: [Candidate], title: String,
                                     artist: String, targetSec: Int) async -> Picked? {
        let pool = LddcMatch.nearMissPool(
            queryTitle: title, targetSec: targetSec,
            candidates: candidates.map { (title: $0.title, durationSec: $0.durationSec) })
        guard !pool.isEmpty else { return nil }

        let ordered = pool.sorted {
            abs(targetSec - candidates[$0].durationSec) < abs(targetSec - candidates[$1].durationSec)
        }
        for idx in ordered.prefix(2) {
            let cand = candidates[idx]
            guard let one = await fetchOne(cand, songTitle: title, songArtist: artist) else { continue }
            let declared = one.meta.durationMs / 1000
            guard LddcMatch.headerDurationOK(targetSec: targetSec, declaredSec: declared) else {
                noteKgChannel("《\(cand.title)》词头 total=\(declared)s 与音源 \(targetSec)s 差得太多，不收")
                continue
            }
            let pct = Double(abs(declared - targetSec)) / Double(max(1, targetSec)) * 100
            noteDiag("严格池没词，用词头自证收了《\(cand.title)》（\(String(format: "%.1f", pct))% 时长差）")
            let note = "《\(cand.title)》· \(cand.artist)"
                + " · 词头自证（音源 \(targetSec)s / 词头 \(declared)s）"
            return Picked(lines: one.lines, declaredMs: declared * 1000, note: note)
        }
        return nil
    }


    private static func fetchOne(_ cand: Candidate, songTitle: String,
                                 songArtist: String) async -> (lines: [LyricLine], meta: LyricsMeta)? {
        let fetched: (lines: [LyricLine], meta: LyricsMeta)?
        switch cand.source {
        case "kg": fetched = await fetchKgLines(cand)
        case "qq": fetched = await fetchQqLines(cand)
        default: fetched = nil
        }
        guard let fetched, !fetched.lines.isEmpty else { return nil }
        if LyricsCleaning.isBroken(fetched.lines.map(\.text).joined(separator: "\n")) { return nil }
        guard fetched.lines.count >= 6 else { return nil }



        if let reason = LyricsCleaning.selfReportReason(meta: fetched.meta,
                                                        firstLine: fetched.lines.first?.text,
                                                        songTitle: songTitle,
                                                        songArtist: songArtist) {
            noteKgChannel("取到的词不是这首：" + reason)
            return nil
        }
        return fetched
    }




    private final class SharedState: @unchecked Sendable {
        private let lock = NSLock()
        private var dfid: String?
        private var dfidAt = Date.distantPast
        private var qqSession: [String: String]?

        func cachedDfid() -> String? {
            lock.lock(); defer { lock.unlock() }
            guard let dfid, Date().timeIntervalSince(dfidAt) < 30 * 60 else { return nil }
            return dfid
        }

        func store(dfid: String) {
            lock.lock(); self.dfid = dfid; dfidAt = Date(); lock.unlock()
        }

        func session() -> [String: String]? {
            lock.lock(); defer { lock.unlock() }
            return qqSession
        }

        func store(session: [String: String]) {
            lock.lock(); qqSession = session; lock.unlock()
        }
    }

    private static let state = SharedState()

    private static func searchKg(title: String, artist: String) async -> [Candidate] {
        let dfid = await kgRegisterDfid() ?? "-"
        let mid = Digest.md5Hex(String(Int(Date().timeIntervalSince1970 * 1000)))
        let keyword = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        let params: [(String, String)] = [
            ("sorttype", "0"), ("keyword", keyword), ("pagesize", "20"), ("page", "1"),
        ]
        let query = kgQuery(params: params, module: "SearchSong", mid: mid, dfid: dfid)
        let url = "https://complexsearch.kugou.com/v2/search/song?" + query
        guard let json = try? await APIClient.shared.getJSON(
            url, headers: kgHeaders(module: "SearchSong", mid: mid), timeout: kgSearchTimeout),
              let lists = (json["data"] as? [String: Any])?["lists"] as? [[String: Any]] else {
            return []
        }
        var out: [Candidate] = []
        for item in lists {
            let name = (item["SongName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let id = item["ID"] as? String ?? ""
            let hash = item["FileHash"] as? String ?? ""
            if name.isEmpty || id.isEmpty || hash.isEmpty { continue }
            let singers = (item["Singers"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            out.append(Candidate(source: "kg", title: name, artist: singers,
                                 durationSec: item["Duration"] as? Int ?? 0,
                                 kgId: id, kgHash: hash))
        }
        return out
    }


    private struct KgChannelHit: Sendable {
        let channel: Int
        let lines: [LyricLine]?
        let meta: LyricsMeta?
    }

    private static func fetchKgLines(_ cand: Candidate) async -> (lines: [LyricLine], meta: LyricsMeta)? {








        let hit = await withTaskGroup(of: KgChannelHit.self) { group -> KgChannelHit? in
            group.addTask {
                let one = await withDeadline(seconds: kgChannelDeadline) {
                    await fetchKgViaLyricsV1(cand)
                } ?? nil
                return KgChannelHit(channel: 1, lines: one?.lines, meta: one?.meta)
            }
            group.addTask {
                let one = await withDeadline(seconds: kgChannelDeadline) {
                    await fetchKgViaKrcs(cand)
                } ?? nil
                return KgChannelHit(channel: 2, lines: one?.lines, meta: one?.meta)
            }
            var winner: KgChannelHit?
            for await item in group where item.lines != nil {
                winner = item
                break
            }
            group.cancelAll()
            return winner
        }
        guard let hit, let lines = hit.lines, let meta = hit.meta else {
            noteKgChannel("酷狗取词两条通道都没成（lyrics.v1 + krcs 并行，各自 https→http 两试）")
            noteMiss(.fetchFailed)
            return nil
        }
        noteKgChannel(hit.channel == 1 ? "" : "lyrics.v1 没抢到，krcs 兜住了")
        return (lines: lines, meta: meta)
    }








    private static func kgGetJSON(_ httpsURL: String, module: String,
                                  mid: String) async -> [String: Any]? {
        let headers = kgHeaders(module: module, mid: mid)
        let began = Date()
        if let json = try? await APIClient.shared.getJSON(httpsURL, headers: headers,
                                                          timeout: kgAttemptTimeout) {
            return json
        }

        guard Date().timeIntervalSince(began) < kgFastFailureSeconds,
              httpsURL.hasPrefix("https://") else { return nil }
        let plain = "http://" + httpsURL.dropFirst("https://".count)
        return try? await APIClient.shared.getJSON(plain, headers: headers,
                                                   timeout: kgAttemptTimeout)
    }


    private static func fetchKgViaLyricsV1(_ cand: Candidate) async -> (lines: [LyricLine], meta: LyricsMeta)? {
        guard let id = cand.kgId, let hash = cand.kgHash else { return nil }
        let mid = Digest.md5Hex(String(Int(Date().timeIntervalSince1970 * 1000)))
        let durMs = cand.durationSec * 1000
        let lrcParams: [(String, String)] = [
            ("album_audio_id", id), ("duration", String(durMs)), ("hash", hash),
            ("keyword", "\(cand.artist) - \(cand.title)"), ("lrctxt", "1"), ("man", "no"),
        ]
        let lrcURL = "https://lyrics.kugou.com/v1/search?"
            + kgQuery(params: lrcParams, module: "Lyric", mid: mid)
        guard let lrcJson = await kgGetJSON(lrcURL, module: "Lyric", mid: mid),
              let cands = lrcJson["candidates"] as? [[String: Any]],
              let first = cands.first,
              let cid = first["id"] as? String, !cid.isEmpty,
              let accesskey = first["accesskey"] as? String, !accesskey.isEmpty else {
            return nil
        }
        let dlParams: [(String, String)] = [
            ("accesskey", accesskey), ("charset", "utf8"), ("client", "mobi"),
            ("fmt", "krc"), ("id", cid), ("ver", "1"),
        ]
        let dlURL = "https://lyrics.kugou.com/download?"
            + kgQuery(params: dlParams, module: "Lyric", mid: mid)
        guard let dlJson = await kgGetJSON(dlURL, module: "Lyric", mid: mid) else { return nil }
        return decodeKrcDownload(dlJson)
    }






    private static func fetchKgViaKrcs(_ cand: Candidate) async -> (lines: [LyricLine], meta: LyricsMeta)? {
        guard let hash = cand.kgHash, !hash.isEmpty else { return nil }
        let mid = Digest.md5Hex(String(Int(Date().timeIntervalSince1970 * 1000)))
        let searchParams: [(String, String)] = [
            ("ver", "1"), ("man", "yes"), ("client", "mobi"),
            ("keyword", "\(cand.title) - \(cand.artist)"),
            ("duration", String(cand.durationSec * 1000)), ("hash", hash),
        ]
        let searchURL = "https://krcs.kugou.com/search?" + plainQuery(searchParams)
        guard let json = await kgGetJSON(searchURL, module: "Lyric", mid: mid),
              let list = json["candidates"] as? [[String: Any]], !list.isEmpty else {
            return nil
        }
        var best: (id: String, accesskey: String, score: Double)?
        var rejected: [String] = []
        for item in list {
            let songName = item["song"] as? String ?? ""
            let singer = item["singer"] as? String ?? ""
            guard let cid = item["id"] as? String, !cid.isEmpty,
                  let accesskey = item["accesskey"] as? String, !accesskey.isEmpty else { continue }
            let ts = LddcMatch.titleScore(cand.title, songName)
            let as_ = LddcMatch.artistScore(cand.artist, singer)






            guard as_ >= LddcMatch.artistGateScore, ts >= 50 else {
                rejected.append("\(songName) / \(singer)")
                continue
            }
            let score = ts * 0.5 + as_ * 0.5
            if best == nil || score > (best?.score ?? 0) { best = (cid, accesskey, score) }
        }

        guard let best else {
            if !rejected.isEmpty {
                noteKgChannel("酷狗只有别的版本（" + rejected.prefix(2).joined(separator: "、") + "）")
                noteMiss(.rejectedIdentity)
            }
            return nil
        }
        let dlParams: [(String, String)] = [
            ("ver", "1"), ("client", "mobi"), ("id", best.id),
            ("accesskey", best.accesskey), ("fmt", "krc"), ("charset", "utf8"),
        ]
        let dlURL = "https://krcs.kugou.com/download?" + plainQuery(dlParams)
        guard let dlJson = await kgGetJSON(dlURL, module: "Lyric", mid: mid) else { return nil }
        return decodeKrcDownload(dlJson)
    }


    private static func decodeKrcDownload(_ dlJson: [String: Any]) -> (lines: [LyricLine], meta: LyricsMeta)? {
        guard let content = dlJson["content"] as? String, !content.isEmpty,
              let decoded = Data(base64Encoded: content) else {
            return nil
        }
        let contentType = dlJson["contenttype"] as? Int ?? -1
        if contentType == 2 {

            let plain = String(data: decoded, encoding: .utf8) ?? ""
            let lrc = LyricsCleaning.parseLrc(plain)
            return lrc.isEmpty ? nil : (lines: lrc, meta: LyricsCleaning.meta(plain))
        }
        guard let plain = LddcCrypto.krcDecrypt([UInt8](decoded)) else { return nil }


        let meta = LyricsCleaning.meta(plain)
        let words = LddcCrypto.krcToLines(plain)
        if !words.isEmpty { return (lines: words, meta: meta) }

        let fallback = LyricsCleaning.parseLrc(LddcCrypto.krcToLrc(plain))
        return fallback.isEmpty ? nil : (lines: fallback, meta: meta)
    }


    static func plainQuery(_ params: [(String, String)]) -> String {
        params.map { "\($0.0)=\(APIClient.encode($0.1))" }.joined(separator: "&")
    }


    private static func kgRegisterDfid() async -> String? {
        if let hit = state.cachedDfid() { return hit }

        let mid = Digest.md5Hex(String(Int(Date().timeIntervalSince1970 * 1000)))
        let values = ["1014", "4", mid].sorted().joined()
        let signature = Digest.md5Hex("1014" + values + "1014")
        let url = "https://userservice.kugou.com/risk/v1/r_register_dev"
            + "?appid=1014&platid=4&mid=\(mid)&signature=\(signature)"
        let body = Data("{\"uuid\":\"\"}".utf8).base64EncodedString()
        guard let resp = try? await APIClient.shared.postString(
            url, body: body, contentType: "text/plain", timeout: netTimeout),
              let data = resp.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dfid = (json["data"] as? [String: Any])?["dfid"] as? String,
              !dfid.isEmpty else { return nil }

        state.store(dfid: dfid)
        return dfid
    }

    private static func kgHeaders(module: String, mid: String) -> [String: String] {
        [
            "User-Agent": "Android14-1070-11070-201-0-\(module)-wifi",
            "Connection": "Keep-Alive",
            "KG-Rec": "1",
            "KG-RC": "1",
            "KG-CLIENTTIMEMS": String(Int(Date().timeIntervalSince1970 * 1000)),
            "mid": mid,
        ]
    }


    static func kgQuery(params: [(String, String)], module: String, mid: String,
                        dfid: String = "-",
                        clientTime: Int = Int(Date().timeIntervalSince1970)) -> String {
        var all = params
        if module == "Lyric" {
            all.append(("appid", "3116"))
            all.append(("clientver", "11070"))
        } else {
            all.append(("userid", "0"))
            all.append(("appid", "3116"))
            all.append(("token", ""))
            all.append(("clienttime", String(clientTime)))
            all.append(("iscorrection", "1"))
            all.append(("uuid", "-"))
            all.append(("mid", mid))
            all.append(("dfid", dfid))
            all.append(("clientver", "11070"))
            all.append(("platform", "AndroidFilter"))
        }
        let sorted = all.sorted { $0.0 < $1.0 }
        let signature = Digest.md5Hex(
            kgSalt + sorted.map { "\($0.0)=\($0.1)" }.joined() + kgSalt)
        return sorted.map { "\($0.0)=\(APIClient.encode($0.1))" }.joined(separator: "&")
            + "&signature=\(signature)"
    }





    private static func qqComm() -> [String: Any] {
        [
            "ct": 11, "cv": "1003006", "v": "1003006", "os_ver": "15",
            "phonetype": "24122RKC7C",
            "rom": "Redmi/miro/miro:15/AE3A.240806.005/OS2.0.105.0.VOMCNXM:user/release-keys",
            "tmeAppID": "qqmusiclight", "nettype": "NETWORK_WIFI", "udid": "0",
        ]
    }

    private static func searchQq(title: String, artist: String) async -> [Candidate] {
        var comm = qqComm()
        await qqEnsureSession(&comm)
        let searchID = String(Int(Date().timeIntervalSince1970 * 1000))
        let param: [String: Any] = [
            "search_id": searchID,
            "remoteplace": "search.android.keyboard",
            "query": "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines),
            "search_type": 0, "num_per_page": 20, "page_num": 1,
            "highlight": 0, "nqc_flag": 0, "page_id": 1, "grp": 1,
        ]
        guard let data = await qqRequest(comm: comm, method: "DoSearchForQQMusicLite",
                                         module: "music.search.SearchCgiService", param: param),
              let items = (data["body"] as? [String: Any])?["item_song"] as? [[String: Any]] else {
            return []
        }
        var out: [Candidate] = []
        for item in items {
            let t = (item["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let qid = item["id"] as? String ?? ""
            if t.isEmpty || qid.isEmpty { continue }
            let singer = ((item["singer"] as? [[String: Any]])?.first)?["name"] as? String ?? ""
            let album = ((item["album"] as? [String: Any])?["name"] as? String) ?? ""
            out.append(Candidate(source: "qq", title: t, artist: singer,
                                 durationSec: item["interval"] as? Int ?? 0,
                                 qqId: qid, qqSinger: singer, qqAlbum: album))
        }
        return out
    }

    private static func fetchQqLines(_ cand: Candidate) async -> (lines: [LyricLine], meta: LyricsMeta)? {
        guard let qid = cand.qqId else { return nil }
        var comm = qqComm()
        await qqEnsureSession(&comm)
        let param: [String: Any] = [
            "albumName": b64(cand.qqAlbum ?? ""),
            "crypt": 1, "ct": 19, "cv": 2111,
            "interval": cand.durationSec,
            "lrc_t": 0, "qrc": 1, "qrc_t": 0, "roma": 1, "roma_t": 0,
            "singerName": b64(cand.qqSinger ?? cand.artist),
            "songID": Int(qid) ?? 0,
            "songName": b64(cand.title),
            "trans": 1, "trans_t": 0, "type": 0,
        ]
        guard let data = await qqRequest(comm: comm, method: "GetPlayLyricInfo",
                                         module: "music.musichallSong.PlayLyricInfo", param: param) else {
            return nil
        }
        let encrypted = data["lyric"] as? String ?? ""

        let qrcT = data["qrc_t"] as? Int ?? 0
        let lrcT = String(describing: data["lrc_t"] ?? "0")
        let effectiveT = qrcT != 0 ? String(qrcT) : lrcT
        if encrypted.isEmpty || effectiveT == "0" { return nil }
        guard let plain = LddcCrypto.qrcDecrypt(hex: encrypted) else { return nil }

        let meta = LyricsCleaning.meta(plain)
        let words = LddcCrypto.qrcToLines(plain)
        if !words.isEmpty { return (lines: words, meta: meta) }
        let fallback = LyricsCleaning.parseLrc(LddcCrypto.qrcToLrc(plain))
        return fallback.isEmpty ? nil : (lines: fallback, meta: meta)
    }


    private static func qqEnsureSession(_ comm: inout [String: Any]) async {
        if let cached = state.session() {
            comm["uid"] = cached["uid"] ?? ""
            comm["sid"] = cached["sid"] ?? ""
            comm["userip"] = cached["userip"] ?? ""
            return
        }
        let param: [String: Any] = ["caller": 0, "uid": "0", "vkey": 0]
        guard let data = await qqRequest(comm: comm, method: "GetSession",
                                         module: "music.getSession.session", param: param),
              let session = data["session"] as? [String: Any] else { return }
        let snapshot: [String: String] = [
            "uid": session["uid"] as? String ?? "",
            "sid": session["sid"] as? String ?? "",
            "userip": session["userip"] as? String ?? "",
        ]
        state.store(session: snapshot)
        comm["uid"] = snapshot["uid"] ?? ""
        comm["sid"] = snapshot["sid"] ?? ""
        comm["userip"] = snapshot["userip"] ?? ""
    }

    private static func qqRequest(comm: [String: Any], method: String,
                                  module: String, param: [String: Any]) async -> [String: Any]? {
        let payload: [String: Any] = [
            "comm": comm,
            "request": ["method": method, "module": module, "param": param],
        ]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload),
              let body = String(data: bodyData, encoding: .utf8) else { return nil }
        guard let json = try? await APIClient.shared.postJSON(
            "https://u.y.qq.com/cgi-bin/musicu.fcg", body: body,
            headers: ["Cookie": "tmeLoginType=-1;"], timeout: netTimeout),
              (json["code"] as? Int ?? -1) == 0,
              let request = json["request"] as? [String: Any],
              (request["code"] as? Int ?? -1) == 0 else { return nil }
        return request["data"] as? [String: Any]
    }

    private static func b64(_ s: String) -> String {
        Data(s.utf8).base64EncodedString()
    }
}

