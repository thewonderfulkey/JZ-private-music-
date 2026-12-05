// r342 迷你自测（2026-12-05 v2.4.164）：搜索范围 + 同名歌手去重（第六十轮）
//
// 老板 13:17 截屏/录屏两个问题：
//   ① 搜 waka：只有综合搜索，回来一屏各国的同名 Waka，找不到要的那位。
//      → 搜索页加「综合/歌名/歌手/专辑」四档；歌手档先认人（歌手 id）再列内容。
//   ② `R!N/Gemie` 是双人组合的名字（名字里带 `/`），拆开两段都解析到同一位 → 出两行同名。
//      → 按解析出来的歌手 id 去重。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func song(_ name: String, singer: String, album: String, id: String) -> Song {
    Song(platform: .kuwo, platformID: id, name: name, singer: singer,
         album: album, duration: 240, picURL: nil)
}

let fixture = [
    song("ススメ", singer: "waka", album: "ススメ", id: "1"),
    song("Waka Waka", singer: "Shakira", album: "Listen Up!", id: "2"),
    song("晴天", singer: "周杰伦", album: "叶惠美", id: "3"),
    song("晴天 (Live)", singer: "周杰伦", album: "演唱会", id: "4"),
    song("葉惠美", singer: "周杰伦", album: "葉惠美", id: "5"),
]

print("— 四档范围：只收窄，不改顺序，四档长一个样")
check("综合档原样返回", SearchScopeRules.filter(fixture, scope: .all, keyword: "waka").count == 5)

let byArtist = SearchScopeRules.filter(fixture, scope: .artist, keyword: "waka")
check("歌手档只留歌手名含 waka 的（歌名是什么不管）",
      byArtist.map(\.platformID) == ["1"], "\(byArtist.map(\.name))")
check("歌手档不会因为歌名对得上就留下",
      !byArtist.contains { $0.platformID == "2" }, "\(byArtist.map(\.name))")
check("歌手档大小写不敏感",
      SearchScopeRules.filter(fixture, scope: .artist, keyword: "WAKA").map(\.platformID) == ["1"])

let byTitle = SearchScopeRules.filter(fixture, scope: .title, keyword: "waka")
check("歌名档只留歌名含 waka 的（歌手叫 waka 不算）", byTitle.map(\.platformID) == ["2"],
      "\(byTitle.map(\.name))")
check("歌名档大小写不敏感",
      SearchScopeRules.filter(fixture, scope: .title, keyword: "WAKA").count == 1)
check("歌名档不会因为歌手对得上就留下",
      !SearchScopeRules.filter(fixture, scope: .title, keyword: "周杰伦").contains { $0.platformID == "3" })

let byAlbum = SearchScopeRules.filter(fixture, scope: .album, keyword: "叶惠美")
check("专辑档简体命中繁体专辑（繁→简归一）",
      byAlbum.map(\.platformID) == ["3", "5"], "\(byAlbum.map(\.album))")
check("专辑档不把歌名命中当专辑命中",
      !SearchScopeRules.filter(fixture, scope: .album, keyword: "晴天").contains { $0.platformID == "3" })
check("空关键词不收窄",
      SearchScopeRules.filter(fixture, scope: .title, keyword: "   ").count == 5)

print("— 空态文案说清是哪一档没找到")
check("歌名档", SearchScopeRules.emptyDescription(scope: .title, keyword: "x").contains("歌名"))
check("专辑档", SearchScopeRules.emptyDescription(scope: .album, keyword: "x").contains("专辑"))
check("歌手档", SearchScopeRules.emptyDescription(scope: .artist, keyword: "x").contains("歌手名"))

print("— 同一位歌手只留一行（名字段数 ≠ 人数）")
check("R!N 与 Gemie 都指向同一 id → 去掉第二行",
      ArtistSearchRules.duplicateArtistIndices(["100", "100", "200"]) == [1],
      "\(ArtistSearchRules.duplicateArtistIndices(["100", "100", "200"]))")
check("未收录行（id 为空）各自保留",
      ArtistSearchRules.duplicateArtistIndices(["", "", "300"]).isEmpty)
check("三个不同的人一个都不去",
      ArtistSearchRules.duplicateArtistIndices(["1", "2", "3"]).isEmpty)
check("三个人里两位同名（同一 id）只去后一个",
      ArtistSearchRules.duplicateArtistIndices(["9", "8", "9"]) == [2])

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
