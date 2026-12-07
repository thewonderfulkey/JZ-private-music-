// r380 迷你自测（2026-12-07 v2.4.190）：最近播放"查看全部" + 歌单广场来源切换
//   ① 最近播放库里有 50 首，模块只露 8 首且没有入口 → 补「查看全部」+ 整页列表
//   ② 歌单广场「查看全部」只有酷我 → 顶部加「酷我 / 网易」来源选择
//   另外钉住：新加的行必须走全局短按反馈（`.plain` + flash + tapFlashRow），
//   不许再出现 `.buttonStyle(.rowPress*)`（R5）。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

let views = "ios/JZMusicHelper/Views/"
let discover = try String(contentsOfFile: views + "DiscoverView.swift", encoding: .utf8)
let square = try String(contentsOfFile: views + "PlaylistSquareView.swift", encoding: .utf8)
let cards = try String(contentsOfFile: views + "DiscoverCards.swift", encoding: .utf8)

print("— 最近播放：查看全部")
check("发现页有「查看全部」指向 RecentPlaysView",
      discover.contains("NavigationLink(\"查看全部\") { RecentPlaysView() }"))
check("RecentPlaysView 定义在 DiscoverView.swift 里",
      discover.contains("struct RecentPlaysView: View"))
check("整页遍历的是完整 recentSongs（不是 prefix(8)）",
      discover.contains("ForEach(Array(library.recentSongs.enumerated())"))
check("点一首用整份最近播放当队列",
      discover.contains("player.play(queue: queue, startAt: index)"))
let queueIdx = discover.range(of: "let queue = library.recentSongs")?.lowerBound
let recordIdx = discover.range(of: "library.recordPlayed(song)\n")?.lowerBound
check("队列快照在 recordPlayed 之前取（索引不会错位）",
      queueIdx != nil && (recordIdx.map { queueIdx! < $0 } ?? true))
check("新行走全局短按反馈", discover.contains(".tapFlashRow(song.id)"))

print("— 歌单广场：酷我 / 网易")
check("有来源枚举", square.contains("private enum Source: String, CaseIterable, Identifiable"))
check("来源标题是酷我/网易", square.contains("self == .kuwo ? \"酷我\" : \"网易\""))
check("顶部渲染来源 chips", square.contains("ForEach(Source.allCases)"))
check("切到网易会确保数据", square.contains("discoverFeed.loadNeteasePlaylistsIfNeeded()"))
check("网易档有自己的网格", square.contains("private var neteaseContent"))
check("网易卡片点进去是 NeteasePlaylistView",
      square.contains("NeteasePlaylistView(playlistID: brief.id, fallbackTitle: brief.name)"))
check("网易卡片组件存在", cards.contains("struct NeteasePlaylistGridCard: View"))
check("网易没有热门/最新两档（只在酷我显示）",
      square.contains("if source == .kuwo {\n                    chips\n                }"))
check("下拉刷新按来源分流", square.contains("case .netease: await discoverFeed.refreshNeteasePlaylists()"))

print("— 回归：新面子里没有旧行按压样式")
var bad: [String] = []
for (name, text) in [("DiscoverView", discover), ("PlaylistSquareView", square), ("DiscoverCards", cards)] {
    for line in text.split(whereSeparator: { $0.isNewline }) {
        if line.contains(".buttonStyle(.rowPress") { bad.append("\(name): \(line)") }
    }
}
check("没有 .buttonStyle(.rowPress*)", bad.isEmpty, bad.joined(separator: " | "))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
