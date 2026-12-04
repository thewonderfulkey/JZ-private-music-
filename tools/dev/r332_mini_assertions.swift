// r332 迷你自测（2026-12-05 v2.4.154）：修长按双闪 + 恢复高亮（第五十一轮）
//
// 老板："长按的时候会闪烁两次" + "Light player 会在点击后高亮后恢复"。
//
// 双闪的真因（只能靠 code review，单测测不到视图）：
//   onChange(isPressed) 先到 → 从**行中心**起一颗圆；
//   DragGesture 的第一次 onChanged 后到 → `pressID += 1` **重建**，又从**手指处**重长一次。
//   两段生长 = 双闪。修法：按下时若还没有落点就挂起（pendingStart），
//   等手势给落点再起步；下一轮 runloop 还没等到才退回中心——绝不在两者之间重启。
//
// 恢复：`.rowPressToPage` 以前是 handsOffToPage=true（亮着等播放页盖），
//   Light Player 是高亮后恢复，所以改回和普通行一样淡回 0.11s。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 点歌条：恢复高亮（对齐 Light Player）")
// 注意：`.rowPressToPage` 改成 handsOffToPage=false 属于 Views 层，mini harness 不编 Views，
// 这里只钉"恢复这条路"的纯逻辑；样式本身由 Xcode 构建把关。
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按有恢复（fade = 0.11s，不是 0）",
      quick.fade > 0 && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick)")
check("恢复在播放页弹出前走完，留至少一帧空档",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay
        && PressTiming.rowActionDelay - PressTiming.shortTapTotal >= 1.0 / 60.0,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")

print("— 长按：一次连续生长（时间轴没被这轮改坏）")
let long = PressTiming.ripplePlan(elapsed: 0.60)
check("长按 0.45s 铺满 + 0.10s 停 + 0.33s 退",
      !long.restart && long.waitBeforeFade == PressTiming.holdBeforeFade
        && abs(long.fade - PressTiming.longFade) < 1e-9, "\(long)")
let mid = PressTiming.ripplePlan(elapsed: 0.30)
check("300ms 长按：不重启（不重启就不会闪第二次）",
      !mid.restart, "\(mid)")

print("— 起手坐标系仍是上一轮的修法")
check("rippleStartUnitScale = 0.30 × 0.38 = 0.114",
      abs(PressTiming.rippleStartUnitScale - 0.114) < 1e-9,
      "unit=\(PressTiming.rippleStartUnitScale)")
check("起手实心核心 = 0.30 倍盖满半径",
      abs(PressTiming.rippleStartUnitScale / PressTiming.rippleSolidStop - 0.30) < 1e-9,
      "core=\(PressTiming.rippleStartUnitScale / PressTiming.rippleSolidStop)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
