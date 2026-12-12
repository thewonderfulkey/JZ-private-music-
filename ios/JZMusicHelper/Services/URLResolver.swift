import Foundation


enum ResolveEvent {
    case started(String)
    case success(StreamSource)
    case failed(String, String)
    case finished
}


final class TriedKeys: @unchecked Sendable {

    private(set) var keys: Set<String> = []
    var count: Int { keys.count }
    func contains(_ k: String) -> Bool { keys.contains(k) }
    func insert(_ k: String) { keys.insert(k) }
}




final class URLResolver {

    static let shared = URLResolver()

    let perBackendTimeout: TimeInterval = NetTimeouts.backend

    private init() {}

    struct ResolveResult: Sendable {
        let sources: [StreamSource]
        let failed: [String: String]
    }

    func resolveAll(song: Song, quality: QualityLevel) async -> [StreamSource] {
        await resolveResult(song: song, quality: quality).sources
    }

    func resolveResult(song: Song, quality: QualityLevel,
                       timeout: TimeInterval? = nil) async -> ResolveResult {
        let adapters = SourceRegistry.adapters(for: song)
        let limit = timeout ?? perBackendTimeout
        let outcomes = await withTaskGroup(of: (String, StreamSource?, String).self) { group in
            for adapter in adapters {
                group.addTask {
                    do {
                        let src = try await withTimeoutThrowing(limit) {
                            try await adapter.resolve(song: song, quality: quality)
                        }
                        return (adapter.name, src, "")
                    } catch {
                        return (adapter.name, nil, Self.shortError(error))
                    }
                }
            }
            var out: [(String, StreamSource?, String)] = []
            for await o in group { out.append(o) }
            return out
        }
        var sources: [StreamSource] = []
        var failed: [String: String] = [:]
        for (name, src, reason) in outcomes {
            if let src { sources.append(src) } else { failed[name] = reason.isEmpty ? "失败或超时" : reason }
        }
        return ResolveResult(sources: sources, failed: failed)
    }


    static func shortError(_ error: Error) -> String {
        if let api = error as? APIError {
            switch api {
            case .timeout: return "超时"
            case .parse(let m): return "解析失败(\(m.prefix(20)))"
            case .httpStatus(let code): return "HTTP \(code)"
            case .invalidURL: return "URL 无效"
            case .invalidResponse: return "响应无效"
            case .notJSON: return "非 JSON"
            }
        }
        let text = "\(error)"
        if text.contains("timed out") || text.contains("超时") { return "超时" }
        return String(text.prefix(24))
    }


    func resolve(song: Song, quality: QualityLevel) -> AsyncStream<ResolveEvent> {
        AsyncStream { continuation in
            let task = Task {
                let adapters = SourceRegistry.adapters(for: song)
                for a in adapters { continuation.yield(.started(a.name)) }
                let result = await self.resolveResult(song: song, quality: quality)
                for s in result.sources { continuation.yield(.success(s)) }
                for (name, err) in result.failed { continuation.yield(.failed(name, err)) }
                continuation.yield(.finished)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}




enum SourcePicker {

    static func pick(_ sources: [StreamSource], want: QualityLevel) -> StreamSource? {
        guard !sources.isEmpty else { return nil }
        return sources.max { a, b in
            let sa = score(a, want: want)
            let sb = score(b, want: want)
            if sa != sb { return sa < sb }
            return (a.directId ? 1 : 0) < (b.directId ? 1 : 0)
        }
    }

    static func score(_ src: StreamSource, want: QualityLevel) -> Int {
        let fmt = src.format.lowercased()
        let isLosslessFormat = fmt.contains("flac") || fmt.contains("ape") || fmt.contains("wav")
        var base: Int
        switch want {
        case .lossless:
            if src.quality == .lossless && isLosslessFormat { base = 5 }
            else if src.quality == .lossless { base = 4 }
            else if src.quality == .high { base = 2 }
            else if src.quality == .standard { base = 1 }
            else { base = 0 }
        case .high:
            if src.quality == .high && !fmt.contains("m4a") { base = 4 }
            else if src.quality == .high { base = 3 }
            else if src.quality == .lossless { base = 3 }
            else if src.quality == .standard { base = 1 }
            else { base = 0 }
        case .standard:
            base = src.quality == .standard ? 2 : 1
        }
        return base - (src.directId ? 0 : 1)
    }
}






enum SameSongCrossResolver {

    static let maxCandidates = 8
    static let maxExactKeep = 3
    static let totalTimeout: TimeInterval = 45









    struct PlayOutcome: Sendable {
        let source: StreamSource?

        let diagnostic: String
    }


    static func resolve(song: Song, quality: QualityLevel,
                        triedKeys: TriedKeys) async -> StreamSource? {
        await resolveWithDiagnostic(song: song, quality: quality, triedKeys: triedKeys).source
    }


    static func resolveWithDiagnostic(song: Song, quality: QualityLevel,
                                      triedKeys: TriedKeys,
                                      timeout: TimeInterval = totalTimeout) async -> PlayOutcome {
        await withTimeoutOrNil(timeout) {
            let found = await candidateList(
                song: song, quality: quality, triedKeys: triedKeys, forDownload: false)
            let candidates = found.songs
            guard !candidates.isEmpty else {
                return PlayOutcome(source: nil, diagnostic: Self.emptyDiagnostic(found))
            }
            var picked: StreamSource?
            var failures: [String] = []
            for batch in candidates.chunked(3) {
                if picked != nil { break }
                let got = await withTaskGroup(of: (StreamSource?, String).self) { group in
                    for c in batch {
                        group.addTask {
                            let r = await URLResolver.shared.resolveResult(song: c, quality: quality)
                            if let s = SourcePicker.pick(r.sources, want: quality) {
                                return (s.matched(c), "")
                            }
                            let reason = r.failed.map { "\($0.key):\($0.value)" }
                                .joined(separator: "/")
                            return (nil, "\(c.platform.shortName)·"
                                        + (reason.isEmpty ? "无源" : reason))
                        }
                    }
                    var out: [(StreamSource?, String)] = []
                    for await o in group { out.append(o) }
                    return out
                }
                for (s, why) in got {
                    if let s {
                        if picked == nil { picked = s }
                    } else if failures.count < 3 {
                        failures.append(why)
                    }
                }
            }




            if let picked { return PlayOutcome(source: picked, diagnostic: "") }
            return PlayOutcome(source: nil, diagnostic:
                "候选 \(candidates.count) 条（搜索有货），但取流腿全空："
                + failures.joined(separator: "；"))
        } ?? PlayOutcome(source: nil, diagnostic: "跨平台超时（\(Int(timeout))s）")
    }


    static func emptyDiagnostic(_ found: CandidateSet) -> String {
        if found.rawCount == 0 {
            return "搜索引擎一条都没回来（不是身份闸的问题）"
        }
        if found.uploaderSinger {
            return "搜索回来 \(found.rawCount) 条；歌手被判成上传者/频道号，只留歌名一致的，"
                + "被丢掉：" + found.uploaderDropped.joined(separator: "、")
        }
        return "搜索回来 \(found.rawCount) 条，身份闸全丢（样本："
            + found.gateDropped.prefix(3).joined(separator: "、") + "）"
    }

    struct CrossOutcome: Sendable {
        let exact: StreamSource?
        let best: StreamSource?
        let exacts: [StreamSource]

        var failures: [String] = []

        var candidateSummary: String = ""

        var neteaseDebug: String = ""

        var neteaseURL: String = ""

        var neteaseTop: [String] = []

        static let empty = CrossOutcome(exact: nil, best: nil, exacts: [], failures: [])
    }


    struct CandidateSet: Sendable {
        var songs: [Song] = []
        var neteaseDebug: String = ""
        var neteaseURL: String = ""
        var neteaseTop: [String] = []

        var uploaderDropped: [String] = []

        var uploaderSinger: Bool = false

        var rawCount: Int = 0

        var gateDropped: [String] = []
    }


    static func resolveForDownload(song: Song, want: QualityLevel,
                                   triedKeys: TriedKeys) async -> CrossOutcome {
        await withTimeoutOrNil(totalTimeout) {
            let found = await candidateList(
                song: song, quality: want, triedKeys: triedKeys, forDownload: true)
            let candidates = found.songs
            var exact: StreamSource?
            var best: StreamSource?
            var exacts: [StreamSource] = []
            var failures: [String] = []
            let byPlatform = Dictionary(grouping: candidates, by: { $0.platform.shortName })
            let summary = byPlatform.map { "\($0.key)\($0.value.count)" }.sorted().joined(separator: "/")

            for batch in candidates.chunked(3) {
                if exacts.count >= maxExactKeep { break }
                let got = await withTaskGroup(of: (StreamSource?, String).self) { group in
                    for c in batch {
                        group.addTask {
                            let r = await URLResolver.shared.resolveResult(song: c, quality: want, timeout: 18)
                            if let s = SourcePicker.pick(r.sources, want: want) {
                                return (s.matched(c), "")
                            }

                            let reason = r.failed.map { "\($0.key):\($0.value)" }
                                .joined(separator: "/")
                            return (nil, "\(c.platform.shortName)·\(reason.isEmpty ? "无源" : reason)")
                        }
                    }
                    var out: [(StreamSource?, String)] = []
                    for await o in group { out.append(o) }
                    return out
                }
                for (s, reason) in got {
                    if let s {
                        if s.quality == want {
                            if exact == nil { exact = s }
                            if !exacts.contains(where: { $0.url == s.url }) { exacts.append(s) }
                        }
                        if let cur = best {
                            if s.quality.sortOrder > cur.quality.sortOrder { best = s }
                        } else {
                            best = s
                        }
                    } else if !reason.isEmpty, failures.count < 4 {
                        failures.append(reason)
                    }
                }
            }
            return CrossOutcome(exact: exact, best: best, exacts: exacts,
                                failures: failures, candidateSummary: summary,
                                neteaseDebug: found.neteaseDebug,
                                neteaseURL: found.neteaseURL,
                                neteaseTop: found.neteaseTop)
        } ?? .empty
    }

    static func candidateList(song: Song, quality: QualityLevel,
                              triedKeys: TriedKeys, forDownload: Bool) async -> CandidateSet {



        let queries = forDownload
            ? SearchQueryVariants.downloadQueries(name: song.name, singer: song.singer)
            : SearchQueryVariants.queries(name: song.name, singer: song.singer)
        guard let kw = queries.first else { return CandidateSet() }
        var cands: [Song] = []
        let queryLimit = forDownload ? 4 : 2
        for q in queries.prefix(queryLimit) {
            let results = await SearchService.shared.searchAll(
                keyword: q, limit: 30, forDownload: forDownload)
            let flat = results.flatMap { $0.songs }
            cands = flat

            if flat.contains(where: { sameSong(src: song, cand: $0) }) { break }
        }
        var out = CandidateSet()






        if forDownload {
            let lookup = await NeteaseLookup.lookup(keyword: kw, src: song)
            cands.append(contentsOf: lookup.songs)
            out.neteaseDebug = lookup.debug
            out.neteaseURL = lookup.url
            out.neteaseTop = lookup.top
        }




        let uploaderLike = NameMatch.looksLikeUploader(song, among: cands)
        out.uploaderSinger = uploaderLike
        out.rawCount = cands.count
        var droppedByUploader: [String] = []
        var droppedByGate: [String] = []
        cands = cands.filter { cand in
            let kept = sameSong(src: song, cand: cand, uploaderLike: uploaderLike)

            if !kept, uploaderLike, sameSong(src: song, cand: cand),
               droppedByUploader.count < 3 {
                droppedByUploader.append("\(cand.name.prefix(14))|\(cand.durationSec)s")
            }


            if !kept, droppedByGate.count < 3 {
                droppedByGate.append("\(cand.name.prefix(12))/\(cand.singer.prefix(10))/"
                                     + "\(Int(cand.durationSec))s")
            }
            return kept
        }
        out.uploaderDropped = droppedByUploader
        out.gateDropped = droppedByGate

        var seenKeys = Set<String>()
        cands = cands.filter { seenKeys.insert(candKey($0)).inserted }
        cands = cands.filter { !triedKeys.contains(candKey($0)) }











        if forDownload {
            cands.sort { a, b in
                let ia = NameMatch.identityRank(src: song, cand: a)
                let ib = NameMatch.identityRank(src: song, cand: b)
                if ia != ib { return ia < ib }
                let ra = downloadPlatformRank(a.platform, want: quality)
                let rb = downloadPlatformRank(b.platform, want: quality)
                if ra != rb { return ra < rb }
                let ca = StudioPick.isCleanTitle(a.name) && !StudioPick.isLiveAlbum(a.album)
                let cb = StudioPick.isCleanTitle(b.name) && !StudioPick.isLiveAlbum(b.album)
                if ca != cb { return ca && !cb }
                let pa = a.platform == song.platform ? 0 : 1
                let pb = b.platform == song.platform ? 0 : 1
                if pa != pb { return pa < pb }
                let da = abs(a.durationSec - song.durationSec)
                let db = abs(b.durationSec - song.durationSec)
                if da != db { return da < db }
                return StudioPick.studioScore(a) > StudioPick.studioScore(b)
            }
        } else {
            cands.sort { a, b in
                let ia = NameMatch.identityRank(src: song, cand: a)
                let ib = NameMatch.identityRank(src: song, cand: b)
                if ia != ib { return ia < ib }
                let ca = StudioPick.isCleanTitle(a.name) && !StudioPick.isLiveAlbum(a.album)
                let cb = StudioPick.isCleanTitle(b.name) && !StudioPick.isLiveAlbum(b.album)
                if ca != cb { return ca && !cb }
                let pa = a.platform == song.platform ? 0 : 1
                let pb = b.platform == song.platform ? 0 : 1
                if pa != pb { return pa < pb }
                let da = abs(a.durationSec - song.durationSec)
                let db = abs(b.durationSec - song.durationSec)
                if da != db { return da < db }
                return StudioPick.studioScore(a) > StudioPick.studioScore(b)
            }
        }


        var seen = Set<String>()
        var unique: [Song] = []
        for c in cands where seen.insert(candKey(c)).inserted {
            if unique.count >= maxCandidates { break }
            unique.append(c)
        }
        for c in unique { triedKeys.insert(candKey(c)) }
        out.songs = unique
        return out
    }

    static func candKey(_ s: Song) -> String { "\(s.platform.rawValue)_\(s.platformID)" }


    static func tierCapable(_ platform: MusicPlatform, want: QualityLevel) -> Bool {
        want == .lossless ? true : platform == .netease
    }









    static func downloadPlatformRank(_ platform: MusicPlatform, want: QualityLevel) -> Int {
        switch want {
        case .lossless:
            switch platform {
            case .netease: return 0
            case .kuwo: return 1
            case .kugou: return 2
            case .qq: return 3

            case .local: return 99
            }
        case .high, .standard:
            switch platform {
            case .netease: return 0
            case .kugou: return 1
            case .kuwo: return 2
            case .qq: return 3

            case .local: return 99
            }
        }
    }






    static func sameSong(src: Song, cand: Song) -> Bool {
        NameMatch.sameRecording(src: src, cand: cand)
    }













    static func sameSong(src: Song, cand: Song, uploaderLike: Bool) -> Bool {
        guard sameSong(src: src, cand: cand) else { return false }
        guard uploaderLike else { return true }





        return NameMatch.identityKey(src.name) == NameMatch.identityKey(cand.name)
    }
}












enum DownloadResolver {


    struct Score: Sendable, Comparable {






        var identity: Int = 0

        let tier: Int

        let version: Int

        let duration: Int

        let reliable: Int

        let ms: Int

        static func < (a: Score, b: Score) -> Bool {
            if a.identity != b.identity { return a.identity > b.identity }
            if a.tier != b.tier { return a.tier < b.tier }
            if a.version != b.version { return a.version < b.version }
            if a.duration != b.duration { return a.duration < b.duration }
            if a.reliable != b.reliable { return a.reliable < b.reliable }
            return a.ms > b.ms
        }


        var short: String {
            "\(identity == 9 ? "错歌" : "id\(identity)")/\(tier)/\(version)/\(duration)/\(reliable)"
        }
    }

    struct Candidate: Sendable {
        let song: Song
        let source: StreamSource
        let elapsedMs: Int
        let score: Score
    }

    struct Plan: Sendable {
        let want: QualityLevel

        let picked: Candidate?

        let ranked: [Candidate]

        let fallback: StreamSource?
        let switched: Bool
        let notes: [String]
        let debug: [String]

        var exact: [StreamSource] { picked.map { [$0.source] } ?? [] }
        var empty: Bool { picked == nil && fallback == nil }
        var fallbackReason: String {
            let best = fallback?.quality.displayName ?? "—"
            let kbps = fallback?.kbps ?? 0
            return kbps > 0 ? "没有\(want.displayName)，只能给\(best)（实测 \(kbps)k）"
                            : "没有\(want.displayName)，只能给\(best)"
        }
    }










    static func fallbackPreference(_ want: QualityLevel) -> [QualityLevel] {
        switch want {
        case .lossless: return [.high, .standard]
        case .high: return [.standard, .lossless]
        case .standard: return [.high, .lossless]
        }
    }


    static let collectDeadline: TimeInterval = 15


    static let playWindow: TimeInterval = 1.8



    static func plan(song: Song, want: QualityLevel,
                     deadline: TimeInterval = collectDeadline) async -> Plan {
        let start = Date()
        var notes: [String] = []
        var debug: [String] = []
        debug.append("源曲 \(song.name) | \(song.singer) | \(song.durationSec)s | \(song.platform.shortName) | id=\(song.platformID)")





        let primaryList = primaryJobs(for: song)
        let cooling = primaryList.filter { BackendHealth.shared.isCoolingDown($0.adapter.name) }
            .map(\.adapter.name)
        if !cooling.isEmpty {
            debug.append("冷却中：\(cooling.joined(separator: "/"))")
        }
        async let primaryTask = collect(jobs: primaryList, want: want, deadline: deadline)
        let found = await SameSongCrossResolver.candidateList(
            song: song, quality: want, triedKeys: TriedKeys(), forDownload: true)
        let left = max(4, deadline - Date().timeIntervalSince(start))
        async let crossTask = collect(jobs: crossJobs(for: found.songs), want: want, deadline: left)
        let primary = await primaryTask
        let cross = await crossTask


        var gated: [RawCandidate] = []
        var gateDropped: [String] = []
        for r in primary + cross {
            if r.song.id == song.id { gated.append(r); continue }
            if NameMatch.sameRecording(src: song, cand: r.song) {
                gated.append(r)
            } else if gateDropped.count < 3 {
                gateDropped.append("\(r.song.name.prefix(14))|\(r.song.singer.prefix(8))|\(r.song.durationSec)s")
            }
        }


        var byURL: [String: Candidate] = [:]
        for r in gated {
            let c = Candidate(song: r.song, source: r.source, elapsedMs: r.elapsedMs,
                              score: score(of: r.source, song: r.song, ref: song, ms: r.elapsedMs))
            if let old = byURL[r.source.url], old.score >= c.score { continue }
            byURL[r.source.url] = c
        }
        let ranked = byURL.values.sorted { $0.score > $1.score }


        debug.append("候选 \(ranked.count) 条" + (gateDropped.isEmpty ? "" : "（身份闸淘汰 \(gateDropped.count)+：\(gateDropped.joined(separator: "；"))）"))
        for (i, c) in ranked.prefix(6).enumerated() {
            debug.append("第\(i + 1)名 \(c.source.backendName) \(c.source.format.uppercased()) \(c.source.kbps)kbps \(c.source.totalBytes)B 分[\(c.score.short)] \(c.source.quality.displayName)")
        }

        if found.uploaderSinger {
            debug.append("歌手认作频道号/上传者 → 只认歌名一致"
                + (found.uploaderDropped.isEmpty
                   ? "（本轮没有因此被挡的候选）"
                   : "，挡掉 \(found.uploaderDropped.count)+：\(found.uploaderDropped.joined(separator: "；"))"))
        }
        if !found.neteaseURL.isEmpty {
            debug.append("网易URL \(found.neteaseURL)")
            debug.append("网易响应 \(found.neteaseTop.isEmpty ? "（0 条）" : found.neteaseTop.joined(separator: " / "))")
        }


        var picked: Candidate?
        var pickedRank = 0
        var fallback: StreamSource?
        var fallbackRank = 0
        var passing: [(rank: Int, candidate: Candidate)] = []
        for (i, c) in ranked.enumerated() {


            if DownloadRejections.isRejected(c.source, song: song) {
                debug.append("第\(i + 1)名 已判死（\(c.source.backendName) "
                             + "\(c.source.kbps)kbps）：下过、不是这首歌")
                continue
            }




            let v = DownloadPreflight.check(c.source, want: c.source.quality,
                                            durationSec: song.durationSec)
            if !v.ok {
                debug.append("第\(i + 1)名 校验不过：\(v.reason)")
                continue
            }
            passing.append((i + 1, c))
            if picked == nil, c.source.quality == want { picked = c; pickedRank = i + 1 }
        }




        if picked == nil {
            for level in fallbackPreference(want) {
                if let hit = passing.first(where: { $0.candidate.source.quality == level }) {
                    fallback = hit.candidate.source
                    fallbackRank = hit.rank
                    break
                }
            }

            if fallback == nil, let first = passing.first {
                fallback = first.candidate.source
                fallbackRank = first.rank
            }
        }

        if let p = picked {
            debug.append("选中 第\(pickedRank)名（校验通过）")
            notes.append("第\(pickedRank)/\(ranked.count)名 \(p.source.backendName)")
        } else if !ranked.isEmpty {
            debug.append("没有\(want.displayName) → 兜底 第\(fallbackRank)名 \(fallback?.quality.displayName ?? "—")")
            notes.append("无目标档，兜底第\(fallbackRank)/\(ranked.count)名")
        } else {
            debug.append("没有可用候选")
        }

        let switched = picked.map { $0.source.platform != song.platform } ?? false
        return Plan(want: want, picked: picked, ranked: ranked, fallback: fallback,
                    switched: switched, notes: notes, debug: debug)
    }





    static func quickPick(song: Song, want: QualityLevel,
                          window: TimeInterval = playWindow) async -> Candidate? {
        let raw = await collect(jobs: primaryJobs(for: song), want: want, deadline: window)
        guard !raw.isEmpty else { return nil }
        return raw
            .map { r in
                Candidate(song: r.song, source: r.source, elapsedMs: r.elapsedMs,
                          score: score(of: r.source, song: r.song, ref: song, ms: r.elapsedMs))
            }
            .max { $0.score < $1.score }
    }

















    static func hasAvailableBackend(for song: Song) -> Bool {
        primaryJobs(for: song).contains { !BackendHealth.shared.isCoolingDown($0.adapter.name) }
    }


    static func firstPlayable(song: Song, want: QualityLevel,
                              deadline: TimeInterval = NetTimeouts.firstPlayable,
                              allowLossless: Bool = false) async -> Candidate? {

        let jobs = primaryJobs(for: song).filter {
            !BackendHealth.shared.isCoolingDown($0.adapter.name)
        }
        guard !jobs.isEmpty else { return nil }
        return await withTaskGroup(of: Candidate?.self) { group in
            for job in jobs {
                group.addTask {
                    let t0 = Date()
                    guard let src = await withTimeoutOrNil(deadline, {
                        try await job.adapter.resolve(song: job.song, quality: want)
                    }) else { return nil }

                    if job.song.id != song.id, !NameMatch.sameRecording(src: song, cand: job.song) {
                        return nil
                    }

                    guard PlaybackQualityRules.isUsable(src, songDurationSec: song.durationSec,
                                                         allowLossless: allowLossless) else {
                        return nil
                    }
                    let ms = Int(Date().timeIntervalSince(t0) * 1000)
                    return Candidate(song: job.song, source: src.matched(job.song), elapsedMs: ms,
                                     score: score(of: src, song: job.song, ref: song, ms: ms))
                }
            }
            for await c in group {
                if let c {
                    group.cancelAll()
                    return c
                }
            }
            return nil
        }
    }











    struct GateResult: Sendable {

        let reason: String?

        let headHash: String?
        let totalBytes: Int64

        let verified: Bool

        let durationSec: Double?

        static func pass(headHash: String?, totalBytes: Int64, verified: Bool,
                         durationSec: Double? = nil) -> GateResult {
            GateResult(reason: nil, headHash: headHash, totalBytes: totalBytes,
                       verified: verified, durationSec: durationSec)
        }

        static func reject(_ reason: String) -> GateResult {
            GateResult(reason: reason, headHash: nil, totalBytes: 0,
                       verified: false, durationSec: nil)
        }
    }


    struct Resolved: Sendable {
        let source: StreamSource
        let gate: GateResult
    }


    typealias Validator = (StreamSource) async -> GateResult







    static func firstValidated(song: Song, want: QualityLevel,
                               allowLossless: Bool = false,
                               budget: TimeInterval = NetTimeouts.standard,
                               validate: @escaping Validator,
                               log: ((String) -> Void)? = nil) async -> Resolved? {
        let jobs = primaryJobs(for: song).filter {
            !BackendHealth.shared.isCoolingDown($0.adapter.name)
        }
        guard !jobs.isEmpty else { return nil }

        enum Step: Sendable {
            case hit(Resolved)
            case miss(String)
            case wake
        }

        return await withTaskGroup(of: Step.self) { group in
            for job in jobs {
                group.addTask {
                    let t0 = Date()



                    let src: StreamSource
                    do {
                        src = try await withTimeoutThrowing(budget) {
                            try await job.adapter.resolve(song: job.song, quality: want)
                        }
                    } catch {
                        let ms = Int(Date().timeIntervalSince(t0) * 1000)
                        if (error as? APIError) == APIError.timeout {
                            return .miss("\(job.adapter.name) 超时 \(ms)ms")
                        }
                        return .miss("\(job.adapter.name) 失败 \(ms)ms："
                                     + URLResolver.shortError(error))
                    }
                    if job.song.id != song.id, !NameMatch.sameRecording(src: song, cand: job.song) {
                        return .miss("\(job.adapter.name) 身份不符")
                    }
                    guard PlaybackQualityRules.isUsable(src, songDurationSec: song.durationSec,
                                                        allowLossless: allowLossless) else {
                        return .miss("\(job.adapter.name) 不可用（档位/加密/占位）")
                    }
                    let matched = src.matched(job.song)
                    let gate = await validate(matched)
                    if let reason = gate.reason {
                        return .miss("\(job.adapter.name) \(reason)")
                    }
                    return .hit(Resolved(source: matched, gate: gate))
                }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.2, budget) * 1_000_000_000))
                return .wake
            }

            var misses: [String] = []
            var outstanding = jobs.count
            for await step in group {
                switch step {
                case .hit(let hit):
                    group.cancelAll()
                    return hit
                case .miss(let why):
                    outstanding -= 1
                    misses.append(why)
                    log?(why)

                    if outstanding == 0 {
                        group.cancelAll()
                        return nil
                    }
                case .wake:
                    group.cancelAll()
                    if !misses.isEmpty { log?("预算到点，已被拒：" + misses.prefix(3).joined(separator: "｜")) }
                    return nil
                }
            }
            return nil
        }
    }


    static func bestValidated(song: Song, want: QualityLevel,
                              allowLossless: Bool = false,
                              budget: TimeInterval = NetTimeouts.standard,
                              validate: @escaping Validator,
                              log: ((String) -> Void)? = nil) async -> Resolved? {
        let jobs = primaryJobs(for: song).filter {
            !BackendHealth.shared.isCoolingDown($0.adapter.name)
        }
        guard !jobs.isEmpty else { return nil }

        enum Step: Sendable {
            case hit(Resolved)
            case miss(String)
            case wake
        }

        return await withTaskGroup(of: Step.self) { group in
            for job in jobs {
                group.addTask {
                    guard let src = await withTimeoutOrNil(budget, {
                        try await job.adapter.resolve(song: job.song, quality: want)
                    }) else { return .miss("\(job.adapter.name) 超时/失败") }
                    if job.song.id != song.id, !NameMatch.sameRecording(src: song, cand: job.song) {
                        return .miss("\(job.adapter.name) 身份不符")
                    }
                    guard PlaybackQualityRules.isUsable(src, songDurationSec: song.durationSec,
                                                        allowLossless: allowLossless) else {
                        return .miss("\(job.adapter.name) 不可用")
                    }
                    let matched = src.matched(job.song)
                    let gate = await validate(matched)
                    if let reason = gate.reason {
                        return .miss("\(job.adapter.name) \(reason)")
                    }
                    return .hit(Resolved(source: matched, gate: gate))
                }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.2, budget) * 1_000_000_000))
                return .wake
            }

            var best: Resolved?
            var outstanding = jobs.count
            for await step in group {
                switch step {
                case .hit(let hit):
                    outstanding -= 1
                    if best == nil || isBetter(hit.source, than: best?.source) {
                        best = hit
                    }
                case .miss(let why):
                    outstanding -= 1
                    log?(why)
                case .wake:
                    group.cancelAll()
                    return best
                }
                if outstanding == 0 {
                    group.cancelAll()
                    return best
                }
            }
            return best
        }
    }







    static let startWindow: TimeInterval = 2.6



    static let startLowTierGrace: TimeInterval = 1.2


    static let startGoodEnoughTier = 700





    static func bestForStart(_ candidates: [Candidate]) -> Candidate? {
        candidates.max { a, b in
            if a.score.tier != b.score.tier { return a.score.tier < b.score.tier }
            if a.source.kbps != b.source.kbps { return a.source.kbps < b.source.kbps }
            return a.elapsedMs > b.elapsedMs
        }
    }













    static func startPick(song: Song, want: QualityLevel,
                          window: TimeInterval = startWindow,
                          lowTierGrace: TimeInterval = startLowTierGrace) async -> Candidate? {
        let jobs = primaryJobs(for: song).filter {
            !BackendHealth.shared.isCoolingDown($0.adapter.name)
        }
        guard !jobs.isEmpty else { return nil }
        let start = Date()
        let hardDeadline = window + max(0, lowTierGrace)


        enum Step: Sendable { case candidate(Candidate), jobFailed, wake }

        return await withTaskGroup(of: Step.self) { group in
            for job in jobs {
                group.addTask {

                    let left = max(0.5, hardDeadline - Date().timeIntervalSince(start))
                    let t0 = Date()
                    guard let src = await withTimeoutOrNil(left, {
                        try await job.adapter.resolve(song: job.song, quality: want)
                    }) else { return .jobFailed }

                    if job.song.id != song.id, !NameMatch.sameRecording(src: song, cand: job.song) {
                        return .jobFailed
                    }
                    guard PlaybackQualityRules.isUsable(src, songDurationSec: song.durationSec) else {
                        return .jobFailed
                    }
                    let ms = Int(Date().timeIntervalSince(t0) * 1000)
                    return .candidate(Candidate(song: job.song, source: src.matched(job.song),
                                                elapsedMs: ms,
                                                score: score(of: src, song: job.song, ref: song, ms: ms)))
                }
            }

            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.1, window) * 1_000_000_000))
                return .wake
            }

            var best: Candidate?
            var outstanding = jobs.count
            var graceGranted = false
            for await step in group {
                switch step {
                case .candidate(let c):
                    outstanding -= 1
                    if let b = best {
                        if c.score.tier > b.score.tier
                            || (c.score.tier == b.score.tier && c.source.kbps > b.source.kbps) {
                            best = c
                        }
                    } else {
                        best = c
                    }

                    if let b = best, b.score.tier >= startGoodEnoughTier {
                        group.cancelAll()
                        return b
                    }

                    if outstanding == 0 {
                        group.cancelAll()
                        return best
                    }
                case .jobFailed:
                    outstanding -= 1
                    if outstanding == 0 {
                        group.cancelAll()
                        return best
                    }
                case .wake:
                    let elapsed = Date().timeIntervalSince(start)

                    if best == nil {
                        group.cancelAll()
                        return nil
                    }
                    if !graceGranted, elapsed < window + 0.05 {

                        graceGranted = true
                        continue
                    }
                    group.cancelAll()
                    return best
                }
            }
            return best
        }
    }


    static func isBetter(_ a: StreamSource, than b: StreamSource?) -> Bool {
        guard let b else { return true }
        if tierOf(a) != tierOf(b) { return tierOf(a) > tierOf(b) }
        return a.kbps > b.kbps + 50
    }


    static func tierOf(_ s: StreamSource) -> Int {
        if s.format == "flac" || s.format == "wav" || s.kbps >= 800 { return 1000 }
        if s.kbps >= 300 { return 700 }
        if s.kbps >= 240 { return 500 }
        return 200
    }



    static func isExact(_ src: StreamSource, want: QualityLevel, durationSec: Int) -> Bool {
        if durationSec <= 0 || src.kbps <= 0 { return src.quality == want }
        return QualityFacts.matches(want, container: src.format, kbps: src.kbps)
    }




    static func backendTrust(_ name: String) -> Int {
        if name.contains("妖狐") { return 20 }
        if name.contains("酷狗官方") { return 20 }
        return 0
    }

    static func score(of src: StreamSource, song: Song, ref: Song, ms: Int) -> Score {
        let version: Int
        let refVer = NameMatch.versionClass(ref.name)
        let candVer = NameMatch.versionClass(song.name)
        if candVer.isEmpty { version = 300 }
        else if candVer == refVer { version = 200 }
        else { version = 100 }

        let diff = abs(song.durationSec - ref.durationSec)
        let duration = max(0, 100 - diff * 10)

        var reliable = 0
        if src.totalBytes > 0 { reliable += 40 }
        if src.kbps > 0 { reliable += 30 }
        if src.rangeOK == true { reliable += 20 }
        reliable += backendTrust(src.backendName)

        return Score(identity: NameMatch.identityRank(src: ref, cand: song),
                     tier: tierOf(src), version: version, duration: duration,
                     reliable: reliable, ms: ms)
    }



    private struct Job: Sendable {
        let song: Song
        let adapter: StreamSourceAdapter
    }

    private struct RawCandidate: Sendable {
        let song: Song
        let source: StreamSource
        let elapsedMs: Int
    }


    private static func primaryJobs(for song: Song) -> [Job] {
        var jobs = SourceRegistry.adapters(for: song).map { Job(song: song, adapter: $0) }
        if song.platform != .kuwo { jobs.append(Job(song: song, adapter: YaohuKuwoAdapter())) }
        return jobs
    }


    private static func crossJobs(for cands: [Song]) -> [Job] {
        var jobs: [Job] = []
        var seen = Set<String>()
        for c in cands {
            let key = "\(c.platform.rawValue)_\(c.platformID)"
            guard seen.insert(key).inserted else { continue }
            for a in SourceRegistry.adapters(for: c) { jobs.append(Job(song: c, adapter: a)) }
        }
        return jobs
    }


    private static func collect(jobs: [Job], want: QualityLevel,
                                deadline: TimeInterval) async -> [RawCandidate] {

        let live = jobs.filter { !BackendHealth.shared.isCoolingDown($0.adapter.name) }
        guard !live.isEmpty else { return [] }
        let start = Date()
        return await withTaskGroup(of: RawCandidate?.self) { group in
            for job in live {
                group.addTask {
                    let left = max(1, deadline - Date().timeIntervalSince(start))
                    let t0 = Date()
                    let src = await withTimeoutOrNil(left) {
                        try await job.adapter.resolve(song: job.song, quality: want)
                    }
                    guard let src else { return nil }
                    return RawCandidate(song: job.song, source: src.matched(job.song),
                                        elapsedMs: Int(Date().timeIntervalSince(t0) * 1000))
                }
            }
            var out: [RawCandidate] = []
            for await r in group { if let r { out.append(r) } }
            return out
        }
    }
}





enum DownloadPreflight {

    struct Verdict: Sendable {
        let ok: Bool
        let reason: String
    }

    static func check(_ src: StreamSource, want: QualityLevel, durationSec: Int) -> Verdict {
        if src.url.isEmpty { return Verdict(ok: false, reason: "没有 URL") }
        if src.totalBytes <= 0 {
            return Verdict(ok: false, reason: "拿不到体积（Content-Length / Content-Range 都缺）")
        }


        let ext = (src.url as NSString).pathExtension.lowercased()
        if ext == "flac" && src.format != "flac" {
            return Verdict(ok: false, reason: "后缀 .flac 但实测容器是 \(src.format)")
        }

        if want == .lossless {
            if src.totalBytes < 3_000_000 {
                return Verdict(ok: false, reason: "体积只有 \(src.totalBytes / 1_048_576)MB，不可能是无损")
            }
            if durationSec >= 120 && src.totalBytes < 15_000_000 {
                return Verdict(ok: false,
                               reason: "无损只有 \(src.totalBytes / 1_048_576)MB（\(durationSec)s 的歌应 ≥15MB）")
            }
            let isLosslessContainer = src.format == "flac" || src.format == "wav"
            if !isLosslessContainer && src.kbps < 800 {
                return Verdict(ok: false, reason: "档位不成立：容器 \(src.format) / \(src.kbps)kbps")
            }
        }

        if src.kbps <= 0 && src.format != "flac" && src.format != "wav" {
            return Verdict(ok: false, reason: "算不出码率，无法确认档位")
        }

        return Verdict(ok: true, reason: "")
    }
}



extension Array {

    func chunked(_ size: Int) -> [[Element]] {
        guard size > 0 else { return isEmpty ? [] : [self] }
        var out: [[Element]] = []
        var i = 0
        while i < count {
            out.append(Array(self[i..<Swift.min(i + size, count)]))
            i += size
        }
        return out
    }
}

extension QualityLevel {

    var sortOrder: Int {
        switch self {
        case .standard: return 0
        case .high: return 1
        case .lossless: return 2
        }
    }
}
