// r381 迷你自测（2026-12-07 v2.4.191）：来源切换改成分段滑块
//   老板："网易 酷我 这按钮太丑了，可以做成 酷我 | 网易 这样滑动的 UI 切换模式吗，
//          羽化一下边缘，柔化一下切换动画。调用设计相关的 skill"
//   设计依据（HIG）：模式切换用 segmented control（一个控件、一块滑块），
//   和「热门 / 最新」那种筛选胶囊区分开；动效用软弹簧，减弱动效时退化。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

let views = "ios/JZMusicHelper/Views/"
let comp = try String(contentsOfFile: views + "Components.swift", encoding: .utf8)
let square = try String(contentsOfFile: views + "PlaylistSquareView.swift", encoding: .utf8)

print("— 分段滑块组件")
check("组件存在", comp.contains("struct SlidingSegmentedControl<Option: Hashable>"))
check("有轨道 + 滑块（Capsule + offset）",
      comp.contains("Capsule(style: .continuous)") && comp.contains(".offset(x: inset + CGFloat(index) * segmentWidth)"))
check("边缘羽化：描边用渐变压到透明",
      comp.contains("LinearGradient(stops: [") && comp.contains(".init(color: Color.primary.opacity(0), location: 0)"))
check("滑块带柔光", comp.contains(".shadow(color: Color.primary.opacity(reduceMotion ? 0 : 0.16)"))
check("软弹簧（response 0.36 / damping 0.87）",
      comp.contains(".spring(response: 0.36, dampingFraction: 0.87)"))
check("减弱动效有回退路径", comp.contains("reduceMotion ? .easeOut(duration: 0.15)"))
check("切换给选择触感", comp.contains("Haptics.tabChanged()"))
check("选中态有无障碍标记", comp.contains("AccessibilityTraits.isSelected"))

print("— 歌单广场接上了")
check("来源改用 SlidingSegmentedControl", square.contains("SlidingSegmentedControl(options: Source.allCases"))
check("来源不再用 FilterPill（只有排序还在用）", square.contains("FilterPill(title: option.title, isSelected: sort == option)"))
check("切到网易仍会确保数据", square.contains("discoverFeed.loadNeteasePlaylistsIfNeeded()"))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
