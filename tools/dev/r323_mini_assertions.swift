// r323 迷你自测（2026-12-01 第二轮）：原唱形态（片段/现场/录音室）+ 分组键 + 唯一代表
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在歌词解密那节中止；这里只跑本轮新增断言。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func info(_ mark: OriginalMark, form: OriginalForm = .unknown,
          artist: String = "", primary: Bool = true) -> OriginalInfo {
    OriginalInfo(source: "netease", mark: mark, artist: artist, form: form, primary: primary)
}

print("— 形态判定")
check("85 秒 → 片段",
      OriginalRules.form(for: Song.make(platform: .kuwo, platformID: "c1", name: "谁",
                                        singer: "廖俊涛", album: "夏末吧厅",
                                        duration: 85, picURL: nil), reference: 254) == .clip)
check("比参照短 60 秒 → 片段",
      OriginalRules.form(for: Song.make(platform: .qq, platformID: "c2", name: "谁",
                                        singer: "廖俊涛", album: "",
                                        duration: 200, picURL: nil), reference: 260) == .clip)
check("只差 20 秒不算片段",
      OriginalRules.form(for: Song.make(platform: .qq, platformID: "c3", name: "谁",
                                        singer: "廖俊涛", album: "",
                                        duration: 240, picURL: nil), reference: 260) == .studio)
check("标题 Live → 现场",
      OriginalRules.form(for: Song.make(platform: .netease, platformID: "c4", name: "谁 (Live版)",
                                        singer: "廖俊涛", album: "这个人创作LIVE现场辑",
                                        duration: 254, picURL: nil), reference: 254) == .live)
check("第2期 → 现场", OriginalRules.looksLive(title: "谁 (Live)", album: "明日之子 第2期"))
check("巡演 → 现场", OriginalRules.looksLive(title: "谁 (Live)", album: "明日之子全国巡演特辑四"))
check("正常专辑不是现场", !OriginalRules.looksLive(title: "谁", album: "小柯2002"))
check("Alive 不算 Live（词边界）", !OriginalRules.looksLive(title: "Alive", album: ""))

print("— 标签文案")
check("原唱+录音室", OriginalRules.label(info(.original, form: .studio)) == "原唱")
check("原唱+现场", OriginalRules.label(info(.original, form: .live)) == "原唱(Live)")
check("原唱+片段", OriginalRules.label(info(.original, form: .clip)) == "片段")
check("酷狗4 非现场", OriginalRules.label(info(.variant, form: .studio)) == "版本")
check("酷狗4 现场", OriginalRules.label(info(.variant, form: .live)) == "原唱(Live)")
check("翻唱", OriginalRules.label(info(.cover)) == "翻唱")
check("未知", OriginalRules.label(info(.unknown)) == nil)

print("— 继承要过身份闸")
let liveSleeve = Song.make(platform: .netease, platformID: "n1", name: "谁 (Live版)",
                           singer: "廖俊涛", album: "这个人创作LIVE现场辑",
                           duration: 254, picURL: nil, original: info(.original))
let sameCopy = Song.make(platform: .qq, platformID: "q1", name: "谁 (Live版)",
                         singer: "廖俊涛", album: "这个人创作LIVE现场辑",
                         duration: 255, picURL: nil)
let clipCopy = Song.make(platform: .qq, platformID: "q2", name: "谁",
                         singer: "廖俊涛", album: "夏末吧厅", duration: 85, picURL: nil)
let inherited = OriginalRules.inherit([liveSleeve, sameCopy, clipCopy])
check("差 1 秒的同一条录音继承原唱",
      inherited.first(where: { $0.id == sameCopy.id })?.original?.mark == .original)
check("85 秒剪辑不继承",
      inherited.first(where: { $0.id == clipCopy.id })?.original == nil)

print("— 六首同名不同歌不再互相挤")
let liaoLive = Song.make(platform: .netease, platformID: "n2", name: "谁 (Live版)",
                         singer: "廖俊涛", album: "这个人创作LIVE现场辑",
                         duration: 254, picURL: nil, original: info(.original))
let liaoClip = Song.make(platform: .kuwo, platformID: "k1", name: "谁",
                         singer: "廖俊涛", album: "夏末吧厅", duration: 85, picURL: nil)
let xieYuxin = Song.make(platform: .kuwo, platformID: "k2", name: "谁",
                         singer: "谢雨欣", album: "将爱情进行到底 电视剧原声音乐",
                         duration: 236, picURL: nil, original: info(.original))
let xiaoKe = Song.make(platform: .qq, platformID: "q3", name: "谁",
                       singer: "小柯", album: "小柯2002",
                       duration: 260, picURL: nil, original: info(.original))
let promoted = OriginalRules.promote(OriginalRules.refine([liaoClip, xieYuxin, xiaoKe, liaoLive]))
check("同一身份里原唱前置", promoted.first?.id == liaoLive.id)
check("别的歌位置不动",
      promoted.count == 4 && promoted[1].id == xieYuxin.id && promoted[2].id == xiaoKe.id)
check("没标注的 85 秒剪辑不继承、不标、不被前置",
      promoted.first(where: { $0.id == liaoClip.id })?.original == nil)
let markedClip = Song.make(platform: .kuwo, platformID: "k9", name: "谁",
                           singer: "廖俊涛", album: "夏末吧厅",
                           duration: 85, picURL: nil, original: info(.original))
let clipRefined = OriginalRules.refine([markedClip, liaoLive])
check("平台标了原唱但只有 85 秒 → 标「片段」",
      clipRefined.first(where: { $0.id == markedClip.id })
        .flatMap { OriginalRules.searchBadge($0) } == "片段")

print("— 同一首歌只留一条代表")
let veA = Song.make(platform: .netease, platformID: "a", name: "谁 (Live版)",
                    singer: "廖俊涛", album: "这个人创作LIVE现场辑",
                    duration: 254, picURL: nil, original: info(.original))
let veB = Song.make(platform: .kugou, platformID: "b", name: "谁",
                    singer: "廖俊涛", album: "",
                    duration: 223, picURL: nil, original: info(.variant))
let veC = Song.make(platform: .qq, platformID: "c", name: "谁 (Live)",
                    singer: "廖俊涛", album: "明日之子 第2期",
                    duration: 111, picURL: nil, original: info(.original))
let group = OriginalRules.refine([veA, veB, veC])
let badges = group.map { OriginalRules.searchBadge($0) ?? "-" }
check("一组里只有一条挂「原唱…」", badges.filter { $0.hasPrefix("原唱") }.count == 1, "got=\(badges)")
check("挂的是平台标原唱那条", badges.first(where: { $0.hasPrefix("原唱") }) == "原唱(Live)", "got=\(badges)")
check("1:51 节目片段被认成片段",
      group.first(where: { $0.id == veC.id })?.original?.form == .clip, "got=\(badges)")

print("— 识曲卡片")
check("原唱就是 Live → 原唱(Live)",
      OriginalRules.recognizeBadge(original: info(.original, form: .live),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "原唱(Live)")
check("录音室原唱 → 原唱",
      OriginalRules.recognizeBadge(original: info(.original, form: .studio),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "原唱")
check("翻唱+知道原唱 → 翻唱 · 原唱：X",
      OriginalRules.recognizeBadge(original: info(.cover, artist: "廖俊涛"),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "翻唱 · 原唱：廖俊涛")
var notPrimary = info(.original, form: .live)
notPrimary.primary = false
let npSong = Song.make(platform: .qq, platformID: "z", name: "谁", singer: "廖俊涛",
                       album: "", duration: 254, picURL: nil, original: notPrimary)
check("非代表原唱在搜索行不标", OriginalRules.searchBadge(npSong) == nil)
check("但卡片照说", OriginalRules.recognizeBadge(original: notPrimary,
                                              channelSaysCover: false,
                                              candidateLooksVariant: false) == "原唱(Live)")

print("— 老数据兼容")
let legacy = #"{"source":"netease","mark":1,"artist":"","title":"","platformID":""}"#
let decoded = try? JSONDecoder().decode(OriginalInfo.self, from: Data(legacy.utf8))
check("缺 form/primary 仍能解码", decoded != nil, "got=\(String(describing: decoded))")
check("默认 unknown / true", decoded?.form == .unknown && decoded?.primary == true)

print("\n通过 \(pass) / 失败 \(fail.count)")
for f in fail { print("  ✗ \(f)") }
exit(fail.isEmpty ? 0 : 1)
