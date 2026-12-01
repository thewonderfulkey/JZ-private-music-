import Foundation

// MARK: - 录音室原唱优选（Studio Original Picker）
//
// 与 Android `StudioPick.kt`（v2.1.30 起）同口径。背景：同一首《龙文》在各平台同时存在
// 录音棚原唱（谭晶《看见》313s）、节目消音版（243s、无专辑）、春晚现场版（117s）等条目，
// 只按歌名判「原版」会全部放行，必须再看专辑与时长。
//
// 判定口径：
//   ① 歌名是否「裸名」：剥掉括号版本说明与「- Live」「伴奏」等修饰后仍等于原名；
//   ② 专辑名是否现场/节目来源；
//   ③ 时长 vs 同曲共识时长（±10s 分桶取众数）：≤12s 同版，>30s 视为剪辑/片段/串烧；
//   ④ 单歌手优于多歌手串（合唱版/群星版降权）。
enum StudioPick {

    private static let bracket = Pattern.make("（[^）]*）|\\([^)]*\\)|\\[[^\\]]*\\]|【[^】]*】")

    private static let editSuffix = Pattern.make(
        "\\s*[-—–·]?\\s*(" +
        "伴奏|钢琴版|吉他版|翻唱|cover|live|现场版|现场|演唱会|音乐会|remix|dj版|dj|电音|串烧|" +
        "合唱版|合唱|纯音乐|钢琴|混音|重制|ktv|对唱|说唱|beat|instrumental|片段|剪辑|消音|学唱|" +
        "咚鼓|童声|古筝|学唱版|版本[0-9一二三四五六七八九十]+" +
        ").*$",
        options: [.caseInsensitive])

    private static let liveAlbum = Pattern.make(
        "现场|演唱会|音乐会|春晚|春节|联欢|跨年|晚会|盛典|颁奖|综艺|节目|直播|" +
        "live|concert|unplugged|新声代|天赐|蒙面|我们的歌|声生不息|歌手20",
        options: [.caseInsensitive])

    private static let multiSinger = Pattern.make("[/&、,，;；]|\\s{2,}")

    private static let quotedName = Pattern.make("[\"'“”‘’「」『』]([^\"'“”‘’「」『』]*)[\"'“”‘’「」『』]")

    private static let trailingJoiner = Pattern.make("\\s*[-—–·]\\s*$")

    // MARK: 核心歌名

    /// 核心歌名：剥括号版本说明 + 引号包裹名 + 修饰后缀 + 尾部连接符
    static func coreName(_ raw: String) -> String {
        var n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return "" }
        n = bracket.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
        n = n.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // 「周杰伦"夜曲"」这类引号包裹：取引号内原名
        if let m = quotedName.firstMatch(in: n, range: ns(n)),
           m.numberOfRanges > 1,
           let r = Range(m.range(at: 1), in: n) {
            let inner = n[r].trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { n = inner }
        }
        n = editSuffix.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        n = trailingJoiner.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return n
    }

    /// 是否「裸名原版」：核心名与原名一致
    static func isCleanTitle(_ name: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return false }
        return coreName(n).compare(n, options: [.caseInsensitive]) == .orderedSame
    }

    /// 识曲结果卡上的「翻唱/版本」标签：只影响文案，不参与主结果选择。
    /// 判据：带版本后缀（Live / 活凤版 / 河南话原版 / 伴奏…）或专辑是合辑/翻唱集。
    /// 宁可标「版本」，也不把翻唱冒充原唱；正常录音室歌曲（裸名 + 正式专辑）不标。
    static func isCoverLike(title: String, album: String) -> Bool {
        if !isCleanTitle(title) { return true }
        let a = album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !a.isEmpty else { return false }
        return ["合辑", "翻唱", "cover", "伴奏", "纯音乐"].contains { a.contains($0) }
    }

    /// 专辑是否来自现场/节目（空专辑不算现场，但也不加分）
    static func isLiveAlbum(_ album: String) -> Bool {
        let a = album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty else { return false }
        return liveAlbum.firstMatch(in: a, range: ns(a)) != nil
    }

    /// 同曲共识时长：多平台多数条目时长（±10s 分桶取众数；至少 2 条才成立）
    static func consensusDuration(_ cands: [Song]) -> Int? {
        let durs = cands.map(\.durationSec).filter { $0 >= 30 && $0 <= 7200 }
        guard durs.count >= 2 else { return nil }
        var buckets: [Int: [Int]] = [:]
        for d in durs { buckets[d / 10, default: []].append(d) }
        guard let best = buckets.values.max(by: { $0.count < $1.count }), best.count >= 2 else {
            return nil
        }
        return best.sorted()[best.count / 2]
    }

    /// 原唱得分（越高越接近录音棚原唱）。只在同曲候选之间比较，不做跨曲绝对判断
    static func studioScore(_ s: Song, consensusDurSec: Int? = nil) -> Int {
        var score = 0
        score += isCleanTitle(s.name) ? 100 : -60
        if isLiveAlbum(s.album) {
            score -= 80
        } else if !s.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            score += 15
        }
        if let cons = consensusDurSec, s.durationSec > 0 {
            let diff = abs(s.durationSec - cons)
            if diff <= 12 { score += 40 } else if diff > 30 { score -= 70 }
        }
        let singer = s.singer.trimmingCharacters(in: .whitespacesAndNewlines)
        score += multiSinger.firstMatch(in: singer, range: ns(singer)) != nil ? -12 : 10
        score -= s.name.trimmingCharacters(in: .whitespacesAndNewlines).count / 6
        return score
    }

    /// 在一组同曲候选里挑最接近录音室原唱的一条
    static func pickBest(_ cands: [Song]) -> Song? {
        guard let first = cands.first else { return nil }
        if cands.count == 1 { return first }
        let cons = consensusDuration(cands)
        return cands.max { studioScore($0, consensusDurSec: cons) < studioScore($1, consensusDurSec: cons) }
    }

    // MARK: 同一首歌的「其他版本」与原唱标签（第三十三轮）
    //
    // 老板 2026-11-18 真机截图：识曲《阁爱你一摆》的「其他版本」里，六条**不同的歌**
    // （我的未来不是梦 / 敢傻敢冲 / 浪子的路 …）全被打了「原唱」。根因有两层：
    //   ① 搜索关键词是「歌名 + 歌手」，对高产歌手会返回一堆同歌手的别的歌；
    //   ② 旧标签只看「这一行自己的歌名是否裸名 + 歌手是否含原唱」，没看「是不是同一首歌」。
    // 现在：先按核心歌名（繁简折叠 + 去标点）严格过滤出同一首歌，再去重、排除主结果那条录音，
    // 最后最多只给**一条**与原唱时长对得上的裸名版本打「原唱」。

    private static let namePunct = Pattern.make(
        "[\\s·・\\-—_.,，、'\"“”‘’!！?？:：/\\\\&*+()（）\\[\\]【】]")

    /// 核心歌名的比较键：剥版本后缀 → 繁转简 → 小写 → 去标点空白
    static func normalizedCoreName(_ raw: String) -> String {
        let core = coreName(raw)
        guard !core.isEmpty else { return "" }
        let folded = TradToSimpMap.toSimplified(core).lowercased()
        return namePunct.stringByReplacingMatches(in: folded, range: ns(folded), withTemplate: "")
    }

    /// 同一首歌的所有版本（严格核心歌名相等；「阁爱妳一摆」与「阁爱你一摆」视为同一首）
    static func sameSongVersions(_ songs: [Song], matching title: String) -> [Song] {
        let target = normalizedCoreName(title)
        guard !target.isEmpty else { return [] }
        return songs.filter { song in
            let key = normalizedCoreName(song.name)
            return !key.isEmpty && key == target
        }
    }

    /// 同一条录音的键：核心歌名 + 歌手集合 + 时长 5 秒桶。
    /// 跨平台的同一录音（QQ / 网易 / 酷狗各一条）会落到同一个键，只留第一条。
    static func recordingKey(_ song: Song) -> String {
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "/")
        let bucket = song.durationSec > 0 ? song.durationSec / 5 : 0
        return "\(normalizedCoreName(song.name))|\(singers)|\(bucket)"
    }

    /// 跨平台去重：同一条录音只留一条（不同版本/翻唱时长或歌手不同，不会被合掉）
    static func dedupeRecordings(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for song in songs {
            let key = recordingKey(song)
            if key.isEmpty || seen.contains(key) { continue }
            seen.insert(key)
            out.append(song)
        }
        return out
    }

    /// 把主结果那条录音（含它在别的平台的副本）从「其他版本」里剔掉，
    /// 避免同一首歌在主卡和列表里各出现一次。
    static func excludingRecording(of main: Song?, from songs: [Song]) -> [Song] {
        guard let main else { return songs }
        let key = recordingKey(main)
        guard !key.isEmpty else { return songs }
        return songs.filter { recordingKey($0) != key }
    }

    /// 这一条是否「原唱录音」：同一首歌 + 裸名 + 歌手匹配 + 时长对得上识别时长（±15s）
    static func isOriginalRecording(_ song: Song, title: String, artist: String,
                                    durationSec: Int) -> Bool {
        let target = normalizedCoreName(title)
        guard !target.isEmpty, normalizedCoreName(song.name) == target else { return false }
        guard isCleanTitle(song.name) else { return false }
        guard NameMatch.singerMatches(artist, song.singer) else { return false }
        if durationSec > 0, song.durationSec > 0 {
            return abs(song.durationSec - durationSec) <= 15
        }
        return true
    }

    /// 在一组「其他版本」里挑唯一一条原唱（没有就返回 nil，绝不批量打标签）
    static func originalVersion(in songs: [Song], title: String, artist: String,
                                durationSec: Int) -> Song? {
        let candidates = songs.filter {
            isOriginalRecording($0, title: title, artist: artist, durationSec: durationSec)
        }
        guard !candidates.isEmpty else { return nil }
        if durationSec > 0 {
            return candidates.min {
                abs($0.durationSec - durationSec) < abs($1.durationSec - durationSec)
            }
        }
        return pickBest(candidates)
    }

    /// 候选池按核心歌名归并：同一首歌只保留「最像录音室原唱」的一条
    static func dedupeByCore(_ cands: [Song]) -> [Song] {
        if cands.count <= 1 { return cands }
        var order: [String] = []
        var groups: [String: [Song]] = [:]
        for s in cands {
            var key = coreName(s.name)
            if key.isEmpty { key = s.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            if key.isEmpty { continue }
            if groups[key] == nil {
                groups[key] = []
                order.append(key)
            }
            groups[key]?.append(s)
        }
        var out: [Song] = []
        for key in order {
            guard let g = groups[key] else { continue }
            if let best = pickBest(g) { out.append(best) }
        }
        return out
    }

    private static func ns(_ s: String) -> NSRange {
        NSRange(s.startIndex..<s.endIndex, in: s)
    }
}

// MARK: - 原唱证据规则（2026-12-01）
//
// 老板真机事故：《谁》的识别结果是翻唱「葵葵子」，卡片上写着「原唱」。
// 旧判据 `mainIsOriginal` 是**恒真式**（resolved 本来就按"跟候选同歌手"筛出来），
// 它没有回答"是不是原唱"，只回答了"是不是同一个人"。
//
// 这里集中放"怎么用外部证据"的纯函数，界面只负责显示：
//   ① `inherit`   —— QQ/酷我拿不到原唱字段，把网易/酷狗的结论推广到同一条录音的副本上；
//   ② `promote`   —— 搜索结果里**同一首歌**的确认原唱前置（不动别的歌的全局顺序）；
//   ③ `searchBadge` / `recognizeBadge` —— 有证据才说，没证据不标；
//   ④ `confirmedOriginalID` —— 「其他版本」里只给平台明确标原唱的那一行打标签。
//
// 一条硬规矩：**不要再用"歌手匹配候选歌手"去推原唱**。那条路走过一次，就是这次的 bug。
enum OriginalRules {

    /// 同一首歌的比较键：核心歌名 + 歌手集合。
    /// **故意不带时长**——同一条录音在 QQ/网易/酷我/酷狗的时长常有 1–3 秒差，
    /// 带时长分桶会让副本对不上，原唱结论就传不过去。
    static func identityKey(_ song: Song) -> String {
        let name = StudioPick.normalizedCoreName(song.name)
        guard !name.isEmpty else { return "" }
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "/")
        return "\(name)|\(singers)"
    }

    static func isConfirmedOriginal(_ song: Song) -> Bool {
        song.original?.mark == .original
    }

    static func isConfirmedCover(_ song: Song) -> Bool {
        guard let mark = song.original?.mark else { return false }
        return mark == .cover || mark == .variant
    }

    /// 把已知标注推广到同一条录音的其它平台副本（只补**未知**的那些，不覆盖已有结论）。
    static func inherit(_ songs: [Song]) -> [Song] {
        var known: [String: OriginalInfo] = [:]
        for song in songs {
            guard let info = song.original, info.mark != .unknown else { continue }
            let key = identityKey(song)
            guard !key.isEmpty else { continue }
            // 两条都标了：优先留"知道原唱是谁"的那条，信息更多
            if let current = known[key], current.hasOriginalTarget, !info.hasOriginalTarget {
                continue
            }
            known[key] = info
        }
        guard !known.isEmpty else { return songs }
        return songs.map { song in
            if let own = song.original, own.mark != .unknown { return song }
            let key = identityKey(song)
            guard !key.isEmpty, let info = known[key] else { return song }
            return song.with(original: info)
        }
    }

    /// 搜索结果里，把**同一首歌**（核心歌名相同）的确认原唱挪到这一组的最前面。
    ///
    /// 为什么不改 `SearchRanker` 的打分：那会影响**不同歌之间**的顺序，容易把无关结果顶上来。
    /// 这里只重排同一首歌占的那几个位置，其它行的位置一个不动。
    static func promote(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var slots: [String: [Int]] = [:]
        var order: [String] = []
        for (index, song) in songs.enumerated() {
            let key = StudioPick.normalizedCoreName(song.name)
            guard !key.isEmpty else { continue }
            if slots[key] == nil {
                order.append(key)
                slots[key] = []
            }
            slots[key]?.append(index)
        }
        var out = songs
        var changed = false
        for key in order {
            guard let indices = slots[key], indices.count > 1 else { continue }
            let members = indices.map { songs[$0] }
            guard members.contains(where: { isConfirmedOriginal($0) }) else { continue }
            let sorted = members.enumerated().sorted { a, b in
                let pa = isConfirmedOriginal(a.element) ? 0 : 1
                let pb = isConfirmedOriginal(b.element) ? 0 : 1
                if pa != pb { return pa < pb }
                return a.offset < b.offset
            }.map(\.element)
            for (slot, song) in zip(indices, sorted) where out[slot].id != song.id {
                out[slot] = song
                changed = true
            }
        }
        return changed ? out : songs
    }

    /// 搜索行的短标签：`原唱` / `翻唱` / `版本`；没有证据 → nil（不占位）
    static func searchBadge(_ song: Song) -> String? {
        guard let info = song.original, info.mark != .unknown else { return nil }
        let text = info.mark.badge
        return text.isEmpty ? nil : text
    }

    /// 识曲结果卡的标签（纯函数，CI 直接断言）。
    ///
    /// 优先级：平台对**将要播放的那条**的标注 > 通道自己的翻唱标记 > 歌名/专辑像变体 > 不标。
    /// 注意这里已经**没有任何"原唱"的推断分支**：说"原唱"必须有一张外部票。
    static func recognizeBadge(original: OriginalInfo?,
                               channelSaysCover: Bool,
                               candidateLooksVariant: Bool) -> String? {
        if let info = original, info.mark != .unknown {
            switch info.mark {
            case .original:
                return "原唱"
            case .cover:
                return info.artist.isEmpty ? "翻唱" : "翻唱 · 原唱：\(info.artist)"
            case .variant:
                return "版本"
            case .unknown:
                break
            }
        }
        if channelSaysCover { return "翻唱" }
        if candidateLooksVariant { return "版本" }
        return nil
    }

    /// 「其他版本」里唯一可以打「原唱」的那条：平台明确标原唱。
    /// 一条都没有 → nil（绝不按"歌手像不像"批量打标签）。
    static func confirmedOriginalID(in songs: [Song]) -> String? {
        songs.first { isConfirmedOriginal($0) }?.id
    }
}
