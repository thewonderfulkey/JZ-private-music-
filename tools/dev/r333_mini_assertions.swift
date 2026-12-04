// r333 迷你自测（2026-12-05 v2.4.155）：复刻 Light Player 的两层按压（第五十二轮）
//
// 老板确认双闪 + 恢复已好，下一步"复刻 Light Player"。
// 逐帧重看 LP 原片（22:57）后修正了模型：不是"一层宽羽化"，而是**两层**：
//   · 整行底层 wash：0 → 45/255（≈18%），约 0.2s 淡入，铺满整行；
//   · 核心圆：79/255（≈31%），本身 alpha ≈0.15；第一帧半径 ≈0.29 倍盖满半径、亮度就到 88%，
//     靠面积在 ~0.45s 内长满，边缘只羽化约 20%。
// 所以这一轮把"宽羽化"收回到 0.80，并补底层；核心 alpha 减半，两层叠起来仍是 ~30%。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 核心：起手 0.29 倍、边缘只羽化 20%")
check("起手画布缩放 = 0.3625 × 0.80 = 0.29",
      abs(PressTiming.rippleStartUnitScale - 0.29) < 1e-9,
      "unit=\(PressTiming.rippleStartUnitScale)")
check("起手亮度 0.90（不是 0.35——LP 首帧就到 88%）",
      abs(PressTiming.rippleStartOpacity - 0.90) < 1e-9,
      "op=\(PressTiming.rippleStartOpacity)")
check("实心到 0.80（羽化 20%，不是 62%）",
      abs(PressTiming.rippleSolidStop - 0.80) < 1e-9,
      "stop=\(PressTiming.rippleSolidStop)")

print("— 两层：底 + 核心，叠起来 ≈30%")
check("底层强度 0.59 × highlight",
      abs(PressTiming.baseWash - 0.59) < 1e-9, "base=\(PressTiming.baseWash)")
check("核心强度 0.50 × highlight（加了底必须减半）",
      abs(PressTiming.coreWash - 0.50) < 1e-9, "core=\(PressTiming.coreWash)")
do {
    let base = PressTiming.baseWash * 0.30
    let core = PressTiming.coreWash * 0.30
    let total = base + core * (1 - base)
    check("两层合计 0.30 ± 0.02", abs(total - 0.30) < 0.02, "total=\(total)")
    check("底层 ≈18%、核心自身 ≈15%",
          abs(base - 0.177) < 0.01 && abs(core - 0.15) < 0.01,
          "base=\(base) core=\(core)")
}
check("底层 0.20s 淡入",
      abs(PressTiming.baseFadeIn - 0.20) < 1e-9, "fadeIn=\(PressTiming.baseFadeIn)")

print("— 时间轴（这一轮没动）")
check("长按 0.45s 铺满 / 0.33s 淡出",
      abs(PressTiming.slowRipple - 0.45) < 1e-9 && abs(PressTiming.longFade - 0.33) < 1e-9,
      "slow=\(PressTiming.slowRipple) fade=\(PressTiming.longFade)")
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按 0.08s 铺满 + 0.11s 恢复",
      quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9
        && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick)")
check("短按恢复仍在弹页前走完",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
