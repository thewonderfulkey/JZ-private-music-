// r376 迷你自测（2026-12-07 v2.4.186）：左滑第三修
//   本轮**不碰**按压手感（短按/长按一个数都没动），只修左滑：
//   根级 `.buttonStyle(.press)` 会传染到 `swipeActions` 里的按钮，必须在那几个按钮上
//   显式 `.buttonStyle(.automatic)` 还原成系统默认样式（`.plain` / `.borderless` 都不行）。
//   顺带把"短按/长按没被动过"钉成断言，防止修左滑的时候又把动画改坏。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 断言：短按/长按这一轮一个数都没动")
check("长按门槛 0.30s", abs(PressTiming.washFillStart - 0.30) < 1e-9,
      "\(PressTiming.washFillStart)")
check("长按生长 0.80s", abs(PressTiming.washFill - 0.80) < 1e-9,
      "\(PressTiming.washFill)")
check("短按底色 0.18 / 长按最终 0.37",
      abs(PressTiming.washAlphaTap - 0.18) < 1e-9
        && abs(PressTiming.washAlphaHold - 0.37) < 1e-9)
check("起手 52%、短按 0.16s 铺满",
      abs(PressTiming.washStartWidth - 0.52) < 1e-9
        && abs(PressTiming.washExpand - 0.16) < 1e-9)
check("长按亮区起手 33%、锚点 0.41、弧半径 85",
      abs(PressTiming.washFillRatio - 0.33) < 1e-9
        && abs(PressTiming.washAnchor - 0.41) < 1e-9
        && PressTiming.washArcRadius >= 60)
check("几何仍是满弧 + 圆头出界（长满齐边）",
      PressWashGeometry.overshoot(radius: Double(PressTiming.washArcRadius), rowHeight: 72)
        > PressWashGeometry.arcInset(radius: Double(PressTiming.washArcRadius),
                                     halfHeight: 36))

print("— 断言：左滑（行必须保留系统触摸犹豫）")
let dl = try String(contentsOfFile: "ios/JZMusicHelper/Views/DownloadsTabView.swift",
                    encoding: .utf8)
check("已下载行用 .rowPressSwipeable（不关 delaysContentTouches）",
      dl.contains(".buttonStyle(.rowPressSwipeable)"))
check("下载页不再有行用 .rowPressToPage（那会重新关掉触摸犹豫）",
      !dl.contains(".buttonStyle(.rowPressToPage)"))
check("左滑按钮带显式 .automatic（逐块的精确计数交给 check_ui_hygiene 的 R3）",
      dl.contains(".buttonStyle(.automatic)"))
check("左滑按钮不再用 .plain 打补丁",
      !dl.contains(".tint(Color.gray)\n                        .buttonStyle(.plain)"))
check("List 上不再挂 .borderless（那也是自定义样式，会传染）",
      !dl.contains(".buttonStyle(.borderless)"))

let comp = try String(contentsOfFile: "ios/JZMusicHelper/Views/Components.swift",
                      encoding: .utf8)
check("探针按 snappyTouch 分流（isRow && snappyTouch）",
      comp.contains("if isRow && snappyTouch {"))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
