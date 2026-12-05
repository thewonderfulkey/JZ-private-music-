// r336 迷你自测（2026-12-05 v2.4.158）：播放页点歌手（第五十五轮）
//
// 老板：点播放页的歌手 → 进"歌手大全"里这位歌手的页；**找不到就用歌手名去搜索**。
// 这里钉住纯逻辑：名字怎么拆、什么时候算"找到了"。
// 关键一条：**没把握必须返回 nil**——乱开别人的歌手页比搜不到更糟。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func artist(_ id: String, _ name: String, alias: String = "") -> KuwoArtist.Artist {
    KuwoArtist.Artist(id: id, name: name, alias: alias, picURL: "",
                      fans: 0, songCount: 0, albumCount: 0)
}

print("— 拆名字")
check("「、」", ArtistSearchRules.tapNames("周杰伦、袁咏琳") == ["周杰伦", "袁咏琳"],
      "\(ArtistSearchRules.tapNames("周杰伦、袁咏琳"))")
check("「&」", ArtistSearchRules.tapNames("A&B") == ["A", "B"])
check("「／」", ArtistSearchRules.tapNames("A／B") == ["A", "B"])
check("空串不产生名字", ArtistSearchRules.tapNames(" 、 ").isEmpty)

print("— 匹配")
let jay = artist("1", "周杰伦", alias: "Jay Chou")
let gem = artist("2", "G.E.M.邓紫棋", alias: "G.E.M.")
let jj = artist("3", "林俊杰")
let pool = [jj, jay, gem]

check("整串精确", ArtistSearchRules.bestMatch(pool, for: "周杰伦")?.id == "1")
check("外文名精确", ArtistSearchRules.bestMatch(pool, for: "Jay Chou")?.id == "1")
check("合唱取第一位", ArtistSearchRules.bestMatch(pool, for: "周杰伦、袁咏琳")?.id == "1")
check("包含命中", ArtistSearchRules.bestMatch(pool, for: "邓紫棋")?.id == "2")
check("没把握 → nil", ArtistSearchRules.bestMatch(pool, for: "陈奕迅") == nil)
check("空名字 → nil", ArtistSearchRules.bestMatch(pool, for: "  ") == nil)
check("空候选 → nil", ArtistSearchRules.bestMatch([], for: "周杰伦") == nil)

print("— 繁体 / 外文 / 译名 是同一个歌手")
let eason = artist("4", "陈奕迅", alias: "Eason Chan")
let taylor = artist("5", "泰勒·斯威夫特", alias: "Taylor Swift")
let pool2 = [eason, taylor, jj]
check("繁体名 → 简体名", ArtistSearchRules.bestMatch(pool2, for: "陳奕迅")?.id == "4")
check("外文名（别名）→ 中文正名", ArtistSearchRules.bestMatch(pool2, for: "Taylor Swift")?.id == "5")
check("译名（正名）→ 同一位", ArtistSearchRules.bestMatch(pool2, for: "泰勒·斯威夫特")?.id == "5")
check("fold 简繁归一", ArtistSearchRules.fold("周杰倫") == ArtistSearchRules.fold("周杰伦"))

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
