// r375 迷你自测（2026-12-07 v2.4.185）：本轮三件事
//   ① 短/长按分界：0.08s → 0.30s（轻点不再放出长按亮区）
//   ② 亮带收尾：恢复"满弧 + 圆头出界"齐边（v2.4.184 的"末段收弧"被老板点名和 LP 不一致）
//   ③ 左滑回归：下载 tab 的 List 子树恢复系统默认按钮样式（根级 .press 会灌进 swipeActions）
// 为什么单独编：本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 短按 / 长按的分界")
check("长按门槛 0.30s（轻点 0.08~0.15s 不再触发）",
      abs(PressTiming.washFillStart - 0.30) < 1e-9, "\(PressTiming.washFillStart)")
check("门槛晚于短按底色铺满（先给短按那一层）",
      PressTiming.washFillStart > PressTiming.washExpand,
      "\(PressTiming.washFillStart) vs \(PressTiming.washExpand)")
check("长按生长曲线没动（老板说 182/183 的扩散非常好）",
      abs(PressTiming.washFill - 0.80) < 1e-9, "\(PressTiming.washFill)")
check("按下到长满 ≈ 1.10s（0.30 + 0.80）",
      abs((PressTiming.washFillStart + PressTiming.washFill) - 1.10) < 1e-9,
      "\(PressTiming.washFillStart + PressTiming.washFill)")

print("— 亮带几何：长满靠圆头出界齐边")
let width = 390.0
let rowHeight = 72.0
let fillHalf = PressTiming.washFillRatio / 2
let fillEnd = max(PressTiming.washAnchor, 1 - PressTiming.washAnchor)
let baseHalf = PressTiming.washStartWidth / 2
let over = PressWashGeometry.overshoot(radius: Double(PressTiming.washArcRadius),
                                       rowHeight: rowHeight)
let inset = PressWashGeometry.arcInset(radius: Double(PressTiming.washArcRadius),
                                       halfHeight: rowHeight / 2)

check("超出量盖得住弧的内缩（四角齐边）", over > inset, "over=\(over) inset=\(inset)")

var earlyBad: [String] = []
for k in 0...10 {
    let p = Double(k) / 20
    let span = PressWashGeometry.span(progress: p, startHalf: fillHalf, endHalf: fillEnd,
                                     anchor: PressTiming.washAnchor, width: width,
                                     overshoot: over)
    if !(span.x0 >= -1e-9 && span.x1 <= width + 1e-9 && span.x1 > span.x0) {
        earlyBad.append("\(p)=\(span)")
    }
}
check("前半程两端都在行内（起手不整行闪）", earlyBad.isEmpty, earlyBad.joined(separator: " "))

let full = PressWashGeometry.span(progress: 1, startHalf: fillHalf, endHalf: fillEnd,
                                 anchor: PressTiming.washAnchor, width: width,
                                 overshoot: over)
check("长满盖住整行", full.x0 <= 1e-9 && full.x1 >= width - 1e-9, "\(full)")
check("长满时两端都超出、且超出 > 内缩（不留缺口）",
      -full.x0 > inset && (full.x1 - width) > inset, "span=\(full) inset=\(inset)")

let startSpan = PressWashGeometry.span(progress: 0, startHalf: fillHalf, endHalf: fillEnd,
                                      anchor: PressTiming.washAnchor, width: width,
                                      overshoot: over)
check("长按亮区起手 33%",
      abs((startSpan.x1 - startSpan.x0) / width - PressTiming.washFillRatio) < 0.02,
      "\((startSpan.x1 - startSpan.x0) / width)")

let baseFull = PressWashGeometry.span(progress: 1, startHalf: baseHalf, endHalf: 0.5,
                                     anchor: 0.5, width: width)
check("短按底色长满正好整行（直角、不越界）",
      abs(baseFull.x0) < 1e-9 && abs(baseFull.x1 - width) < 1e-9, "\(baseFull)")

check("弧半径全程恒定（收尾不再收圆角）",
      abs(PressWashGeometry.arcRadius(progress: 0,
                                      base: Double(PressTiming.washArcRadius))
          - Double(PressTiming.washArcRadius)) < 1e-9
        && abs(PressWashGeometry.arcRadius(progress: 1,
                                           base: Double(PressTiming.washArcRadius))
               - Double(PressTiming.washArcRadius)) < 1e-9)

print("— 下载 tab 左滑（结构回归）")
let dl = try String(contentsOfFile: "ios/JZMusicHelper/Views/DownloadsTabView.swift",
                    encoding: .utf8)
check("List 子树恢复系统默认按钮样式（左滑不再继承根级 .press）",
      dl.contains(".buttonStyle(.borderless)"))
check("左滑按钮不再打 .plain 补丁（改用 List 默认样式）",
      !dl.contains(".tint(Color.gray)\n                        .buttonStyle(.plain)"))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
