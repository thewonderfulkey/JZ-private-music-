// r377 迷你自测（2026-12-07 v2.4.187）：全局下线长按
//   ① 按压动画只保留短按（长按亮区/门槛/几何整段删除）
//   ② 全局不许再有"长按才生效"的功能（.contextMenu / onLongPressGesture）
//   ③ 下载页的行用 .rowPressSwipeable（保留系统触摸犹豫，左滑才拖得动）
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 按压：只剩短按一条时间轴")
check("起手 52%", abs(PressTiming.washStartWidth - 0.52) < 1e-9)
check("0.16s 铺满", abs(PressTiming.washExpand - 0.16) < 1e-9)
check("0.10s 亮度到位（比宽度先到）",
      abs(PressTiming.washAlphaIn - 0.10) < 1e-9
        && PressTiming.washAlphaIn < PressTiming.washExpand)
check("18% 亮", abs(PressTiming.washAlphaTap - 0.18) < 1e-9)
check("松手 0.17s 淡掉", abs(PressTiming.tapFade - 0.17) < 1e-9)
check("最短可见 0.16s 还在", abs(PressTiming.minVisible - 0.16) < 1e-9)

print("— 长按功能全下线（源码级）")
let root = "ios/JZMusicHelper/Views/"
let files = ["SearchTabView.swift", "LibraryView.swift", "DownloadsTabView.swift",
             "MyPlaylistViews.swift", "SleepView.swift"]
var leftovers: [String] = []
for f in files {
    let s = try String(contentsOfFile: root + f, encoding: .utf8)
    for line in s.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        if line.contains(".contextMenu") || line.contains("onLongPressGesture") {
            leftovers.append("\(f): \(line.trimmingCharacters(in: .whitespaces))")
        }
    }
}
check("没有 .contextMenu / onLongPressGesture", leftovers.isEmpty,
      leftovers.joined(separator: " | "))

print("— 左滑：下载行保留系统触摸犹豫")
let dl = try String(contentsOfFile: root + "DownloadsTabView.swift", encoding: .utf8)
check("已下载行用 .rowPressSwipeable", dl.contains(".buttonStyle(.rowPressSwipeable)"))
check("下载页没有 .rowPressToPage 的行", !dl.contains(".buttonStyle(.rowPressToPage)"))
check("左滑按钮显式 .automatic", dl.contains(".buttonStyle(.automatic)"))

print("— 删除入口仍在（长按下线后靠显式按钮）")
let sleep = try String(contentsOfFile: root + "SleepView.swift", encoding: .utf8)
check("助眠组合有 ✕ 删除", sleep.contains("xmark.circle.fill") && sleep.contains("store.delete(p.id)"))
let pl = try String(contentsOfFile: root + "MyPlaylistViews.swift", encoding: .utf8)
check("歌单详情页有删除按钮", pl.contains("accessibilityLabel(\"删除歌单") && pl.contains("store.remove(id)"))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
