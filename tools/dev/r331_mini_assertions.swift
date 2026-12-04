// r331 迷你自测（2026-12-04 v2.4.153）：修"扩散消失"的坐标系 bug（第五十轮）
//
// 老板："没有扩散的视觉效果了。"
// 真因不是参数，是坐标系：`RippleFill` 把圆画到 `cover / rippleSolidStop` 那么大，
// `scaleEffect` 乘的是**画布半径**；直接拿 0.30 当缩放，实际起手 = 0.30 / 0.38 ≈ 0.79 倍行宽。
// 第一帧就盖住 79%，看起来像整条灰带淡入，圆没有"长"的过程。
//
// 修法：起手缩放用 `rippleStartUnitScale = rippleStartScale × rippleSolidStop`。
// 这样实心核心起手正好 = 0.30 × cover，扩散回来。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 坐标系：起手缩放必须乘羽化比例")
let unit = PressTiming.rippleStartUnitScale
check("unit = 0.30 × 0.38 = 0.114",
      abs(unit - 0.114) < 1e-9, "unit=\(unit)")
check("起手的实心核心 = 0.30 倍盖满半径（不是 0.79）",
      abs(unit / PressTiming.rippleSolidStop - 0.30) < 1e-9,
      "core=\(unit / PressTiming.rippleSolidStop)")
check("起手画布 < 行宽的 20%（留出可见的生长过程）",
      unit < 0.20, "unit=\(unit)")
check("起手实心核心 < 行宽的 35%",
      unit / PressTiming.rippleSolidStop < 0.35,
      "core=\(unit / PressTiming.rippleSolidStop)")

print("— 这一轮只修坐标，其余口径不许动")
check("起手不透明度仍 0.35", abs(PressTiming.rippleStartOpacity - 0.35) < 1e-9,
      "op=\(PressTiming.rippleStartOpacity)")
check("羽化仍 0.38", abs(PressTiming.rippleSolidStop - 0.38) < 1e-9,
      "stop=\(PressTiming.rippleSolidStop)")
check("长按仍 0.45s / 淡出 0.33s",
      abs(PressTiming.slowRipple - 0.45) < 1e-9 && abs(PressTiming.longFade - 0.33) < 1e-9,
      "slow=\(PressTiming.slowRipple) fade=\(PressTiming.longFade)")

let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按仍 0.08s 铺满 + 0.11s 淡回",
      quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9
        && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick)")
check("短按仍在弹页前走完",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")

let handoff = PressTiming.ripplePlan(elapsed: 0.06, handsOffToPage: true)
check("点歌条仍不做恢复", handoff.fade == 0
        && handoff.waitBeforeFade >= PressTiming.handoffToPage - 1e-9, "\(handoff)")

let late = PressTiming.ripplePlan(elapsed: 0.20)
check("200ms 松手：约四成进度铺满，不闪回",
      late.restart && late.startProgress > 0.30 && late.startProgress < 0.50,
      "start=\(late.startProgress)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
