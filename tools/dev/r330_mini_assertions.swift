// r330 迷你自测（2026-12-04 v2.4.152）：按压高亮对齐 Light Player（第四十九轮）
//
// 老板给出最终参考（Light Player 录屏），逐帧量出来：
//   · 填充亮度 27~31% 白 —— 我们一直是 30%，这项早就对；
//   · 边缘是**很宽的羽化**（核心到背景跨约半屏）—— 我们是硬边；
//   · 首帧只到最终亮度 ~28%，0.2s 淡入 —— 我们第一帧就 78%；
//   · 铺满约 0.45s，**前快后慢**（easeOut）—— 我们是 easeInOut（前慢后快）；
//   · 松手淡出约 0.35s —— 我们 0.40s。
// 这一轮：羽化 0.38 + 起手 0.30 / 0.35 + 长按 easeOut 0.45s + 淡出 0.33s。
// **短按编排一律不动**（0.08 铺满 / 0.11 恢复 / 0.22 弹页）。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 形状：宽羽化 + 首帧淡入")
check("起手半径 0.30", abs(PressTiming.rippleStartScale - 0.30) < 1e-9,
      "scale=\(PressTiming.rippleStartScale)")
check("起手不透明度 0.35（首帧约最终亮度的三分之一）",
      abs(PressTiming.rippleStartOpacity - 0.35) < 1e-9,
      "op=\(PressTiming.rippleStartOpacity)")
check("羽化很宽：实心只到 0.38（不是 v2.4.150 的 0.68）",
      abs(PressTiming.rippleSolidStop - 0.38) < 1e-9,
      "stop=\(PressTiming.rippleSolidStop)")
check("羽化宽度 ≥ 半径的 55%（0.38 → 0.62 在渐隐）",
      1 - PressTiming.rippleSolidStop >= 0.55,
      "feather=\(1 - PressTiming.rippleSolidStop)")

print("— 节奏：长按对齐参考，短按不许被动")
check("长按铺满 0.45s", abs(PressTiming.slowRipple - 0.45) < 1e-9,
      "slow=\(PressTiming.slowRipple)")
check("长按淡出 0.33s", abs(PressTiming.longFade - 0.33) < 1e-9,
      "fade=\(PressTiming.longFade)")

let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按仍 0.08s 铺满", quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9, "\(quick)")
check("短按仍从当前进度接着长", quick.startProgress > 0 && quick.startProgress < 0.1, "\(quick.startProgress)")
check("不弹页的行仍 0.11s 淡回",
      quick.fade > 0 && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick.fade)")
check("短按「铺满+恢复」仍在弹页前走完",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")

let handoff = PressTiming.ripplePlan(elapsed: 0.06, handsOffToPage: true)
check("点歌条仍不做恢复，亮到被播放页盖住",
      handoff.fade == 0 && handoff.waitBeforeFade >= PressTiming.handoffToPage - 1e-9, "\(handoff)")

let long = PressTiming.ripplePlan(elapsed: 0.60)
check("600ms 长按：已铺满，只等 holdBeforeFade 再退",
      !long.restart && long.waitBeforeFade == PressTiming.holdBeforeFade
        && abs(long.fade - PressTiming.longFade) < 1e-9, "\(long)")

let mid = PressTiming.ripplePlan(elapsed: 0.30)
check("300ms 长按：不重启，remaining + hold 后淡出",
      !mid.restart
        && abs(mid.waitBeforeFade - ((PressTiming.slowRipple - 0.30) + PressTiming.holdBeforeFade)) < 1e-9,
      "\(mid)")

// 这一条是 CI #337 抓到的：长按 0.55→0.45 后，200ms 时的进度从 0.36 变成 0.417，
// 撞了 SelfTest 里写死的 0.20~0.40 上界。行为没坏，是标定值变了。
let late = PressTiming.ripplePlan(elapsed: 0.20)
check("200ms 松手：从约四成进度铺满，不闪回",
      late.restart && late.startProgress > 0.30 && late.startProgress < 0.50,
      "start=\(late.startProgress)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
