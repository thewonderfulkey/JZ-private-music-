// r334 迷你自测（2026-12-05 v2.4.156）：短按也放慢成 0.20s bloom（第五十三轮）
//
// 老板："虽然逐渐接近理想点击反馈动画但是还有区别"。
// 逐帧对完，长按那条路（底 0.2s 淡入 / 核心 0.29 起 / 0.45s 铺满 / 0.33s 退）已经对齐；
// 唯一没对齐的是**短按**：我们 0.08s 就铺满、0.11s 就淡回，LP 是同样慢慢开一朵。
//
// 这一轮：fastRipple 0.08→0.20、shortFade 0.11→0.20、rowActionDelay 0.22→0.30。
// 连带口径变化：铺满 0.20 + 恢复 0.20 = 0.40 > 弹页 0.30，
// 所以**恢复延续到弹页之后**，由播放页接管；只要求铺满在弹页前走完（≥2 帧）。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 短按：LP 式慢 bloom")
check("铺满 0.20s", abs(PressTiming.fastRipple - 0.20) < 1e-9, "fast=\(PressTiming.fastRipple)")
check("恢复 0.20s", abs(PressTiming.shortFade - 0.20) < 1e-9, "fade=\(PressTiming.shortFade)")
check("弹页 0.30s", abs(PressTiming.rowActionDelay - 0.30) < 1e-9, "delay=\(PressTiming.rowActionDelay)")
check("铺满在弹页前走完，且至少留 2 帧",
      PressTiming.rowActionDelay - PressTiming.fastRipple >= 2.0 / 60.0,
      "gap=\(PressTiming.rowActionDelay - PressTiming.fastRipple)")
check("恢复延续到弹页之后（0.40 > 0.30）",
      PressTiming.shortTapTotal > PressTiming.rowActionDelay - 1e-9,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")

print("— 长按与两层（这轮没动）")
check("长按 0.45s 铺满 / 0.33s 淡出",
      abs(PressTiming.slowRipple - 0.45) < 1e-9 && abs(PressTiming.longFade - 0.33) < 1e-9,
      "slow=\(PressTiming.slowRipple) fade=\(PressTiming.longFade)")
check("两层：底 0.59 / 核心 0.50",
      abs(PressTiming.baseWash - 0.59) < 1e-9 && abs(PressTiming.coreWash - 0.50) < 1e-9,
      "base=\(PressTiming.baseWash) core=\(PressTiming.coreWash)")
check("核心起手 0.29 倍、羽化到 0.80",
      abs(PressTiming.rippleStartUnitScale - 0.29) < 1e-9
        && abs(PressTiming.rippleSolidStop - 0.80) < 1e-9,
      "unit=\(PressTiming.rippleStartUnitScale) stop=\(PressTiming.rippleSolidStop)")

let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按 plan：0.20s 铺满 + 0.20s 恢复",
      quick.restart && abs(quick.duration - 0.20) < 1e-9 && abs(quick.fade - 0.20) < 1e-9,
      "\(quick)")
check("短按仍从当前进度接着长", quick.startProgress > 0 && quick.startProgress < 0.1,
      "start=\(quick.startProgress)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
