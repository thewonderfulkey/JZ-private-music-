// r382 迷你自测（2026-12-07 v2.4.192）：来源切换改成"文字标签 + 竖线分隔 + 居中"
//   老板："酷我和网易切换要居中，做成类似关注/推荐那样的切换形式，
//          只不过需要在中间加个 | ，UI 样式美化一下，切换动画不变"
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

print("— 文字标签切换组件")
check("组件存在", comp.contains("struct TextSegmentedTabs<Option: Hashable>"))
check("旧的分段滑块已删除", !comp.contains("struct SlidingSegmentedControl"))
check("整排居中", comp.contains(".frame(maxWidth: .infinity, alignment: .center)"))
check("中间有细竖线", comp.contains(".frame(width: 0.5, height: 13)"))
check("选中有一截短下划线", comp.contains(".frame(width: 18, height: 2)"))
check("选中的下划线用朱砂", comp.contains("selected ? Tokens.Palette.vermilion : Color.clear"))
check("选中加粗提亮、未选中压暗",
      comp.contains(".font(.subheadline.weight(selected ? .semibold : .regular))")
        && comp.contains("Color.secondary.opacity(0.72)"))
check("触控区仍 ≥ 44pt", comp.contains(".frame(minHeight: Tokens.Spacing.minTapTarget)"))
check("切换动画没变（同一条软弹簧）",
      comp.contains(".spring(response: 0.36, dampingFraction: 0.87)"))
check("减弱动效回退仍在", comp.contains("reduceMotion ? .easeOut(duration: 0.15)"))
check("仍有选择触感", comp.contains("Haptics.tabChanged()"))

print("— 歌单广场接上了")
check("用 TextSegmentedTabs", square.contains("TextSegmentedTabs(options: Source.allCases"))
check("不再引用旧滑块", !square.contains("SlidingSegmentedControl"))
check("热门/最新仍是胶囊筛选", square.contains("FilterPill(title: option.title, isSelected: sort == option)"))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
