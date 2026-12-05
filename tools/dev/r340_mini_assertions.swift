// r340 迷你自测（2026-12-05 v2.4.162）：歌手搜索统一 + 选人小窗（第五十八轮）
//
// 老板这轮两句话：
//   ① 搜「黄霄云」搜不到、搜「黄霄雲」搜到但头像是别人；从播放页点进去就全对。
//   ② 选人弹窗"窗口非常大、只是很透明"，要小窗、多了能滑，点外面/下滑都能关。
//
// ①的根因是两条腿：歌手大全用搜歌反推（ft=music，头像取歌记录、曲目数 0、不做繁→简），
//   播放页点歌手用歌手档案（ft=artist，真头像/真曲目数）。这里钉住"统一到档案"后的判据。
// ②的根因是我们在 sheet 里又铺了一层跟随 sheet 范围的黑底；这里钉住小窗的高度口径。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 名字匹配：必须做繁→简（老板搜简体、库里存繁体）")
check("简体 query 命中繁体名字",
      ArtistSearchRules.matchScore(name: "黄霄雲", alias: "", query: "黄霄云") == 0,
      "\(String(describing: ArtistSearchRules.matchScore(name: "黄霄雲", alias: "", query: "黄霄云")))")
check("繁体 query 也命中（双向）",
      ArtistSearchRules.matchScore(name: "黄霄云", alias: "", query: "黃霄雲") == 0)
check("前缀档仍然只算前缀",
      ArtistSearchRules.matchScore(name: "周杰伦", alias: "", query: "周杰") == 1)
check("无关的就是无关",
      ArtistSearchRules.matchScore(name: "林俊杰", alias: "", query: "黄霄云") == nil)

print("— 档案排序：官方那位不能被翻唱号挤下去")
let official = KuwoArtist.Artist(id: "256643", name: "黄霄雲", alias: "", picURL: "",
                                 fans: 0, songCount: 642, albumCount: 131)
let cover = KuwoArtist.Artist(id: "777", name: "黄霄雲翻唱", alias: "", picURL: "",
                              fans: 0, songCount: 3, albumCount: 0)
let duplicate = KuwoArtist.Artist(id: "888", name: "黄霄云", alias: "", picURL: "",
                                  fans: 0, songCount: 12, albumCount: 2)
let ranked = KuwoArtist.rankProfiles([cover, duplicate, official], keyword: "黄霄云")
check("精确同名的排第一（曲目多的优先）", ranked.first?.id == "256643", "\(ranked.map(\.id))")
check("前缀档的翻唱号被砍掉（「黄霄雲翻唱」也带同名，但只算前缀）",
      !ranked.contains { $0.id == "777" }, "\(ranked.map(\.id))")
check("同名重复只留曲目多的那个（别让人挑两个同名）", ranked.map(\.id) == ["256643"], "\(ranked.map(\.id))")

print("— 拼音 / 英文名：名字对不上时保留接口原序，不能把人生吞")
let pinyin = KuwoArtist.rankProfiles([official, cover], keyword: "huangxiaoyun")
check("拼音不匹配名字时仍按接口原序给出", pinyin.map(\.id) == ["256643", "777"], "\(pinyin.map(\.id))")
check("英文别名能命中",
      ArtistSearchRules.matchScore(name: "黄霄雲", alias: "Huang Xiaoyun", query: "huang xiaoyun") == 0)

print("— 歌记录头像：只从单人记录取（合唱记录的头像是主唱/配图）")
let chorus: [String: String] = ["ARTIST": "黄霄雲&刘端端", "allartistid": "256643&9999",
                                "ARTISTID": "256643", "web_artistpic_short": "240/bad.jpg"]
let solo: [String: String] = ["ARTIST": "黄霄雲", "allartistid": "256643",
                              "ARTISTID": "256643", "web_artistpic_short": "240/good.jpg"]
let inferred = ArtistSearchRules.artists(records: [chorus, solo], keyword: "黄霄雲")
check("合唱记录的头像不采用，退回单人记录那张",
      inferred.first?.picURL == "https://img1.kuwo.cn/star/starheads/240/good.jpg",
      inferred.first?.picURL ?? "")
let onlyChorus = ArtistSearchRules.artists(records: [chorus], keyword: "黄霄雲")
check("只有合唱记录时宁可留空（界面走首字）", onlyChorus.first?.picURL == "",
      onlyChorus.first?.picURL ?? "")

print("— 选人小窗：最多 4 行，多了窗内滑")
check("2 位歌手 = 168pt", ArtistChooserLayout.contentHeight(rows: 2) == 168,
      "\(ArtistChooserLayout.contentHeight(rows: 2))")
check("4 位歌手 = 320pt", ArtistChooserLayout.contentHeight(rows: 4) == 320)
check("9 位歌手封顶 4 行", ArtistChooserLayout.contentHeight(rows: 9) == 320)
check("4 行不滚", ArtistChooserLayout.scrolls(rows: 4) == false)
check("5 行要滚", ArtistChooserLayout.scrolls(rows: 5) == true)
check("0 行不崩", ArtistChooserLayout.contentHeight(rows: 0) == 16)

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
