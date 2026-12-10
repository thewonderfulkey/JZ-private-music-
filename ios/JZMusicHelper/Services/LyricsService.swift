import Foundation



























actor LyricsService {

    static let shared = LyricsService()

    private var cache: [String: (result: LyricsResult, at: Date)] = [:]
    private var inflight: [String: Task<LyricsResult?, Never>] = [:]
    private let ttl: TimeInterval = 4 * 60 * 60





    private var cacheLimit: Int {
        LyricsCacheRules.clamp(UserDefaults.standard.integer(forKey: LyricsCacheRules.key))
    }


    private(set) var lastFailure: String = ""


    func failureReason() -> String { lastFailure }




    func fetch(_ song: Song, audioSec: Int = 0, force: Bool = false) async -> LyricsResult? {
        let key = cacheKey(song)
        if !force, let hit = cache[key], Date().timeIntervalSince(hit.at) < ttl {
            return hit.result
        }
        if let running = inflight[key] {
            return await running.value
        }

        let task = Task<LyricsResult?, Never> {


            await LyricsService.resolve(song, audioSec: audioSec)
        }
        inflight[key] = task
        let result = await task.value
        inflight[key] = nil

        if let result {
            cache[key] = (result, Date())
            trimCacheIfNeeded()
        }
        return result
    }


    func clearCache() {
        cache.removeAll()
    }

    func cachedCount() -> Int { cache.count }



    private func cacheKey(_ song: Song) -> String {
        "\(song.platform.rawValue)|\(song.platformID)"
    }

    private func trimCacheIfNeeded() {
        guard cache.count > cacheLimit else { return }

        let sorted = cache.sorted { $0.value.at < $1.value.at }
        for (key, _) in sorted.prefix(cache.count - cacheLimit) {
            cache.removeValue(forKey: key)
        }
    }

    private func noteFailure(_ reason: String) {
        lastFailure = reason
    }
}



extension LyricsService {


    private final class NoteBox: @unchecked Sendable {
        private let lock = NSLock()
        private var parts: [String] = []
        func add(_ text: String) { lock.lock(); parts.append(text); lock.unlock() }
        func clear() { lock.lock(); parts.removeAll(); lock.unlock() }
        func text() -> String { lock.lock(); defer { lock.unlock() }; return parts.joined(separator: "｜") }
    }


    static func resolve(_ song: Song, audioSec: Int = 0) async -> LyricsResult? {



        let notes = NoteBox()
        let target = audioSec > 0 ? audioSec : song.durationSec


        let q = LyricSearchQuery.apply(title: song.name, singer: song.singer)
        let query = q.changed ? song.with(name: q.title, singer: q.artist) : song
        if q.changed {
            notes.add("查词名纠正为「\(q.title) / \(q.artist)」")
        }
        let began = Date()
        let raw = await LddcLyrics.withDeadline(seconds: 8) {
            await chain(query, target: target, notes: notes)
        }
        let hit: LyricsResult? = raw ?? nil
        let ms = Int(Date().timeIntervalSince(began) * 1000)

        guard var result = hit, !result.isEmpty else {
            let noteText = notes.text()
            let diag = LddcLyrics.lastDiagnostics()


            var base: String
            switch LddcLyrics.lastMiss() {
            case .rejectedIdentity:
                base = "这首歌没有原唱歌词（词源里只有别的版本，按口径不贴另一版）"
            case .noCandidates:
                base = "没搜到这首歌的词源"
            case .instrumental:

                base = "该歌曲是纯音乐，没有歌词"
            case .fetchFailed, .none:
                base = ms >= 7900 ? "取词超时（8 秒内没结果）" : "四个源都没取到词"
            }
            if !noteText.isEmpty { base += "（" + noteText + "）" }
            if !diag.isEmpty { base += "：" + diag }
            await LyricsService.shared.noteFailure(base)
            return nil
        }
        result.elapsedMs = ms

        if q.changed { result.source += " · 已纠名" }
        result.source += " · " + String(format: "%.1fs", Double(ms) / 1000)
        return result
    }










    private static func chain(_ song: Song, target: Int, notes: NoteBox) async -> LyricsResult? {
        let began = Date()
        func elapsed() -> Int { Int(Date().timeIntervalSince(began) * 1000) }

        let lrclib = Task { await LrclibLyrics.fetch(song, audioSec: target) }
        let netease = Task { await NeteaseLyrics.fallback(song, audioSec: target) }
        defer {
            lrclib.cancel()
            netease.cancel()
        }


        if song.platform == .kuwo {
            if let official = await kuwoOfficial(song) { return official }
            notes.add("① 酷我官方 \(elapsed())ms 无词")
        } else {
            notes.add("① 酷我官方 跳过（非酷我歌）")
        }








        switch song.platform {
        case .netease:


            if let word = await NeteaseLyrics.officialWordLines(platformID: song.platformID),
               !word.isEmpty {
                return LyricsResult(lines: word, source: "网易云 · 逐字")
            }
            if let official = await neteaseOfficial(song) { return official }
            notes.add("①b 网易官方 \(elapsed())ms 无词")
        case .qq:
            if let official = await qqOfficial(song: song) { return official }
            notes.add("①b QQ官方 \(elapsed())ms 无词")
        case .local:



            if let mid = song.meta?.matchedID, !mid.isEmpty,
               song.meta?.matchedPlatform == MusicPlatform.qq.rawValue {
                if let official = await qqOfficial(song: song, mid: mid) { return official }
                notes.add("①b QQ官方（导入歌 songmid）\(elapsed())ms 无词")
            }
        default:
            break
        }


        let kgRaw = await LddcLyrics.withDeadline(seconds: LddcLyrics.chainBudgetSeconds) {
            await LddcLyrics.fetch(song: song, audioSec: target)
        }
        if let kg = kgRaw ?? nil { return kg }
        let kgDiag = LddcLyrics.lastDiagnostics()
        notes.add("② 酷狗 \(elapsed())ms " + (kgDiag.isEmpty ? "无词" : kgDiag))


        if let result = await lrclib.value { return result }
        notes.add("③ LRCLIB \(elapsed())ms 无匹配")


        if let result = await netease.value { return result }
        notes.add("④ 网易云 \(elapsed())ms 无匹配")
        return nil
    }






    private static func kuwoOfficial(_ song: Song) async -> LyricsResult? {
        guard let lines = await KwLyrics.fetch(platformID: song.platformID),
              lines.count >= 6 else { return nil }

        if let reason = LyricsCleaning.commentaryReason(lines: lines) {
            await LyricsService.shared.noteFailure("酷我官方词是文案不是歌词：" + reason)
            return nil
        }
        return alignedResult(lines: lines, declaredMs: 0, song: song, source: "酷我")
    }


    private static func neteaseOfficial(_ song: Song) async -> LyricsResult? {
        guard let lines = await NeteaseLyrics.officialLines(platformID: song.platformID),
              lines.count >= 6 else { return nil }

        if let reason = LyricsCleaning.commentaryReason(lines: lines) {
            await LyricsService.shared.noteFailure("网易云官方词是文案不是歌词：" + reason)
            return nil
        }
        return alignedResult(lines: lines, declaredMs: 0, song: song, source: "网易云官方")
    }





    private static func qqOfficial(song: Song, mid explicitMid: String? = nil) async -> LyricsResult? {
        let mid = (explicitMid ?? song.platformID).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mid.isEmpty else { return nil }
        let url = "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg"
            + "?songmid=\(APIClient.encode(mid))&format=json&nobase64=1"
        guard let json = try? await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://y.qq.com/"], timeout: 5),
              (json["retcode"] as? Int ?? 0) == 0,
              let text = json["lyric"] as? String, !text.isEmpty else { return nil }
        let lines = LyricsCleaning.parseLrc(text)
        guard lines.count >= 6 else { return nil }
        if let reason = LyricsCleaning.commentaryReason(lines: lines) {
            await LyricsService.shared.noteFailure("QQ官方词是文案不是歌词：" + reason)
            return nil
        }
        return alignedResult(lines: lines, declaredMs: 0, song: song, source: "QQ官方")
    }


    static func alignedResult(lines: [LyricLine], declaredMs: Int, song: Song,
                              source: String) -> LyricsResult {        let aligned = LyricsCleaning.alignedToAudio(lines, declaredMs: declaredMs,
                                                    audioSec: song.durationSec)
        let label = aligned.ratio > 1.0001
            ? source + "·已对齐 ×" + String(format: "%.2f", aligned.ratio)
            : source
        return LyricsResult(lines: aligned.lines, source: label)
    }
}
