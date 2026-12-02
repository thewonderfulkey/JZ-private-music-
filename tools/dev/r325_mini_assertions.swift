// r325 迷你自测（2026-12-02 v2.4.147）：歌手大全「搜索歌手」
//
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止，后面的断言跑不到；
// 这里用同一批源文件、只替换 main，把本轮新增的纯逻辑钉一遍：
//   ① 酷我两层转义还原（合唱的 & 被转义了两层）
//   ② 合唱按位置拆歌手 / 名字与 id 数量对不上时的兜底
//   ③ 匹配档位（完全同名 > 前缀 > 包含 > 只命中外文名）
//   ④ 去重 + 降噪（只挂一首的粉丝号必须丢）
//   ⑤ 头像拼接 / 搜歌端点形状
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

let escTwo = String(repeating: "\\", count: 2)
let escFour = String(repeating: "\\", count: 4)

print("— 转义还原")
check("两层（4 个反斜杠）→ &",
      ArtistSearchRules.unescape("周杰伦" + escFour + "u0026Lara梁心颐") == "周杰伦&Lara梁心颐",
      ArtistSearchRules.unescape("周杰伦" + escFour + "u0026Lara梁心颐"))
check("单层（2 个反斜杠）→ &",
      ArtistSearchRules.unescape("周杰伦" + escTwo + "u0026费玉清") == "周杰伦&费玉清",
      ArtistSearchRules.unescape("周杰伦" + escTwo + "u0026费玉清"))
check("没有反斜杠的串原样返回",
      ArtistSearchRules.unescape("周杰伦") == "周杰伦")
check("普通反斜杠不吞字",
      ArtistSearchRules.unescape("a\\b") == "a\\b",
      ArtistSearchRules.unescape("a\\b"))

print("— 归一化")
check("标点/空格/大小写", ArtistSearchRules.squash("G.E.M. 邓紫棋") == "gem邓紫棋",
      ArtistSearchRules.squash("G.E.M. 邓紫棋"))
check("空串归一化还是空", ArtistSearchRules.squash("  . ").isEmpty,
      ArtistSearchRules.squash("  . "))

print("— 合唱拆分")
let duet = ArtistSearchRules.entries(names: ["周杰伦", "Lara梁心颐"], ids: ["336", "9088"],
                                     primaryID: "336")
check("按位置配 id", duet.count == 2 && duet[0].id == "336" && duet[1].id == "9088", "\(duet)")
check("名字与 id 数量对不上时第一位用主 id",
      ArtistSearchRules.entries(names: ["周杰伦", "潘儿"], ids: [], primaryID: "336").map(\.id)
          == ["336", ""],
      "\(ArtistSearchRules.entries(names: ["周杰伦", "潘儿"], ids: [], primaryID: "336").map(\.id))")
check("只有 id 没有名字 → 空", ArtistSearchRules.entries(names: [], ids: ["336"],
                                                    primaryID: "336").isEmpty)

print("— 搜歌结果 → 歌手")
let fixture: [[String: String]] = [
    ["ARTIST": "周杰伦", "ARTISTID": "336", "allartistid": "336",
     "AARTIST": "Jay Chou", "web_artistpic_short": "120/s4s56/58/291211030.jpg"],
    ["ARTIST": "周杰伦", "ARTISTID": "336", "allartistid": "336",
     "AARTIST": "Jay Chou", "web_artistpic_short": "120/s4s56/58/291211030.jpg"],
    ["ARTIST": "周杰伦", "ARTISTID": "336", "allartistid": "336", "AARTIST": "Jay Chou"],
    ["ARTIST": "周杰伦" + escFour + "u0026Lara梁心颐", "ARTISTID": "336",
     "allartistid": "336" + escFour + "u00269088", "AARTIST": "Jay Chou"],
    ["ARTIST": "周杰伦子(微唱)", "ARTISTID": "7502481", "allartistid": "7502481",
     "web_artistpic_short": "240/44/7/153990686.jpg"],
    ["ARTIST": "陈家伦", "ARTISTID": "9999", "allartistid": "9999",
     "AARTIST": "Jay Chou Tribute"],
    ["ARTIST": "陈家伦", "ARTISTID": "9999", "allartistid": "9999",
     "AARTIST": "Jay Chou Tribute"],
    ["ARTIST": "林宥嘉", "ARTISTID": "5555", "allartistid": "5555"],
]

let hits = ArtistSearchRules.artists(records: fixture, keyword: "周杰伦")
check("完全同名排第一", hits.first?.id == "336" && hits.first?.name == "周杰伦",
      "\(hits.prefix(3).map { "\($0.id):\($0.name)" })")
check("同一歌手多首只出一条", hits.filter { $0.id == "336" }.count == 1,
      "\(hits.filter { $0.id == "336" }.count)")
check("只挂一首的粉丝号被丢掉", !hits.contains { $0.id == "7502481" }, "\(hits.map(\.id))")
check("合唱里不相关的另一位不混进来", !hits.contains { $0.id == "9088" }, "\(hits.map(\.id))")
check("完全无关的歌手不收", !hits.contains { $0.id == "5555" }, "\(hits.map(\.id))")
check("头像拼成完整 https URL",
      hits.first?.picURL == "https://img1.kuwo.cn/star/starheads/120/s4s56/58/291211030.jpg",
      hits.first?.picURL ?? "nil")
check("搜索出来的歌手 fans=0、外文名带上",
      hits.first?.fans == 0 && hits.first?.alias == "Jay Chou",
      "fans=\(hits.first?.fans ?? -1) alias=\(hits.first?.alias ?? "nil")")
check("空关键词不出结果",
      ArtistSearchRules.artists(records: fixture, keyword: "   ").isEmpty)
check("limit 生效",
      ArtistSearchRules.artists(records: fixture, keyword: "jay", limit: 1).count == 1,
      "\(ArtistSearchRules.artists(records: fixture, keyword: "jay").count)")

let aliasHits = ArtistSearchRules.artists(records: fixture, keyword: "jay")
check("拼音/外文名也搜得到", aliasHits.contains { $0.id == "336" }, "\(aliasHits.map(\.id))")

print("— 原样文本端到端")
let raw = "{'abslist':["
    + "{'AARTIST':'Jay&nbsp;Chou','ARTIST':'周杰伦','ARTISTID':'336','MUSICRID':'MUSIC_156522',"
    + "'SONGNAME':'简单爱','web_artistpic_short':'120/s4s56/58/291211030.jpg'},"
    + "{'AARTIST':'Jay&nbsp;Chou','ARTIST':'周杰伦','ARTISTID':'336','MUSICRID':'MUSIC_156523',"
    + "'SONGNAME':'七里香','web_artistpic_short':'120/s4s56/58/291211030.jpg'}"
    + "]}"
let parsed = KuwoArtist.parseArtists(searchText: raw, keyword: "周杰伦")
check("解析出 1 位歌手", parsed.count == 1 && parsed.first?.id == "336", "\(parsed.map(\.id))")
check("名字是干净的（没有 &nbsp;）", parsed.first?.name == "周杰伦", parsed.first?.name ?? "nil")

let url = KuwoArtist.searchURL(keyword: "周杰伦")
check("搜歌端点 = search.kuwo.cn/r.s + ft=music",
      url.hasPrefix("https://search.kuwo.cn/r.s?") && url.contains("ft=music"), url)
check("必须带 vipver（不带会回一堆 UGC 翻唱）", url.contains("vipver="), url)

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  ✗ \(f)") }
    exit(1)
}
