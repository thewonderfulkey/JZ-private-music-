// r339 迷你自测（2026-12-05 v2.4.161）：合唱选人弹窗重做（第五十七轮）
//
// 老板五条：去掉标题 / 补头像 / 去掉取消 / 行高均匀 / 弹窗压低、多了可滚动。
//
// 头像这条的关键：之前"搜歌手"是**搜歌反推**（ft=music），所以没有头像、曲目数是 0。
// 现在改用酷我的**歌手搜索**（ft=artist）拿真实档案；顺带钉住它的解析——
// 那接口返回的是**单引号伪 JSON**，必须走 KuwoParser.extractAbsList，不能 JSONSerialization。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 歌手档案解析（ft=artist，单引号伪 JSON）")
let sample = "{'BASEPICPATH':'http://img1.kuwo.cn/star/starheads/','abslist':["
    + "{'ARTISTID':'336','ARTIST':'周杰伦','AARTIST':'Jay Chou','PICPATH':'240/s4s56/58/291211030.jpg','SONGNUM':'1705','ALBUMNUM':'45','ARTISTFANS':'1664000'},"
    + "{'ARTISTID':'9088','ARTIST':'Lara梁心颐','AARTIST':'','PICPATH':'','SONGNUM':'187'}"
    + "]}"
let profiles = KuwoArtist.parseArtistProfiles(sample)
check("解析出 2 位", profiles.count == 2, "count=\(profiles.count)")
check("名字/曲目数取到真值",
      profiles.first?.name == "周杰伦" && profiles.first?.songCount == 1705,
      "\(String(describing: profiles.first))")
check("别名取到", profiles.first?.alias == "Jay Chou")
check("头像拼成完整 URL",
      profiles.first?.picURL == "https://img1.kuwo.cn/star/starheads/240/s4s56/58/291211030.jpg",
      profiles.first?.picURL ?? "")
check("没头像时留空（界面走首字+固定色）", profiles.last?.picURL == "")
check("没给 SONGNUM 也不会崩", profiles.last?.songCount == 187)

print("— 匹配逻辑（这轮没动，防回归）")
let jay = KuwoArtist.Artist(id: "336", name: "周杰伦", alias: "Jay Chou", picURL: "",
                            fans: 0, songCount: 1705, albumCount: 45)
let jj = KuwoArtist.Artist(id: "1", name: "林俊杰", alias: "", picURL: "",
                           fans: 0, songCount: 900, albumCount: 30)
check("精确命中", ArtistSearchRules.bestMatch([jj, jay], for: "周杰伦")?.id == "336")
check("繁体也命中", ArtistSearchRules.bestMatch([jj, jay], for: "周杰倫")?.id == "336")
check("没把握返回 nil", ArtistSearchRules.bestMatch([jj, jay], for: "陈奕迅") == nil)

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
