import Foundation








enum NameMatch {

    private static let bracket = Pattern.make("（[^）]*）|\\([^)]*\\)|\\[[^\\]]*\\]|【[^】]*】")

    private static let punct = Pattern.make("[\\s·・\\-—_.,，、'\"“”‘’!！?？:：/\\\\&*+|]")

    private static let singerSep = Pattern.make("[/&、,，|\\\\\\s]+")


    static func normTitle(_ raw: String) -> String {







        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
            .lowercased()
        s = bracket.stringByReplacingMatches(in: s, range: full(s), withTemplate: "")
        s = punct.stringByReplacingMatches(in: s, range: full(s), withTemplate: "")
        return s
    }









    static func identityKey(_ raw: String) -> String { FavoriteRules.titleKey(raw) }

    static func titleMatches(_ a: String, _ b: String) -> Bool {
        let x = identityKey(a)
        let y = identityKey(b)
        if !x.isEmpty, !y.isEmpty {
            if x == y { return true }
            return abs(x.count - y.count) <= 6 && (x.contains(y) || y.contains(x))
        }

        let nx = normTitle(a)
        let ny = normTitle(b)
        if nx.isEmpty || ny.isEmpty { return false }
        if nx == ny { return true }
        return abs(nx.count - ny.count) <= 6 && (nx.contains(ny) || ny.contains(nx))
    }


    static func singerTokens(_ raw: String) -> Set<String> {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased()
        s = bracket.stringByReplacingMatches(in: s, range: full(s), withTemplate: "")
        let parts = singerSep.stringByReplacingMatches(in: s, range: full(s), withTemplate: "\u{1}")
            .split(separator: "\u{1}", omittingEmptySubsequences: true)
            .map(String.init)
        var out = Set<String>()
        for p in parts {
            let cleaned = punct.stringByReplacingMatches(in: p, range: full(p), withTemplate: "")
            if !cleaned.isEmpty { out.insert(cleaned) }
        }
        return out
    }


    static func singerMatches(_ a: String, _ b: String) -> Bool {
        let ta = singerTokens(a)
        let tb = singerTokens(b)
        if ta.isEmpty || tb.isEmpty { return true }
        if !ta.isDisjoint(with: tb) { return true }

        let sa = ta.joined()
        let sb = tb.joined()
        return sa.contains(sb) || sb.contains(sa)
    }

















    static let maxDurationDiffSec = 4


    private static let variantASCII = Pattern.make(
        "(?<![a-z0-9])(live|inst|instrumental|remix|dj|cover|ktv|karaoke|acoustic|unplugged)(?![a-z0-9])",
        options: [.caseInsensitive])








    private static let variantCJK: [(cls: String, words: [String])] = [
        ("live", ["现场", "演唱会", "音乐会", "春晚", "晚会", "颁奖", "综艺"]),
        ("inst", ["伴奏", "消音", "纯音乐", "钢琴", "吉他", "古筝", "童声", "八音盒", "学唱"]),
        ("remix", ["电音", "咚鼓", "混音", "重制", "串烧"]),
        ("dj", ["dj版"]),
        ("cover", ["翻唱"]),
        ("clip", ["片段", "剪辑", "加速", "降速", "慢速"]),
        ("lang", ["粤语版", "国语版", "日语版", "韩语版", "英语版",
                  "男声版", "女声版", "男版", "女版", "男声", "女声"]),
        ("duet", ["合唱版", "对唱"]),
        ("quality", ["高品质", "高音质", "高保真", "至臻", "母带"]),
    ]


    static func versionClass(_ title: String) -> Set<String> {
        let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased()
        guard !s.isEmpty else { return [] }
        var out = Set<String>()
        let range = full(s)
        for m in variantASCII.matches(in: s, range: range) {
            guard let r = Range(m.range, in: s) else { continue }
            let word = String(s[r])
            out.insert(word == "instrumental" ? "inst" : word)
        }
        for group in variantCJK where group.words.contains(where: { s.contains($0) }) {
            out.insert(group.cls)
        }
        return out
    }


    static func sameRecording(src: Song, cand: Song) -> Bool {
        if src.platform == cand.platform && src.platformID == cand.platformID { return false }


        let srcVer = versionClass(src.name)
        let candVer = versionClass(cand.name)
        if !candVer.isSubset(of: srcVer) { return false }






        let srcSingers = singerTokens(src.singer)
        let candSingers = singerTokens(cand.singer)
        if !candSingers.isEmpty {
            let hint = SearchQueryVariants.artistHint(from: src.name)
            let viaHint = hint.map { singerMatches($0, cand.singer) } ?? false



            guard singerMatches(src.singer, cand.singer) || viaHint
                    || singerMismatchBridgedByTitle(src: src, cand: cand) else { return false }
        } else if srcSingers.isEmpty {

            return titleEvidence(src: src, cand: cand, requireDuration: false) != nil
        }


        guard let evidence = titleEvidence(src: src, cand: cand) else { return false }


        let sd = src.durationSec
        let cd = cand.durationSec
        if sd > 0 && cd > 0 {
            let diff = abs(sd - cd)

            if evidence == .albumDuration { return Double(diff) <= albumDurationToleranceSec }
            return diff <= maxDurationDiffSec
        }

        return evidence != .albumDuration
    }













    static let albumDurationToleranceSec: Double = 1.0


    enum TitleEvidence: Int, Comparable, Sendable {

        case exact = 0

        case contained = 1

        case similar = 2

        case albumDuration = 3

        static func < (a: TitleEvidence, b: TitleEvidence) -> Bool { a.rawValue < b.rawValue }
    }






    static func titleEvidence(_ a: String, _ b: String) -> TitleEvidence? {


        let x = identityKey(a)
        let y = identityKey(b)
        let nx = x.isEmpty ? normTitle(a) : x
        let ny = y.isEmpty ? normTitle(b) : y
        if !nx.isEmpty, !ny.isEmpty {
            if nx == ny { return .exact }
            let shorter = nx.count <= ny.count ? nx : ny
            let longer = nx.count <= ny.count ? ny : nx
            if shorter.count >= 4, longer.contains(shorter) { return .contained }
        }
        if !x.isEmpty, !y.isEmpty,
           FavoriteRules.titleSimilarity(x, y) >= FavoriteRules.titleSimilarityFloor {
            return .similar
        }
        return nil
    }




    static func titleEvidence(src: Song, cand: Song,
                              requireDuration: Bool = true) -> TitleEvidence? {
        if let e = titleEvidence(src.name, cand.name) { return e }

        guard requireDuration else { return nil }
        guard src.durationSec > 0, cand.durationSec > 0,
              Double(abs(src.durationSec - cand.durationSec)) <= albumDurationToleranceSec,
              albumMatches(src.album, cand.album) else { return nil }
        return .albumDuration
    }









    static func identityRank(src: Song, cand: Song) -> Int {
        if src.platform == cand.platform && src.platformID == cand.platformID { return 1 }
        guard let e = titleEvidence(src: src, cand: cand) else { return 9 }
        switch e {
        case .exact: return 1
        case .contained, .similar: return 2
        case .albumDuration: return 3
        }
    }



    static func albumMatches(_ a: String, _ b: String) -> Bool {
        func norm(_ raw: String) -> String {
            var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .precomposedStringWithCanonicalMapping
                .lowercased()
            s = punct.stringByReplacingMatches(in: s, range: full(s), withTemplate: "")
            return s.replacingOccurrences(of: " ", with: "")
        }
        let x = norm(a)
        let y = norm(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        let shorter = x.count <= y.count ? x : y
        let longer = x.count <= y.count ? y : x
        return shorter.count >= 3 && longer.contains(shorter)
    }




















    static func singerMismatchBridgedByTitle(src: Song, cand: Song) -> Bool {

        guard !singerMatches(src.singer, cand.singer) else { return false }

        let keyA = identityKey(src.name)
        let keyB = identityKey(cand.name)
        guard !keyA.isEmpty, keyA == keyB else { return false }

        return albumMatches(src.album, cand.album)
    }











    static func cacheIdentityOK(displayed: Song,
                                matchedName: String?, matchedSinger: String?,
                                matchedDurationSec: Double?, measuredDurationSec: Double?) -> Bool {
        let name = matchedName ?? ""
        guard !name.isEmpty else { return false }
        let candDuration = measuredDurationSec ?? matchedDurationSec ?? displayed.duration
        let cand = Song.make(platform: displayed.platform,
                             platformID: matchedPlatformIDPlaceholder(name),
                             name: name, singer: matchedSinger ?? displayed.singer,
                             album: displayed.album, duration: candDuration, picURL: nil)
        guard let evidence = titleEvidence(src: displayed, cand: cand) else { return false }
        if let measured = measuredDurationSec, measured > 1, displayed.duration >= 60,
           abs(measured - displayed.duration) > cacheDurationToleranceSec { return false }
        if let d = matchedDurationSec, d > 1, displayed.duration >= 60,
           abs(d - displayed.duration) > Double(maxDurationDiffSec) { return false }
        if evidence == .albumDuration, let d = matchedDurationSec, d > 1,
           abs(d - displayed.duration) > albumDurationToleranceSec { return false }
        return true
    }


    private static func matchedPlatformIDPlaceholder(_ name: String) -> String {
        "cache:" + name
    }


    static let cacheDurationToleranceSec: Double = 1.5


















    static func looksLikeUploader(_ src: Song, among pool: [Song],
                                  minDistinctTitles: Int = 3) -> Bool {
        var titles = Set<String>()
        for c in pool where c.id != src.id {
            guard singerMatches(src.singer, c.singer) else { continue }

            if titleMatches(src.name, c.name) { return false }
            let key = normTitle(c.name)
            if key.isEmpty { continue }
            titles.insert(key)
            if titles.count >= minDistinctTitles { return true }
        }
        return false
    }



    static func primarySinger(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        s = bracket.stringByReplacingMatches(in: s, range: full(s), withTemplate: "")
        let head = s.split(whereSeparator: { "/&、,，;； ".contains($0) }).first.map(String.init) ?? ""
        return head.trimmingCharacters(in: .whitespacesAndNewlines)
    }






    static func yaohuSearchKey(name: String, singer: String) -> String {
        let core = StudioPick.coreName(name)
        let artist = primarySinger(singer)
        let key = (core + artist).trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { return key }
        return (name + singer).trimmingCharacters(in: .whitespacesAndNewlines)
    }


    static func yaohuTitle(_ raw: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "–", with: "-")
        let head = normalized.split(whereSeparator: { $0 == "-" || $0 == "*" }).first.map(String.init)
        return (head ?? raw).trimmingCharacters(in: .whitespacesAndNewlines)
    }



    private static func full(_ s: String) -> NSRange {
        NSRange(s.startIndex..<s.endIndex, in: s)
    }
}






















enum FavoriteObservation {





    static func cached(_ answer: Bool?, favoritesCount: Int) -> Bool? {
        guard favoritesCount > 0 else { return nil }
        return answer
    }
}

enum FavoriteRules {






    static func isSameRecording(_ a: Song, _ b: Song) -> Bool {
        if a.id == b.id { return true }


        if NameMatch.versionClass(a.name) != NameMatch.versionClass(b.name) { return false }


        let sa = NameMatch.singerTokens(a.singer)
        let sb = NameMatch.singerTokens(b.singer)
        if !sa.isEmpty && !sb.isEmpty {
            guard NameMatch.singerMatches(a.singer, b.singer) else { return false }
        }




        let titleVerdict = titlesLookSame(a, b)
        guard titleVerdict.same else { return false }



        if titleVerdict.containment {
            let albA = titleKey(a.album)
            let albB = titleKey(b.album)
            if !albA.isEmpty && !albB.isEmpty && albA != albB { return false }
        }


        let da = a.durationSec
        let db = b.durationSec
        if da > 0 && db > 0 {
            let diff = abs(da - db)
            if titleVerdict.exact || titleVerdict.containment {
                return diff <= NameMatch.maxDurationDiffSec
            }
            return diff <= 2
        }

        return titleVerdict.exact || titleVerdict.containment
            || titleVerdict.similarity >= 0.9
    }




    static func titleKey(_ name: String) -> String {
        let simplified = TradToSimpMap.toSimplified(name)
        let core = NameMatch.normTitle(simplified).lowercased()
        return String(core.filter { $0.isLetter || $0.isNumber })
    }





    static func titleSimilarity(_ a: String, _ b: String) -> Double {
        if a.isEmpty || b.isEmpty { return 0 }
        let x = Array(a)
        let y = Array(b)
        var prev = [Int](repeating: 0, count: y.count + 1)
        var cur = prev
        for i in 1...x.count {
            cur[0] = 0
            for j in 1...y.count {
                cur[j] = (x[i - 1] == y[j - 1]) ? prev[j - 1] + 1 : max(prev[j], cur[j - 1])
            }
            swap(&prev, &cur)
        }
        return Double(prev[y.count]) / Double(max(x.count, y.count))
    }



    static let titleSimilarityFloor = 0.75



    static let containmentMinLength = 4


    static let containmentMinExtra = 3









    static func titlesLookSame(_ a: Song, _ b: Song)
    -> (same: Bool, exact: Bool, similarity: Double, containment: Bool) {
        let ka = titleKey(a.name)
        let kb = titleKey(b.name)
        if !ka.isEmpty && ka == kb { return (true, true, 1, false) }
        let short = min(ka.count, kb.count)
        guard short >= 3 else { return (false, false, 0, false) }
        let sim = titleSimilarity(ka, kb)

        if short >= containmentMinLength {
            let pair = ka.count >= kb.count ? (long: ka, short: kb) : (long: kb, short: ka)
            let extra = pair.long.count - pair.short.count
            if extra >= containmentMinExtra,
               pair.long.hasPrefix(pair.short) || pair.long.contains(pair.short) {
                return (true, false, sim, true)
            }
        }
        return (sim >= titleSimilarityFloor, false, sim, false)
    }


    static func duplicateIndex(of song: Song, in list: [Song]) -> Int? {
        list.firstIndex { isSameRecording($0, song) }
    }





    static func merge(existing: Song, incoming: Song) -> Song {
        let pic: String? = {
            let old = (existing.picURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !old.isEmpty { return existing.picURL }
            let new = (incoming.picURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return new.isEmpty ? existing.picURL : incoming.picURL
        }()
        let dur = existing.duration > 0 ? existing.duration : incoming.duration
        let album = existing.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? incoming.album : existing.album
        return Song(platform: existing.platform,
                    platformID: existing.platformID,
                    name: existing.name,
                    singer: existing.singer,
                    album: album,
                    duration: dur,
                    picURL: pic)
    }





    static func dedupe(_ list: [Song]) -> (songs: [Song], merged: Int) {
        var out: [Song] = []
        var buckets: [String: [Int]] = [:]
        var merged = 0

        func firstHit(_ song: Song, keys: [String]) -> Int? {
            for key in keys {
                for idx in buckets[key] ?? [] where isSameRecording(out[idx], song) { return idx }
            }
            return nil
        }

        for song in list {
            let key = titleKey(song.name)
            var hit = firstHit(song, keys: [key])
            if hit == nil, let first = key.first, !key.isEmpty {

                let siblings = buckets.keys.filter { $0.first == first && $0 != key }
                hit = firstHit(song, keys: siblings)
            }
            if let idx = hit {
                out[idx] = merge(existing: out[idx], incoming: song)
                merged += 1
            } else {
                buckets[key, default: []].append(out.count)
                out.append(song)
            }
        }
        return (out, merged)
    }
}










enum FavoriteReview {



    static let minTitleSimilarity = 0.3


    static let reviewDurationGapSec = 3


    static let maxDurationGapSec = 3





    static func isGreyPair(_ a: Song, _ b: Song,
                           keyA: String? = nil, keyB: String? = nil) -> Bool {
        if a.id == b.id { return false }
        if FavoriteRules.isSameRecording(a, b) { return false }


        guard NameMatch.versionClass(a.name) == NameMatch.versionClass(b.name) else { return false }


        let sa = NameMatch.singerTokens(a.singer)
        let sb = NameMatch.singerTokens(b.singer)
        if !sa.isEmpty && !sb.isEmpty, !NameMatch.singerMatches(a.singer, b.singer) {
            return false
        }


        let ka = keyA ?? FavoriteRules.titleKey(a.name)
        let kb = keyB ?? FavoriteRules.titleKey(b.name)
        guard !ka.isEmpty, !kb.isEmpty else { return false }
        let sim = (ka == kb) ? 1 : FavoriteRules.titleSimilarity(ka, kb)
        let containment = {
            let short = min(ka.count, kb.count)
            guard short >= FavoriteRules.containmentMinLength else { return false }
            let pair = ka.count >= kb.count ? (long: ka, short: kb) : (long: kb, short: ka)
            guard pair.long.count - pair.short.count >= FavoriteRules.containmentMinExtra
            else { return false }
            return pair.long.contains(pair.short)
        }()
        guard sim >= minTitleSimilarity || containment else { return false }


        let da = a.durationSec
        let db = b.durationSec
        if da > 0 && db > 0, abs(da - db) > maxDurationGapSec { return false }
        return true
    }





    static func preferred(_ a: Song, _ b: Song,
                          fingerprints: [String: FavoriteFingerprint]) -> Song {
        let fa = fingerprints[a.id]
        let fb = fingerprints[b.id]
        if let fa, let fb {
            if fa.kbps != fb.kbps { return fa.kbps > fb.kbps ? a : b }
            if fa.bytes != fb.bytes { return fa.bytes > fb.bytes ? a : b }
            return a
        }
        if let fa { return fa.bytes > 0 ? a : b }
        if let fb { return fb.bytes > 0 ? b : a }
        return a
    }


    static func pairKey(_ a: Song, _ b: Song) -> String {
        let ids = [a.id, b.id].sorted()
        return ids.joined(separator: "|")
    }
}







enum ImportRules {


    static let playableExtensions: Set<String> = [
        "mp3", "m4a", "m4b", "aac", "flac", "wav", "aiff", "aif", "caf", "alac"
    ]


    static let knownUnsupported: Set<String> = [
        "ape", "wma", "dsf", "dff", "ogg", "opus", "wv", "tta", "tak"
    ]

    static func isPlayable(extension ext: String) -> Bool {
        playableExtensions.contains(ext.lowercased())
    }











    static func pickImportedFields(tagTitle: String, tagArtist: String, tagAlbum: String,
                                   fileTitle: String, fileArtist: String)
        -> (title: String, artist: String, album: String, guessed: Bool) {
        let t = tagTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = tagArtist.trimmingCharacters(in: .whitespacesAndNewlines)
        let al = tagAlbum.trimmingCharacters(in: .whitespacesAndNewlines)
        var title = t
        var artist = a
        var guessed = false
        if title.isEmpty {
            title = fileTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guessed = true
        }
        if artist.isEmpty {
            artist = fileArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            guessed = true
        }
        return (title, artist, al, guessed)
    }


    static func strippingTrackNumber(_ s: String) -> String {
        var out = s
        var i = out.startIndex
        var digits = 0
        while i < out.endIndex, out[i].isNumber { digits += 1; i = out.index(after: i) }
        guard digits > 0, digits <= 3, i < out.endIndex else { return s }

        var j = i
        var seps = 0
        while j < out.endIndex, " -_.、．·".contains(out[j]) { seps += 1; j = out.index(after: j) }
        guard seps >= 1 else { return s }
        out = String(out[j...])
        return out.trimmingCharacters(in: .whitespaces)
    }





    static func parseFileName(_ rawName: String) -> (title: String, artist: String, confident: Bool) {
        var s = (rawName as NSString).deletingPathExtension
        s = strippingTrackNumber(s)
        s = s.replacingOccurrences(of: "（", with: "(").replacingOccurrences(of: "）", with: ")")
        let separators = [" - ", " – ", " — ", " _ ", "－", "—", "–"]
        for sep in separators {
            if s.contains(sep) {
                let parts = s.components(separatedBy: sep)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if parts.count >= 2 {

                    let artist = parts[0]
                    let title = parts.dropFirst().joined(separator: " ")
                    return (title, artist, true)
                }
            }
        }
        return (s.trimmingCharacters(in: .whitespaces), "", false)
    }


    static func sanitizeBase(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for bad in ["/", ":", "\0", "\n", "\r", "\\"] {
            s = s.replacingOccurrences(of: bad, with: "-")
        }
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        if s.count > 90 { s = String(s.prefix(90)).trimmingCharacters(in: .whitespaces) }
        return s.isEmpty ? "未命名" : s
    }





    static func uniqueBaseName(_ wanted: String, taken: Set<String>) -> String {
        let base = sanitizeBase(wanted)
        guard taken.contains(base) else { return base }
        var n = 2
        while n < 1000 {
            let candidate = "\(base) (\(n))"
            if !taken.contains(candidate) { return candidate }
            n += 1
        }
        return "\(base) (\(UUID().uuidString.prefix(6)))"
    }











    enum BrowserKind: Equatable {
        case folder
        case audio


        case unsupported

        case other
    }





    static let browserHiddenNames: Set<String> = ["诊断", "ImportStaging"]

    static func browserHides(name: String) -> Bool {
        if name.isEmpty { return true }
        if name.hasPrefix(".") { return true }
        return browserHiddenNames.contains(name)
    }


    static func browserKind(name: String, isDirectory: Bool) -> BrowserKind {
        if browserHides(name: name) { return .other }
        if isDirectory { return .folder }
        let ext = (name as NSString).pathExtension.lowercased()
        if isPlayable(extension: ext) { return .audio }
        if knownUnsupported.contains(ext) { return .unsupported }
        return .other
    }



    static func browserComesBefore(_ aName: String, _ aIsFolder: Bool,
                                   _ bName: String, _ bIsFolder: Bool) -> Bool {
        if aIsFolder != bIsFolder { return aIsFolder }
        let r = aName.localizedStandardCompare(bName)
        if r == .orderedSame { return aName < bName }
        return r == .orderedAscending
    }


    static func browserSizeText(_ bytes: Int64) -> String {
        if bytes <= 0 { return "" }
        return ByteText.human(bytes)
    }




    static func extensionSummary(_ names: [String]) -> String {
        let exts = Set(names.map { ($0 as NSString).pathExtension.lowercased() })
            .filter { !$0.isEmpty }
            .sorted()
        return exts.isEmpty ? "未知" : exts.joined(separator: "/")
    }



    static func hasOnlyUndecodableExtensions(_ names: [String]) -> Bool {
        guard !names.isEmpty else { return false }
        return names.allSatisfy { name in
            let ext = (name as NSString).pathExtension.lowercased()
            return !ext.isEmpty && knownUnsupported.contains(ext)
        }
    }
}










enum ImportGrabRules {





    static let grabBudget: TimeInterval = 40


    static let consecutiveMissingAbort = 5







    static let cocoaDomain = "NSCocoaErrorDomain"
    static let noSuchFileCodes: Set<Int> = [4, 260]

    static func isMissingFile(domain: String, code: Int) -> Bool {
        domain == cocoaDomain && noSuchFileCodes.contains(code)
    }


    static func shouldStopGrabbing(elapsed: TimeInterval, consecutiveMissing: Int) -> Bool {
        if elapsed >= grabBudget { return true }
        return consecutiveMissing >= consecutiveMissingAbort
    }


    static func missedSummary(_ count: Int) -> String {
        "没赶上 \(count) 个（系统清理了临时副本）"
    }


    static func missedReason(count: Int, abortedEarly: Bool) -> String {
        if abortedEarly {
            return "\(count) 首没能在系统清理临时副本前取到：iOS 只保证选择器的临时副本约 1 分钟可用。"
                + "请一次选 150 首以内分批导入，已经进来的那一批会自动跳过。"
        }
        return "\(count) 首没赶上：导入跑到一半，系统清掉了选择器的临时副本（约 1 分钟）。"
            + "已取到的都进来了，剩下的请一次选 150 首以内再导一次。"
    }
}








enum SongInfoWriteRules {

    static func needsWrite(_ item: DownloadItem) -> Bool {


        if item.fileMissing == true { return false }
        guard let truth = item.fileTruth else { return true }
        return !truth.isAligned
    }


    static func pending(_ items: [DownloadItem]) -> (targets: [DownloadItem], skipped: Int) {
        var targets: [DownloadItem] = []
        var skipped = 0
        for item in items where item.status == .completed && item.localPath != nil {
            if needsWrite(item) {
                targets.append(item)
            } else {
                skipped += 1
            }
        }
        return (targets, skipped)
    }
}













enum DuplicateSweep {

    struct Plan {

        var losers: [UUID] = []

        var merged: Int = 0

        var freedBytes: Int64 = 0


        var winnerOf: [UUID: UUID] = [:]
        var isEmpty: Bool { losers.isEmpty }
    }

    static func kbps(_ item: DownloadItem) -> Int64 {
        let dur = item.song.duration
        guard dur > 0, item.totalBytes > 0 else { return 0 }
        return Int64((Double(item.totalBytes) * 8 / dur / 1000).rounded())
    }


    static func bucketKey(_ seconds: Double) -> Int? {
        seconds > 0 ? Int(seconds) / 4 : nil
    }

    static func plan(_ items: [DownloadItem]) -> Plan {
        var plan = Plan()
        var kept: [Int] = []
        var buckets: [Int: [Int]] = [:]
        var unknownKept: [Int] = []

        func remember(_ pos: Int) {
            if let key = bucketKey(items[kept[pos]].song.duration) {
                buckets[key, default: []].append(pos)
            } else {
                unknownKept.append(pos)
            }
        }
        func forget(_ pos: Int, key: Int?) {
            if let key {
                buckets[key]?.removeAll { $0 == pos }
            } else {
                unknownKept.removeAll { $0 == pos }
            }
        }

        for idx in items.indices where items[idx].status == .completed {
            let item = items[idx]
            var candidates: [Int] = []
            if let key = bucketKey(item.song.duration) {
                for k in (key - 1)...(key + 1) {
                    if let list = buckets[k] { candidates.append(contentsOf: list) }
                }
            }
            candidates.append(contentsOf: unknownKept)
            candidates.sort()

            var hit: Int?
            for pos in candidates
            where FavoriteRules.isSameRecording(items[kept[pos]].song, item.song) {
                hit = pos
                break
            }

            guard let pos = hit else {
                kept.append(idx)
                remember(kept.count - 1)
                continue
            }
            plan.merged += 1
            let existing = items[kept[pos]]
            if kbps(existing) >= kbps(item) {
                plan.losers.append(item.id)
                plan.winnerOf[item.id] = existing.id
                plan.freedBytes += item.totalBytes
            } else {

                plan.losers.append(existing.id)
                plan.winnerOf[existing.id] = item.id
                plan.freedBytes += existing.totalBytes
                let oldKey = bucketKey(existing.song.duration)
                let newKey = bucketKey(item.song.duration)
                kept[pos] = idx
                if oldKey != newKey {
                    forget(pos, key: oldKey)
                    if let newKey { buckets[newKey, default: []].append(pos) } else { unknownKept.append(pos) }
                }
            }
        }

        let loserSet = Set(plan.losers)
        for loser in plan.losers {
            var target = plan.winnerOf[loser]
            var guardCount = 0
            while let t = target, loserSet.contains(t), let next = plan.winnerOf[t], guardCount < 8 {
                target = next
                guardCount += 1
            }
            if let t = target { plan.winnerOf[loser] = t }
        }
        return plan
    }
}






enum LibrarySearch {





    static func key(_ s: String) -> String {
        FavoriteRules.titleKey(s)
    }








    static func blob(song: Song, fileName: String?) -> String {
        var parts = [key(song.name), key(song.singer), key(song.album)]
        if let fileName {
            parts.append(key((fileName as NSString).deletingPathExtension))
        }
        return parts.joined(separator: "\u{1}")
    }


    static func matches(blob: String, key q: String) -> Bool {
        !q.isEmpty && blob.contains(q)
    }


    static func matches(song: Song, fileName: String?, query: String) -> Bool {
        rank(song: song, fileName: fileName, query: query) > 0
    }


    static func rank(song: Song, fileName: String?, query: String) -> Int {
        let q = key(query)
        guard !q.isEmpty else { return 0 }

        let title = key(song.name)
        if title == q { return 4 }
        if title.hasPrefix(q) { return 3 }
        if title.contains(q) { return 2 }

        let singer = key(song.singer)
        let album = key(song.album)
        if singer.contains(q) || album.contains(q) { return 1 }

        if let fileName {
            let base = key((fileName as NSString).deletingPathExtension)
            if base.contains(q) { return 1 }
        }
        return 0
    }
}













struct DownloadArtistGroup: Identifiable, Hashable, Sendable {

    let name: String

    let count: Int

    let seconds: Int
    var id: String { name }
}

enum DownloadArtistFilter {


    static let unknownArtist = "未知歌手"


    static func artistKey(_ raw: String) -> String {
        var s = raw

        for junk in ["\u{3000}", "\u{00A0}", "\u{200B}", "\u{FEFF}", "\t", "\n", "\r"] {
            s = s.replacingOccurrences(of: junk, with: " ")
        }

        let collapsed = s.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return collapsed.isEmpty ? unknownArtist : collapsed
    }



    static func filter(_ items: [DownloadItem], artist: String?) -> [DownloadItem] {
        guard let artist else { return items }
        return items.filter { artistKey($0.song.singer) == artist }
    }





    static func groups(_ items: [DownloadItem]) -> [DownloadArtistGroup] {
        var count: [String: Int] = [:]
        var seconds: [String: Int] = [:]
        for item in items where item.status == .completed {
            let key = artistKey(item.song.singer)
            count[key, default: 0] += 1
            seconds[key, default: 0] += max(0, item.song.durationSec)
        }
        return count.map { name, n in
            DownloadArtistGroup(name: name, count: n, seconds: seconds[name] ?? 0)
        }
        .sorted { a, b in
            if a.count != b.count { return a.count > b.count }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }


    static func contains(_ artist: String, in items: [DownloadItem]) -> Bool {
        items.contains { $0.status == .completed && artistKey($0.song.singer) == artist }
    }
}







enum SearchQueryVariants {

    private static let bracketRE = try! NSRegularExpression(
        pattern: "（[^）]*）|\\([^)]*\\)|\\[[^\\]]*\\]|【[^】]*】")


    private static let versionWords: Set<String> = [
        "live", "remix", "inst", "instrumental", "伴奏", "纯音乐", "翻自", "cover",
        "demo", "现场", "演唱会", "片段", "铃声", "ktv", "dj", "女声版", "男声版",
    ]

    static func strippedTitle(_ name: String) -> String {
        let s = name
        let range = NSRange(s.startIndex..., in: s)
        let out = bracketRE.stringByReplacingMatches(in: s, range: range, withTemplate: " ")
        return out.replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }


    static func artistHint(from name: String) -> String? {
        let range = NSRange(name.startIndex..., in: name)
        let matches = bracketRE.matches(in: name, range: range)
        guard let last = matches.last, let r = Range(last.range, in: name) else { return nil }
        var content = String(name[r])
        content = content.trimmingCharacters(in: CharacterSet(charactersIn: "（）()[]【】 "))
        guard !content.isEmpty else { return nil }

        let seps = CharacterSet(charactersIn: "-—–：:")
        if let cut = content.rangeOfCharacter(from: seps, options: .backwards) {
            content = String(content[cut.upperBound...])
        }
        content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, content.count <= 40 else { return nil }
        let low = content.lowercased()
        if versionWords.contains(low) { return nil }

        let hasNameChar = content.contains { $0.isLetter || $0.isNumber }
        return hasNameChar ? content : nil
    }


    static func queries(name: String, singer: String) -> [String] {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = singer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return [] }
        let t = strippedTitle(n)
        let h = artistHint(from: n)
        var out: [String] = []
        func add(_ q: String) {
            let v = q.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty, !out.contains(v) { out.append(v) }
        }
        add(s.isEmpty ? n : "\(n) \(s)")
        if t != n {
            add(s.isEmpty ? t : "\(t) \(s)")
            if let h { add("\(t) \(h)") }
            add(t)
        } else if let h {
            add("\(n) \(h)")
        }
        return Array(out.prefix(4))
    }







    static func downloadQueries(name: String, singer: String) -> [String] {
        var out = queries(name: name, singer: singer)
        let t = strippedTitle(name)
        if !t.isEmpty, !out.contains(t) { out.append(t) }
        return Array(out.prefix(4))
    }
}

