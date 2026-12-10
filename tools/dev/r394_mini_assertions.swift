// r394 迷你自测（2026-12-10 v2.4.202）：老板这天报的两个问题 + 新立的「一套引擎」
//
//   ① B站榜「显示的身份」和「取流的歌」必须是同一条：
//      - DJ 版必须被拒（旧口径 `contains` 会放行）
//      - 带剧名的长名必须被拒（旧口径会放行，播出来跟榜单对不上）
//      - 同名同歌手必须收
//      - 韩文歌名/繁简/大小写差异必须收（否则整类歌没源）
//   ② 识曲播放列表只有一首：`QueueScope` 点行 = 这一列当队列
//
// 为什么单独编：本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func song(_ name: String, _ singer: String, id: String = "x",
          album: String = "", pic: String? = nil,
          platform: MusicPlatform = .qq,
          mark: OriginalMark? = nil, form: OriginalForm = .studio) -> Song {
    let info = mark.map { OriginalInfo(source: platform.rawValue, mark: $0,
                                       form: form, primary: true) }
    return Song.make(platform: platform, platformID: id, name: name, singer: singer,
                     album: album, duration: 200, picURL: pic, original: info)
}

print("— ① 榜单条目 → 真源：版本闸（2026-12-10 录屏「我乘着风飞过来」播成 DJ 版）")
let flySeed = TrackSeed(title: "我乘着风飞过来", singer: "洪辰,宁恒宇", album: "熊出没之熊心归来")
let dj = song("我乘着风飞过来 (DJ 阿若版)", "洪辰;宁桓宇", id: "dj")
check("DJ 版被版本闸拒", TrackSeedMatch.rejectReason(seed: flySeed, candidate: dj) == .versionGate,
      String(describing: TrackSeedMatch.rejectReason(seed: flySeed, candidate: dj)))

let live = song("我乘着风飞过来 (Live)", "洪辰;宁桓宇", id: "live")
check("Live 版被版本闸拒", TrackSeedMatch.rejectReason(seed: flySeed, candidate: live) == .versionGate,
      String(describing: TrackSeedMatch.rejectReason(seed: flySeed, candidate: live)))

let original = song("我乘着风飞过来", "洪辰、宁桓宇、熊出没", id: "orig")
check("同名原唱被收", TrackSeedMatch.rejectReason(seed: flySeed, candidate: original) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: flySeed, candidate: original)))

check("候选里 DJ 版排在前面也挑原唱",
      TrackSeedMatch.pick(from: [dj, original], seed: flySeed)?.platformID == "orig",
      TrackSeedMatch.pick(from: [dj, original], seed: flySeed)?.platformID ?? "nil")

print("— ① 榜单条目 → 真源：歌名判据（录屏「勇气」播成带剧名的长名、封面空白）")
let braveSeed = TrackSeed(title: "勇气", singer: "梁静茹", album: "勇气")
let longName = song("勇气-《侠女闯天关》电视剧片尾曲 | 《出水芙蓉》电视剧片尾曲", "梁静茹", id: "long")
check("带剧名的长名被拒（旧 contains 口径会放行）",
      TrackSeedMatch.rejectReason(seed: braveSeed, candidate: longName) == .titleMismatch,
      String(describing: TrackSeedMatch.rejectReason(seed: braveSeed, candidate: longName)))

let clean = song("勇气", "梁静茹", id: "clean", album: "勇气", pic: "https://p/qq.jpg")
check("同名对上就收", TrackSeedMatch.rejectReason(seed: braveSeed, candidate: clean) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: braveSeed, candidate: clean)))
let official = song("勇气", "梁静茹", id: "official", album: "勇气",
                    mark: .original, form: .studio)
check("平台标原唱 + 专辑一致 → 命中等级最好",
      TrackSeedMatch.grade(seed: braveSeed, candidate: official)
        < TrackSeedMatch.grade(seed: braveSeed, candidate: clean),
      "\(TrackSeedMatch.grade(seed: braveSeed, candidate: official)) vs \(TrackSeedMatch.grade(seed: braveSeed, candidate: clean))")

print("— ① 冒充原唱的翻唱只许「垫底」，不许一票否决（12-10《雨爱》/《海阔天空》）")
let yuAiSeed = TrackSeed(title: "雨爱", singer: "杨丞琳", album: "雨爱")
let fake = song("雨爱", "杨丞琳", id: "fake", album: "", mark: .cover)
let realOne = song("雨爱", "杨丞琳", id: "real", album: "雨爱", mark: .original)
check("翻唱仍然留在候选里（不因为标注被一票否决）",
      TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: fake) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: fake)))
check("翻唱的命中等级一定比真原唱差",
      TrackSeedMatch.grade(seed: yuAiSeed, candidate: fake)
        > TrackSeedMatch.grade(seed: yuAiSeed, candidate: realOne),
      "\(TrackSeedMatch.grade(seed: yuAiSeed, candidate: fake)) vs \(TrackSeedMatch.grade(seed: yuAiSeed, candidate: realOne))")
check("翻唱排在前面也挑原唱",
      TrackSeedMatch.pick(from: [fake, realOne], seed: yuAiSeed)?.platformID == "real",
      TrackSeedMatch.pick(from: [fake, realOne], seed: yuAiSeed)?.platformID ?? "nil")
check("整期只有一条（哪怕被标翻唱）也照样能播，不再判「没找到原曲」",
      TrackSeedMatch.pick(from: [fake], seed: yuAiSeed)?.platformID == "fake",
      TrackSeedMatch.pick(from: [fake], seed: yuAiSeed)?.platformID ?? "nil")
let liveMarked = song("雨爱", "杨丞琳", id: "live", album: "雨爱", mark: .variant, form: .live)
check("平台标的 Live 也排在本号后面、但不被一票否决",
      TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: liveMarked) == nil
        && TrackSeedMatch.grade(seed: yuAiSeed, candidate: liveMarked)
            > TrackSeedMatch.grade(seed: yuAiSeed, candidate: realOne),
      String(describing: TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: liveMarked)))
let liveSeed = TrackSeed(title: "雨爱 (Live)", singer: "杨丞琳", album: "雨爱")
check("榜单自己就是 Live → 同样的 Live 候选要收",
      TrackSeedMatch.rejectReason(seed: liveSeed, candidate: liveMarked) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: liveSeed, candidate: liveMarked)))

print("— ① 男声/高品质翻唱必须被版本闸拦（12-10 酷我第 6 条「雨爱 (高品质男声)」）")
let maleCover = song("雨爱 (高品质男声)", "杨丞琳", id: "male")
check("「(高品质男声)」被版本闸拒",
      TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: maleCover) == .versionGate,
      String(describing: TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: maleCover)))
let hqOnly = song("雨爱 (高音质母带)", "杨丞琳", id: "hq")
check("「(高音质/母带)」被版本闸拒",
      TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: hqOnly) == .versionGate,
      String(describing: TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: hqOnly)))
let cleanYuAi = song("雨爱", "杨丞琳", id: "yuai-clean", album: "雨爱", mark: .original)
check("干净原唱仍然收", TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: cleanYuAi) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: yuAiSeed, candidate: cleanYuAi)))
check("整批里有原唱就绝不会挑到男声版",
      TrackSeedMatch.pick(from: [maleCover, cleanYuAi], seed: yuAiSeed)?.platformID == "yuai-clean",
      TrackSeedMatch.pick(from: [maleCover, cleanYuAi], seed: yuAiSeed)?.platformID ?? "nil")

print("— ① 不能把整类歌误杀（繁简 / 大小写 / 韩文译名括号）")
let seaSeed = TrackSeed(title: "海阔天空", singer: "Beyond", album: "乐与怒")
let seaCand = song("海阔天空", "BEYOND", id: "sea")
check("歌手大小写不同仍然收", TrackSeedMatch.rejectReason(seed: seaSeed, candidate: seaCand) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: seaSeed, candidate: seaCand)))

let loveSeed = TrackSeed(title: "연애의 조건(LOVE OPTIONS)", singer: "BESTie")
let loveCand = song("연애의 조건 (Love Options)", "BESTie", id: "love")
check("括号里的英文译名不影响身份键", TrackSeedMatch.rejectReason(seed: loveSeed, candidate: loveCand) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: loveSeed, candidate: loveCand)))

let zhuanSeed = TrackSeed(title: "蓄势 ~GEAR UP~", singer: "某歌手")
let zhuanCand = song("蓄勢 ～GEAR UP～", "某歌手", id: "zhuan")
check("繁简 + 全角波浪线折平后算同一首", TrackSeedMatch.rejectReason(seed: zhuanSeed, candidate: zhuanCand) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: zhuanSeed, candidate: zhuanCand)))

let noSingerSeed = TrackSeed(title: "小跳蛙", singer: "")
let wrongSinger = song("小跳蛙", "青蛙乐队", id: "frog")
check("榜单没歌手时不拿歌手拦", TrackSeedMatch.rejectReason(seed: noSingerSeed, candidate: wrongSinger) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: noSingerSeed, candidate: wrongSinger)))

print("— ① 歌名判据用全局 titleEvidence（12-10《海阔天空》被判没找到原曲）")
let oldSongSeed = TrackSeed(title: "手写的从前", singer: "周杰伦")
let longer = song("手写的从前-优酸乳广告曲", "周杰伦", id: "longer")
check("长副标题算同一首歌（短名≥4字被包含，v2.4.117 口径）",
      TrackSeedMatch.rejectReason(seed: oldSongSeed, candidate: longer) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: oldSongSeed, candidate: longer)))
let haiSeed = TrackSeed(title: "海阔天空", singer: "Beyond", album: "乐与怒")
let hai = song("海阔天空", "BEYOND", id: "hai", album: "乐与怒", mark: .original)
check("《海阔天空》这种四家都有的老歌必须收", TrackSeedMatch.rejectReason(seed: haiSeed, candidate: hai) == nil,
      String(describing: TrackSeedMatch.rejectReason(seed: haiSeed, candidate: hai)))
check("短名（2 字）不靠包含放行：〈勇气〉不会落到长名那条",
      TrackSeedMatch.rejectReason(seed: braveSeed, candidate: longName) == .titleMismatch,
      String(describing: TrackSeedMatch.rejectReason(seed: braveSeed, candidate: longName)))

let otherSinger = song("勇气", "别的歌手", id: "other")
check("歌手零交集就拒", TrackSeedMatch.rejectReason(seed: braveSeed, candidate: otherSinger) == .singerMismatch,
      String(describing: TrackSeedMatch.rejectReason(seed: braveSeed, candidate: otherSinger)))

print("— ① 改写：显示必须等于「实际取流的那条」（12-10 第三次《雨爱》）")
let biliCover = "https://i0.hdslb.com/bfs/music/cover.jpg"
let seeded = TrackSeed(title: "勇气", singer: "梁静茹", album: "勇气", cover: biliCover)
let rebuilt = TrackSeedMatch.rebuild(seed: seeded, candidate: clean)
check("歌名取真源（看到的就是听到的）", rebuilt.name == clean.name, rebuilt.name)
check("歌手取真源", rebuilt.singer == clean.singer, rebuilt.singer)
check("专辑取真源", rebuilt.album == clean.album, rebuilt.album)
check("真源有封面就用真源的（不再拿榜单图顶替）",
      rebuilt.picURL == clean.picURL, rebuilt.picURL ?? "nil")
check("平台与 platformID 是真源（取流/缓存/下载都指这条）",
      rebuilt.platform == .qq && rebuilt.platformID == "clean",
      "\(rebuilt.platform.rawValue)_\(rebuilt.platformID)")
check("真源没封面时才退到榜单封面",
      TrackSeedMatch.rebuild(seed: seeded,
                             candidate: song("勇气", "梁静茹", id: "y", pic: nil)).picURL == biliCover,
      "nil")

print("— ② 点行 = 这一列当队列（识曲播放列表只有一首的病根）")
let a = song("A", "a", id: "a")
let b = song("B", "b", id: "b")
let c = song("C", "c", id: "c")
let three = [a, b, c]
let fromB = QueueScope.pair(three, tapped: b)
check("点第 2 行 → 整个列表进队列", fromB.songs.count == 3, "\(fromB.songs.count)")
check("起点是点中的那一首", fromB.index == 1, "\(fromB.index)")
let outside = song("Z", "z", id: "z")
let single = QueueScope.pair(three, tapped: outside)
check("点的不在列表里 → 退回单曲（与旧行为一致）", single.songs.count == 1 && single.index == 0,
      "\(single.songs.count)/\(single.index)")
let dup = [a, b, a]
let dupPair = QueueScope.pair(dup, tapped: a)
check("列表里有重复同一首 → 取第一条", dupPair.index == 0, "\(dupPair.index)")
let emptyPair = QueueScope.pair([], tapped: a)
check("空列表 → 单曲", emptyPair.songs.count == 1 && emptyPair.index == 0,
      "\(emptyPair.songs.count)/\(emptyPair.index)")

print("— ③ B站榜「随机」必须真的随机（老板 12-10：随机和播放全部一样）")
let ids = ["i0", "i1", "i2", "i3"]
let noCurrent = ShuffleStart.index(ids: ids, currentID: nil) { $0.lowerBound }
check("随机起点取自整期（不再是写死的第 1 名）", noCurrent == 0, "\(noCurrent ?? -1)")
let laterPick = ShuffleStart.index(ids: ids, currentID: nil) { _ in 2 }
check("换个随机数就换个起点", laterPick == 2, "\(laterPick ?? -1)")
let skipCurrent = ShuffleStart.index(ids: ids, currentID: "i0") { $0.lowerBound }
check("不会抽到正在播的那一首", skipCurrent == 1, "\(skipCurrent ?? -1)")

print("")
if fail.isEmpty {
    print("✅ 全部通过：\(pass) 条")
    exit(0)
} else {
    print("❌ 通过 \(pass) / 失败 \(fail.count)")
    for f in fail { print("   · \(f)") }
    exit(1)
}
