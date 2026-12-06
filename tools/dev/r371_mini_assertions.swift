// r371 迷你自测（2026-12-07 v2.4.184）：左滑回归修复 —— 亮带几何绝不越出行的 rect
//   ① 任何进度下左右边界都夹在行内（v2.4.183 画到行外 + .clipped() 把下载 tab 左滑弄坏了）
//   ② 长满时正好盖住整行（靠"弧半径归零"，不靠画到行外）
//   ③ 起手宽度仍是 33%（长按亮区）/ 52%（短按底色）
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

let W = 390.0
let fillHalf = PressTiming.washFillRatio / 2
let fillEnd = max(PressTiming.washAnchor, 1 - PressTiming.washAnchor)
let baseHalf = PressTiming.washStartWidth / 2

print("— 亮带几何：不越出行")
var bad: [String] = []
for k in 0...20 {
    let p = Double(k) / 20
    let f = PressWashGeometry.span(progress: p, startHalf: fillHalf, endHalf: fillEnd,
                                   anchor: PressTiming.washAnchor, width: W)
    let b = PressWashGeometry.span(progress: p, startHalf: baseHalf, endHalf: 0.5,
                                   anchor: 0.5, width: W)
    if !(f.x0 >= 0 && f.x1 <= W && f.x1 > f.x0) { bad.append("fill@\(p)=\(f)") }
    if !(b.x0 >= 0 && b.x1 <= W && b.x1 > b.x0) { bad.append("base@\(p)=\(b)") }
}
check("fill/base 在 21 个进度点都不越界", bad.isEmpty, bad.joined(separator: " "))

let full = PressWashGeometry.span(progress: 1, startHalf: fillHalf, endHalf: fillEnd,
                                  anchor: PressTiming.washAnchor, width: W)
check("长满盖住整行", abs(full.x0) < 1e-9 && abs(full.x1 - W) < 1e-9, "\(full)")

let s0 = PressWashGeometry.span(progress: 0, startHalf: fillHalf, endHalf: fillEnd,
                                anchor: PressTiming.washAnchor, width: W)
check("长按亮区起手 33%", abs((s0.x1 - s0.x0) / W - 0.33) < 0.02,
      "\((s0.x1 - s0.x0) / W)")

let b0 = PressWashGeometry.span(progress: 0, startHalf: baseHalf, endHalf: 0.5,
                                anchor: 0.5, width: W)
check("短按底色起手 52%", abs((b0.x1 - b0.x0) / W - 0.52) < 0.02,
      "\((b0.x1 - b0.x0) / W)")

print("— 弧：起手是曲线，长满收成直角")
check("起手弧半径 = 85", abs(PressWashGeometry.arcRadius(progress: 0, base: 85) - 85) < 1e-9)
check("长满弧半径 = 0", PressWashGeometry.arcRadius(progress: 1, base: 85) < 1e-9)
check("弧在行上下边缘内缩约 13px（111px 行高）",
      abs(PressWashGeometry.arcInset(radius: 122, halfHeight: 55.5) - 13.4) < 1.5,
      "\(PressWashGeometry.arcInset(radius: 122, halfHeight: 55.5))")

print("— 动画口径没被这轮带坏")
check("短按：52% / 0.16s / 18% / 0.17s",
      abs(PressTiming.washStartWidth - 0.52) < 1e-9
        && abs(PressTiming.washExpand - 0.16) < 1e-9
        && abs(PressTiming.washAlphaTap - 0.18) < 1e-9
        && abs(PressTiming.tapFade - 0.17) < 1e-9)
check("长按：0.08s / 33% / 0.41 / 0.80s / 0.37 亮度",
      abs(PressTiming.washFillStart - 0.08) < 1e-9
        && abs(PressTiming.washFillRatio - 0.33) < 1e-9
        && abs(PressTiming.washAnchor - 0.41) < 1e-9
        && abs(PressTiming.washFill - 0.80) < 1e-9
        && abs(PressTiming.washAlphaHold - 0.37) < 1e-9)
check("弹页 0.30s / 按钮 160ms",
      abs(PressTiming.rowActionDelay - 0.30) < 1e-9
        && abs(PressTiming.minVisible - 0.16) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
