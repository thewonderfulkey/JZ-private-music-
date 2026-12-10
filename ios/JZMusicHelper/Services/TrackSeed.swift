import Foundation

// MARK: - 榜单条目 → 可播 Song（全局唯一入口）
//
// 老板 2026-12-10 立的原则（已写进全局 AGENTS.md「一套引擎」）：
//   「搜索、取流、播放等公用可以通用的引擎就用一套，这样不乱且不会反复出现错误。」
//
// 这个文件就是"**一个不是我们 API 直接给的列表条目** → 一条可播 Song"的唯一实现。
// 目前用户是 B站全站音乐榜；以后任何榜单 / 导入清单 / 外部列表都**必须**走这里，
// 不许再在自己那边写一套「歌名互相包含就算同一首歌」。
//
// 为什么会有这个文件（2026-12-10 老板录屏两个现象）：
//   · 榜单 06「我乘着风飞过来」点进去播成了「(DJ 阿若版)」——旧 `BiliSongResolver.same()`
//     用 `a.contains(b) || b.contains(a)` 判歌名、`contains` 判歌手，把版本闸整个漏掉了；
//   · 榜单 08「勇气」点进去播的是「勇气-《侠女闯天关》…」而且封面空白——旧逻辑"谁先过闸用谁"，
//     不排身份，于是拿到一条名字带剧名、没封面的记录。
//   两个都绕过了 v2.4.117（《众》放成《侧脸》）定下的全局引擎 `NameMatch`。这里全部接回去。

// MARK: - 条目（榜单那一侧的身份）

/// "不是我们 API 给的"那条列表条目。字段就是人眼在列表上看到的那三样 + 封面。
struct TrackSeed: Sendable, Equatable {
    /// 歌名（列表上显示的那个，也是拿去搜的那个——**同一份，不许分成两份**）
    let title: String
    let singer: String
    let album: String
    /// 封面（列表上显示的那个）。命中真源没封面时用它兜底，保证"看到的封面"和"播的歌"是同一首。
    let cover: String

    init(title: String, singer: String, album: String = "", cover: String = "") {
        // 四家接口都会往文本里塞 `\u0026` / `&nbsp;` 这类脏字符（见 Song.swift 的 TextClean）。
        // 在模型层洗一次，列表、播放页、下载名就都是干净的。
        self.title = TextClean.text(title)
        self.singer = TextClean.text(singer)
        self.album = TextClean.text(album)
        self.cover = cover
    }

    var isEmpty: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - 纯逻辑：收不收、收哪条、怎么改写成可播 Song
//
// 全部是纯函数（不联网、不碰 UI），断言钉在 `ios/SelfTest/main.swift` 与 mini harness 里。

enum TrackSeedMatch {

    /// 拒收原因。nil = 收下
    enum Reject: String, Sendable {
        /// 榜单条目自己没有歌名
        case emptySeed
        /// 候选多出了版本类（Live / DJ / 伴奏 / 翻唱 / 剪辑…）= 不是同一条录音
        case versionGate
        /// 歌名身份键不同 = 不是同一个歌名
        case titleMismatch
        /// 歌手零交集
        case singerMismatch
    }

    /// 这条候选能不能当成榜单那首歌的真源？
    ///
    /// 三道闸，顺序不能换（版本闸必须在歌名前：身份键会剥掉括号，
    /// `我乘着风飞过来 (DJ 阿若版)` 的身份键和 `我乘着风飞过来` 是**同一个**，
    /// 只有版本闸能把 DJ 版拦下来）：
    ///   ① 版本闸 —— 候选的版本类必须是榜单版本的子集（老板要的"只放原曲"）
    ///   ② 歌名   —— **走全局 `NameMatch.titleEvidence`**（完全相同 / 短名≥4字被包含 / 相似度≥0.75）
    ///   ③ 歌手   —— 共一名即通过（合唱/独唱差异交给①②兜底）
    ///
    /// 2026-12-10 下午（新包录屏《海阔天空》被判"没找到原曲"）：
    /// ② 一度被我写成"身份键必须完全相等"，结果四家都有原唱的老歌也搜不到——太窄。
    /// 现在用回**全局那一套歌名证据**（v2.4.117 定的口径，`NameMatch.titleEvidence`），
    /// 另外两条硬闸（版本类、歌手）一个字没松；顺序上"先挑原唱、再挑专辑对得上的"由 `grade` 负责。
    static func rejectReason(seed: TrackSeed, candidate: Song) -> Reject? {
        guard !NameMatch.identityKey(seed.title).isEmpty else { return .emptySeed }
        guard !candidate.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .titleMismatch
        }

        // ① 版本闸
        let seedVersion = NameMatch.versionClass(seed.title)
        let candVersion = NameMatch.versionClass(candidate.name)
        guard candVersion.isSubset(of: seedVersion) else { return .versionGate }

        // ② 歌名证据（全局口径）
        guard NameMatch.titleEvidence(seed.title, candidate.name) != nil else {
            return .titleMismatch
        }

        // ③ 歌手
        if !seed.singer.isEmpty,
           !NameMatch.singerMatches(seed.singer, candidate.singer) {
            return .singerMismatch
        }
        return nil
    }

    /// 命中等级（越小越可信）。**只看排序，不做否决**——这一组信号都可能"平台标错"。
    ///
    /// 三部分组成：
    ///   · 歌手是否完全一致（0 / +4）
    ///   · 平台的原唱标注：`original` +0、`variant`（Live/伴奏/节目版）+2、`cover`（别人翻的）+4、没标 +1
    ///   · 专辑名是否与榜单一致（0 / +1）
    ///
    /// 为什么「翻唱」从"一票否决"改成了"排序垫底"（2026-12-10 下午，新包录屏）：
    /// 上一版把平台标的 `cover`/`variant` 直接拒收，结果《海阔天空 / Beyond》这种
    /// 四家都有原唱的歌被判「没找到原曲」——平台的标注会错（把原唱标成翻唱、或指向别的条目）。
    /// 现在：**优先原唱，实在只有翻唱才用翻唱**；歌名 / 歌手 / 版本类这三道硬闸仍然一个字没松，
    /// 所以《雨爱》那条盗版翻唱照样排在真原唱后面，不会再被选中。
    static func grade(seed: TrackSeed, candidate: Song) -> Int {
        let a = NameMatch.identityKey(seed.singer)
        let b = NameMatch.identityKey(candidate.singer)
        let singerExact = !a.isEmpty && !b.isEmpty && a == b
        var score = singerExact ? 0 : 4

        switch candidate.original?.mark {
        case .original: score += 0
        case .variant:  score += 2
        case .cover:    score += 4
        default:        score += 1      // 平台没标 = 中性偏一点，排在"明确原唱"后面
        }

        if !NameMatch.albumMatches(seed.album, candidate.album) { score += 1 }
        return score
    }

    /// 从一批候选里挑一条：先过闸，再按命中等级，等级相同保持搜索名次（稳定）
    static func pick(from songs: [Song], seed: TrackSeed) -> Song? {
        var best: (grade: Int, song: Song)?
        for song in songs {
            guard rejectReason(seed: seed, candidate: song) == nil else { continue }
            let g = grade(seed: seed, candidate: song)
            if best == nil || g < best!.grade {
                best = (g, song)
            }
            if g == 0 { break }     // 已经是最好的一档，后面不必再看
        }
        return best?.song
    }

    /// 把命中的真源改写成「榜单这份身份」。
    ///
    /// **这是"显示与取流同一条"的关键一步**：`platformID`（以及时长）取自真源 =
    /// 取流、缓存、下载都指向这条真录音；`name/singer/album/封面` 取自榜单 =
    /// 列表行、播放页、播放列表、下载名显示的是同一份信息。
    /// 于是「列表上看到的那首歌」和「实际取流的那首歌」在界面上不可能再是两个样子。
    ///
    /// 封面：榜单有图就用榜单的（用户看到的也是它）；榜单没图才退到真源自己的图。
    static func rebuild(seed: TrackSeed, candidate: Song) -> Song {
        let pic = seed.cover.isEmpty ? candidate.picURL : seed.cover
        return candidate.with(name: seed.title,
                              singer: seed.singer.isEmpty ? nil : seed.singer,
                              album: seed.album.isEmpty ? nil : seed.album,
                              picURL: pic)
    }
}

// MARK: - 联网：榜单条目 → 可播 Song
//
// 搜索词不自己拼：复用 `SearchQueryVariants.queries`（先精确、再去括号、再用括号里的歌手），
// 这是全局唯一的"这个名字该怎么搜"口径。搜索本身也复用 `SearchService.searchRanked`
// （四家并发 + 原唱标注 + 排序 + 去重），一行都不另写。

enum TrackSeedResolver {

    /// 每次搜索最多看多少条候选（够覆盖同名不同版本，又不至于把四家都拉满）
    static let candidateLimit = 12
    /// 最多降级几次搜索词（一次搜索 = 四家并发；整期 30 首 × 3 是最坏情况的上限）
    static let maxQueries = 3

    /// 榜单条目 → 可播 Song。返回 nil = **这首歌真的找不到原曲**（调用方必须说出来，不许静默跳过）。
    ///
    /// 搜索词分三轮（由宽到窄**倒过来**：先最精确，再降级）：
    ///   ① `SearchQueryVariants.queries` 给的精确/去括号/括号歌手版本
    ///   ② 兜底：**只搜歌名**（2026-12-10《海阔天空》——榜单歌手写「Beyond」，
    ///      但搜索里它常以「BEYOND」「Beyond（黄家驹）」出现，带着歌手反而搜不到；歌手闸仍在，所以不会放宽身份）
    static func song(for seed: TrackSeed) async -> Song? {
        guard !seed.isEmpty else { return nil }
        var queries = Array(SearchQueryVariants.queries(name: seed.title, singer: seed.singer)
            .prefix(maxQueries))
        let titleOnly = seed.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !titleOnly.isEmpty, !queries.contains(titleOnly) {
            queries.append(titleOnly)
        }

        for query in queries {
            let result = await SearchService.shared.searchRanked(keyword: query,
                                                                 limit: candidateLimit)
            if let hit = TrackSeedMatch.pick(from: result.songs, seed: seed) {
                return TrackSeedMatch.rebuild(seed: seed, candidate: hit)
            }
            // 这一档没有合格的：换下一个搜索词再试（不同措辞会捞出不同候选）
        }
        return nil
    }
}
