// r378 迷你自测（2026-12-07 v2.4.188）：下载页"点了没反馈"修复
//   背景：那几行为了让左滑能拖，必须保留 `delaysContentTouches`，于是 `isPressed` 来得太晚，
//   快速点按看不到亮带。现在改成**行动作触发回放**（`TapFlashBand`），不动任何手势。
//   要求：全 App 仍然只有一套短按反馈参数；下载页不许再挂行按压样式。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 全局只有一套短按参数")
check("起手 52%", abs(PressTiming.washStartWidth - 0.52) < 1e-9)
check("0.16s 铺满", abs(PressTiming.washExpand - 0.16) < 1e-9)
check("0.10s 到 18% 亮",
      abs(PressTiming.washAlphaIn - 0.10) < 1e-9 && abs(PressTiming.washAlphaTap - 0.18) < 1e-9)
check("0.17s 淡掉", abs(PressTiming.tapFade - 0.17) < 1e-9)

let comp = try String(contentsOfFile: "ios/JZMusicHelper/Views/Components.swift",
                      encoding: .utf8)
let dl = try String(contentsOfFile: "ios/JZMusicHelper/Views/DownloadsTabView.swift",
                    encoding: .utf8)

print("— 下载页：系统样式 + 行动作回放")
check("下载行的样式是 .plain", dl.contains(".buttonStyle(.plain)"))
check("下载页不再出现行按压样式", !dl.contains(".buttonStyle(.rowPress"))
check("行背景挂了 TapFlashBand", dl.contains("TapFlashBand().id(tapToken)"))
check("行动作里先回放一次", dl.contains("showTapFlash(item.id)"))
check("同一行连点能重播（token +1）", dl.contains("tapToken &+= 1"))
check("Components 里定义了 TapFlashBand", comp.contains("struct TapFlashBand"))
check("Components 里不再有 rowPressSwipeable/snappyTouch",
      !comp.contains("rowPressSwipeable") && !comp.contains("snappyTouch"))

print("— 左滑三项仍在")
check("左滑按钮明确 .automatic", dl.contains(".buttonStyle(.automatic)"))
check("swipeActions 仍在", dl.contains(".swipeActions(edge: .trailing)"))
check("List 上没有 .buttonStyle(.borderless)", !dl.contains(".buttonStyle(.borderless)"))

print("— 长按仍为下线状态")
var leftovers: [String] = []
let views = "ios/JZMusicHelper/Views/"
for f in ["SearchTabView.swift", "LibraryView.swift", "DownloadsTabView.swift",
          "MyPlaylistViews.swift", "SleepView.swift"] {
    let s = try String(contentsOfFile: views + f, encoding: .utf8)
    for line in s.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        if line.contains(".contextMenu") || line.contains("onLongPressGesture") {
            leftovers.append("\(f): \(line.trimmingCharacters(in: .whitespaces))")
        }
    }
}
check("没有长按功能残留", leftovers.isEmpty, leftovers.joined(separator: " | "))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
