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

    /// 可以「当前置 / 打原唱标签」的那一条：平台说是原唱 + 组内代表 + 不是片段。
    /// 片段（1:25 的剪辑）即使平台标了原唱，也不许顶到前面去。
    static func isPromotableOriginal(_ song: Song) -> Bool {
        guard let info = song.original, info.primary, info.form != .clip else { return false }
        return info.mark == .original
    }

    // MARK: 形态判定（2026-12-01 第二轮）

    /// 绝对片段线：不到 90 秒一律当片段（正常歌曲不会有这么短的正式版）
    static let clipAbsoluteSec = 90
    /// 相对片段线：比同一首歌的参照时长短这么多，就是剪辑
    static let clipVsReferenceSec = 40

    /// 现场 / 节目 / 巡演的词。**只认这些词**，不认"音乐"这种到处都有的字。
    private static let liveTokens = Pattern.make(
        "现场|演唱会|音乐会|音乐节|歌会|巡演|晚会|春晚|跨年|盛典|颁奖|综艺|节目|直播|" +
        "第[0-9一二三四五六七八九十百]+期|星乐坊|市集|派对|音乐汇|音乐现场",
        options: [.caseInsensitive])

    /// 拉丁字母的 live / concert / unplugged：必须带词边界，
    /// 否则 `Alive` / `Deliver` 这种歌名会被误判成现场版。
    private static let liveLatin = Pattern.make(
        "(^|[^a-z])(live|concert|unplugged)([^a-z]|$)",
        options: [.caseInsensitive])

    static func looksLive(title: String, album: String) -> Bool {
        let text = "\(title) \(album)"
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if liveTokens.firstMatch(in: text, range: range) != nil { return true }
        return liveLatin.firstMatch(in: text, range: range) != nil
    }

    /// 同一首歌的「参照时长」：先取平台共识（±10s 分桶取众数），
    /// 拿不到就退到"按 90 秒以上条目的中位数"——比最大值稳（现场版常比录音室长，
    /// 用最大值会把正常录音室版误判成片段）。
    static func referenceDuration(_ songs: [Song]) -> Int? {
        if let consensus = StudioPick.consensusDuration(songs) { return consensus }
        let durations = songs.map(\.durationSec).filter { $0 >= clipAbsoluteSec }.sorted()
        guard !durations.isEmpty else { return nil }
        return durations[durations.count / 2]
    }

    /// 这条录音是什么形态
    static func form(for song: Song, reference: Int?) -> OriginalForm {
        let seconds = song.durationSec
        if seconds > 0, seconds < clipAbsoluteSec { return .clip }
        if seconds > 0, let ref = reference, ref > 0, seconds < ref - clipVsReferenceSec {
            return .clip
        }
        if looksLive(title: song.name, album: song.album) { return .live }
        return seconds > 0 ? .studio : .unknown
    }

    // MARK: 标签

    /// 一条原唱信息的显示文案（行内短标签 + 卡片共用同一套词）。
    ///
    /// | 证据 | 形态 | 文案 |
    /// |---|---|---|
    /// | 原唱 | 录音室 | 原唱 |
    /// | 原唱 | 现场 | 原唱(Live) |
    /// | 原唱 | 片段 | 片段（不冒充原唱） |
    /// | 原唱但非该录音室版本（酷狗 4） | 录音室 | 版本 |
    /// | 翻唱 | — | 翻唱 |
    static func label(_ info: OriginalInfo?) -> String? {
        guard let info else { return nil }
        switch info.mark {
        case .original, .variant:
            if info.form == .clip { return "片段" }
            if info.form == .live { return "原唱(Live)" }
            return info.mark == .original ? "原唱" : "版本"
        case .cover:
            return "翻唱"
        case .unknown:
            return nil
        }
    }

    static func badgeText(_ song: Song) -> String? { label(song.original) }

    // MARK: 跨平台继承（加身份闸）

    /// 把已知标注推广到**同一条录音**的其它平台副本（只补未知的那些，不覆盖已有结论）。
    ///
    /// 2026-12-01 第二轮修正：上一轮只比「核心歌名 + 歌手」，于是廖俊涛名下的
    /// **85 秒剪辑（夏末吧厅）**继承了 254 秒现场辑的原唱标记，还排到搜索第一名。
    /// 现在桶内还要过 `NameMatch.sameRecording` 那道身份闸（版本类 + 歌手 + 歌名证据 + 时长 ≤4s），
    /// 差 169 秒的两条不再互相继承。
    static func inherit(_ songs: [Song]) -> [Song] {
        var known: [String: [Song]] = [:]
        for song in songs {
            guard let info = song.original, info.mark != .unknown else { continue }
            let key = identityKey(song)
            guard !key.isEmpty else { continue }
            known[key, default: []].append(song)
        }
        guard !known.isEmpty else { return songs }
        return songs.map { song in
            if let own = song.original, own.mark != .unknown { return song }
            let key = identityKey(song)
            guard !key.isEmpty, let reps = known[key] else { return song }
            // 两个方向都试：`sameRecording` 的版本闸是单向的
            guard let rep = reps.first(where: {
                NameMatch.sameRecording(src: $0, cand: song)
                    || NameMatch.sameRecording(src: song, cand: $0)
            }), let info = rep.original else { return song }
            var inherited = info
            // 继承来的信息不携带"代表原唱"的身份——代表由 refine 重新选
            inherited.primary = true
            return song.with(original: inherited)
        }
    }

    // MARK: 整批精修（搜索 / 识曲共用的唯一入口）

    /// 同一首歌的合并分组：核心歌名相同 **且歌手有交集**（独唱版与合唱版算同一首）。
    ///
    /// 为什么不能只用歌名：六首不同的《谁》会被并成一首（上一轮就是这个错）。
    /// 为什么不能只用「歌名 + 歌手集合」：小柯《谁》的独唱 260s 与 小柯·老狼 225s
    /// 是同一首的两种编成，歌手集合不同但确实是同一首歌——合起来才能保证只标一条原唱。
    private static func songGroups(_ songs: [Song]) -> [[Int]] {
        let n = songs.count
        guard n > 1 else { return n == 1 ? [[0]] : [] }
        var parent = Array(0..<n)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[rb] = ra }
        }
        var byName: [String: [Int]] = [:]
        for (i, song) in songs.enumerated() {
            let key = StudioPick.normalizedCoreName(song.name)
            guard !key.isEmpty else { continue }
            byName[key, default: []].append(i)
        }
        for (_, indices) in byName where indices.count > 1 {
            for a in 0..<(indices.count - 1) {
                for b in (a + 1)..<indices.count where singersOverlap(songs[indices[a]], songs[indices[b]]) {
                    union(indices[a], indices[b])
                }
            }
        }
        var buckets: [Int: [Int]] = [:]
        for i in 0..<n { buckets[find(i), default: []].append(i) }
        return Array(buckets.values)
    }

    private static func singersOverlap(_ a: Song, _ b: Song) -> Bool {
        let left = Set(NameMatch.singerTokens(a.singer))
        let right = Set(NameMatch.singerTokens(b.singer))
        guard !left.isEmpty, !right.isEmpty else { return false }
        return !left.isDisjoint(with: right)
    }

    /// 一次把四件事做完：
    ///   ① `inherit`：跨平台补齐原唱标注（带身份闸）；
    ///   ② 算形态：片段 / 现场 / 录音室（按同一首歌的参照时长 + 标题专辑里的版本词）；
    ///   ③ 选代表：同一首歌里只留一条 primary（非片段 > 平台标原唱 > 非 Live > 时长更长）；
    ///   ④ 交给 `promote` 做同曲内前置。
    static func refine(_ songs: [Song]) -> [Song] {
        guard !songs.isEmpty else { return songs }
        var out = inherit(songs)
        for group in songGroups(out) {
            let members = group.map { out[$0] }
            let reference = referenceDuration(members)
            for i in group {
                guard var info = out[i].original, info.mark != .unknown else { continue }
                info.form = form(for: out[i], reference: reference)
                out[i] = out[i].with(original: info)
            }
            markPrimary(&out, indices: group)
        }
        return out
    }

    /// 同一首歌里选唯一一条「代表原唱」。片段不参加竞选（它自己会标「片段」）。
    ///
    /// 排序：非片段 > 平台标原唱（原唱优先于"原唱但非录音室版"）> 非 Live > 时长更接近参照。
    /// 为什么"平台标原唱"排在"非 Live"前面：如果这首歌根本没有录音室版（廖俊涛《谁》），
    /// 唯一那条原唱就是现场版，应该让它挂「原唱(Live)」，而不是让酷狗标 4 的那条挂「版本」。
    private static func markPrimary(_ songs: inout [Song], indices: [Int]) {
        var candidates: [(index: Int, rank: (Int, Int, Int, Int))] = []
        for i in indices {
            guard let info = songs[i].original else { continue }
            guard info.mark == .original || info.mark == .variant else { continue }
            if info.form == .clip { continue }
            let rank = (info.form == .clip ? 1 : 0,
                        info.mark == .variant ? 1 : 0,
                        info.form == .live ? 1 : 0,
                        songs[i].durationSec)
            candidates.append((i, rank))
        }
        guard !candidates.isEmpty else { return }
        let best = candidates.min { a, b in
            if a.rank.0 != b.rank.0 { return a.rank.0 < b.rank.0 }
            if a.rank.1 != b.rank.1 { return a.rank.1 < b.rank.1 }
            if a.rank.2 != b.rank.2 { return a.rank.2 < b.rank.2 }
            if a.rank.3 != b.rank.3 { return a.rank.3 > b.rank.3 }
            return a.index < b.index
        }?.index
        for i in indices {
            guard var info = songs[i].original, info.mark != .unknown else { continue }
            guard info.mark == .original || info.mark == .variant else { continue }
            info.primary = (i == best) || info.form == .clip
            songs[i] = songs[i].with(original: info)
        }
    }

    /// 只重选「代表原唱」，不重算继承和形态。
    ///
    /// 为什么跨平台去重之后还要再做一次：去重是按（歌名, 歌手）取最高分那一条，
    /// 被删掉的那条有可能正是 refine 选出的代表，代表一丢整组就没有标签了。
    static func rebalance(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var out = songs
        for group in songGroups(out) where group.count > 1 {
            markPrimary(&out, indices: group)
        }
        return out
    }

    /// 搜索结果里，把**同一首歌**（身份键 = 核心歌名 + 歌手）的确认原唱挪到这一组的最前面。
    ///
    /// 2026-12-01 第二轮修正：上一轮的分组键只有核心歌名，于是《谁》底下六首**不同的歌**
    /// 被打成一组，六个「原唱」一起被抽到最前面（老板看到"一屏原唱"）。
    /// 现在按身份键分组：不同歌互不影响，组内只动原唱那一条的位置。
    static func promote(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var slots: [String: [Int]] = [:]
        var order: [String] = []
        for (index, song) in songs.enumerated() {
            let key = identityKey(song)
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
            guard members.contains(where: { isPromotableOriginal($0) }) else { continue }
            let sorted = members.enumerated().sorted { a, b in
                let pa = isPromotableOriginal(a.element) ? 0 : 1
                let pb = isPromotableOriginal(b.element) ? 0 : 1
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

    /// 搜索行的短标签：`原唱` / `原唱(Live)` / `翻唱` / `版本` / `片段`。
    /// 同一首歌里非代表原唱的那几条**不标**（老板：其余即使平台标 1 也不标）。
    static func searchBadge(_ song: Song) -> String? {
        guard let info = song.original, info.mark != .unknown else { return nil }
        if !info.primary, info.mark == .original || info.mark == .variant { return nil }
        return label(info)
    }

    /// 识曲结果卡的标签（纯函数，CI 直接断言）。
    ///
    /// 优先级：平台对**将要播放的那条**的标注 > 通道自己的翻唱标记 > 歌名/专辑像变体 > 不标。
    /// 注意这里已经**没有任何"原唱"的推断分支**：说"原唱"必须有一张外部票。
    /// 卡片不看 `primary`：不管这条在列表里排第几，它自己是什么就说什么。
    static func recognizeBadge(original: OriginalInfo?,
                               channelSaysCover: Bool,
                               candidateLooksVariant: Bool) -> String? {
        if let info = original, info.mark != .unknown {
            if info.mark == .cover {
                return info.artist.isEmpty ? "翻唱" : "翻唱 · 原唱：\(info.artist)"
            }
            if let text = label(info) { return text }
        }
        if channelSaysCover { return "翻唱" }
        if candidateLooksVariant { return "版本" }
        return nil
    }

    /// 「其他版本」里最该挂原唱标签的那条：非片段、平台标原唱优先、非 Live 优先、长的优先。
    static func preferredOriginal(in songs: [Song]) -> Song? {
        songs.filter { song in
            guard let info = song.original else { return false }
            guard info.mark == .original || info.mark == .variant else { return false }
            return info.form != .clip
        }.min { a, b in
            let ia = a.original, ib = b.original
            let va = ia?.mark == .variant ? 1 : 0
            let vb = ib?.mark == .variant ? 1 : 0
            if va != vb { return va < vb }
            let la = ia?.form == .live ? 1 : 0
            let lb = ib?.form == .live ? 1 : 0
            if la != lb { return la < lb }
            return a.durationSec > b.durationSec
        }
    }

    /// 「其他版本」里唯一可以打原唱标签的那条 id。
    static func confirmedOriginalID(in songs: [Song]) -> String? {
        preferredOriginal(in: songs)?.id
    }

    // MARK: 原唱是谁：只认平台的"翻唱指向"，且必须唯一（2026-12-01 第四轮）

    /// 从一批**同名**条目里，用平台自己给的"这条是谁的翻唱"投票，推出这首歌的原唱。
    ///
    /// 为什么需要它：真机《谁》/曲肖冰这一条，平台只说了 `is_original = 2`（这是翻唱），
    /// **没说是谁的翻唱**；而《谁》至少有两首不同的歌（廖俊涛 2017、蔡健雅 2009《若你碰到他》）。
    /// 上一轮我拿「其他版本里第一条标了原唱的行」去补歌手名，于是把蔡健雅那首**别的歌**
    /// 当成了曲肖冰这版的原唱——错标的来源就是这个。
    ///
    /// 现在的口径：
    ///   · 只在**平台明确写了"这是 X 的翻唱"**的条目里投票（`originSongSimpleData`）；
    ///   · 这些票必须**只指向一个歌手**，才认；出现第二个 → 说明同名底下不止一首歌，返回 nil；
    ///   · 一张票都没有 → nil（不知道就说不知道）。
    static func consensusOriginalArtist(in songs: [Song]) -> String? {
        var votes: [String: Int] = [:]      // 归一键 → 票数
        var labels: [String: String] = [:]  // 归一键 → 原始写法
        for song in songs {
            guard let info = song.original, info.mark == .cover, !info.artist.isEmpty else {
                continue
            }
            let key = NameMatch.identityKey(info.artist)
            guard !key.isEmpty else { continue }
            votes[key, default: 0] += 1
            labels[key] = info.artist
        }
        guard votes.count == 1, let only = votes.first else { return nil }
        return labels[only.key]
    }

    /// 给"平台只说这是翻唱、没说原唱是谁"的那条补上**唯一共识**的原唱名。
    /// 没有共识就原样返回 —— 界面上就只写「翻唱」，不编名字。
    static func effectiveOriginal(_ info: OriginalInfo?,
                                  consensusArtist: String?) -> OriginalInfo? {
        guard let info, info.mark == .cover, info.artist.isEmpty,
              let artist = consensusArtist?.trimmingCharacters(in: .whitespacesAndNewlines),
              !artist.isEmpty else { return info }
        var filled = info
        filled.artist = artist
        return filled
    }

    /// 一条同名条目是不是**这首歌**的（用于「其他版本」池，挡掉同名的别的歌）。
    ///
    /// 认的三种情况：
    ///   · 歌手跟"你正在听的那条"有交集（同一个人唱的不同版本）；
    ///   · 歌手跟**共识原唱**有交集（原唱本人 → 一定要放进来）；
    ///   · 兜底：没有共识可依据时，只留同歌手。
    /// 蔡健雅《谁》既不是曲肖冰、也不是廖俊涛 → 被挡掉。
    static func belongsToSameSong(_ song: Song,
                                  heardArtist: String,
                                  consensusOriginal: String?) -> Bool {
        if NameMatch.singerMatches(heardArtist, song.singer) { return true }
        if let consensusOriginal, !consensusOriginal.isEmpty,
           NameMatch.singerMatches(consensusOriginal, song.singer) { return true }
        return false
    }
}
