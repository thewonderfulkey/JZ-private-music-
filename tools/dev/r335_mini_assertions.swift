// r335 迷你自测（2026-12-05 v2.4.157）：一次改齐 LP 的轮廓 + 松手时机（第五十四轮）
//
// 老板："不要一次只做一个，一次改好，最终整体看效果比对。"
//
// 逐帧量出来的两处确定差异：
//   ① 轮廓：LP 是**通栏直角色带**（逐 y 扫边缘，左右都到 0/539，上下角没有缩进）；
//      我们是 16pt 圆角，顶/底各缩进 12px。
//   ② 松手：LP 松手当帧就开始淡（8.05 → 8.42，0.37s）；我们铺满后还多停 0.10s。
//
// 这一轮：cornerRadius 16→0（视图层，mini 不编 Views）、holdBeforeFade 0.10→0。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 松手立即开始退")
check("holdBeforeFade = 0", PressTiming.holdBeforeFade == 0,
      "hold=\(PressTiming.holdBeforeFade)")
let long = PressTiming.ripplePlan(elapsed: 0.60)
check("600ms 长按：铺满后 waitBeforeFade = 0（松手帧就开始淡）",
      !long.restart && long.waitBeforeFade == 0, "\(long)")
check("长按淡出仍 0.33s", abs(long.fade - PressTiming.longFade) < 1e-9, "fade=\(long.fade)")
let mid = PressTiming.ripplePlan(elapsed: 0.30)
check("300ms 松手：等剩余 0.15s 再淡（不再额外停 0.10s）",
      !mid.restart && abs(mid.waitBeforeFade - (PressTiming.slowRipple - 0.30)) < 1e-9, "\(mid)")

print("— 其余口径（这轮不许被动）")
check("长按铺满 0.45s", abs(PressTiming.slowRipple - 0.45) < 1e-9, "slow=\(PressTiming.slowRipple)")
check("短按 0.20 + 0.20、弹页 0.30",
      abs(PressTiming.fastRipple - 0.20) < 1e-9
        && abs(PressTiming.shortFade - 0.20) < 1e-9
        && abs(PressTiming.rowActionDelay - 0.30) < 1e-9,
      "fast=\(PressTiming.fastRipple) fade=\(PressTiming.shortFade) delay=\(PressTiming.rowActionDelay)")
check("两层：底 0.59 / 核心 0.50",
      abs(PressTiming.baseWash - 0.59) < 1e-9 && abs(PressTiming.coreWash - 0.50) < 1e-9,
      "base=\(PressTiming.baseWash) core=\(PressTiming.coreWash)")
check("核心起手 0.29 倍、羽化到 0.80",
      abs(PressTiming.rippleStartUnitScale - 0.29) < 1e-9
        && abs(PressTiming.rippleSolidStop - 0.80) < 1e-9,
      "unit=\(PressTiming.rippleStartUnitScale) stop=\(PressTiming.rippleSolidStop)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
