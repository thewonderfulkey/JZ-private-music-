// r328 迷你自测（2026-12-04 v2.4.150）：按压态"只有一层柔光"（第四十七轮）
//
// 【历史快照】第四十八轮（r329）已把口径改回去：45% 灰块保持删除，扩散圆回滚成
// 实心圆 0.24 起 / 0.78 不透明度、柔边渐变移除。**再跑这个文件会红，属预期**，
// 当前口径看 `r329_mini_assertions.swift`。
//
// 老板："点一次直接亮 45% 会显得点击动画杂乱，不简约高级"。
// 根因：按下那一帧同一行里有两种灰（45% 底色 + 更亮的圆）+ 一道硬边。
// 这一轮：删掉底色，圆的起手放大到 0.45、亮度直接用最终值，边缘改径向渐变羽化。
//
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止，后面的断言跑不到；
// 这里用同一批源文件、只替换 main，把本轮口径钉一遍。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 只有一层柔光")
check("起手不透明度就是 1（单一色调，不再叠第二层）",
      PressTiming.rippleStartOpacity == 1.0, "op=\(PressTiming.rippleStartOpacity)")
check("起手半径 ≥ 0.35（一碰就是小半行，不是一颗点）",
      PressTiming.rippleStartScale >= 0.35 && PressTiming.rippleStartScale < 0.7,
      "scale=\(PressTiming.rippleStartScale)")
// 第四十八轮：柔边渐变已移除（`rippleSolidStop` 常量删除），这条历史断言不再适用。

print("— 时间轴没被这轮改坏")
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按仍 0.08s 铺满", quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9, "\(quick)")
check("短按仍从当前进度接着长", quick.startProgress > 0 && quick.startProgress < 0.1, "\(quick.startProgress)")
let handoff = PressTiming.ripplePlan(elapsed: 0.06, handsOffToPage: true)
check("点歌条仍不做恢复，亮到被播放页盖住", handoff.fade == 0
        && handoff.waitBeforeFade >= PressTiming.handoffToPage - 1e-9, "\(handoff)")
check("不弹页的行仍 0.11s 淡回",
      quick.fade > 0 && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick.fade)")
let long = PressTiming.ripplePlan(elapsed: 0.60)
check("长按仍 0.55s 慢铺满 + 停 0.10s + 0.40s 退",
      !long.restart && long.waitBeforeFade == PressTiming.holdBeforeFade
        && abs(long.fade - PressTiming.longFade) < 1e-9, "\(long)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
