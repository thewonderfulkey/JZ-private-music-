// r329 迷你自测（2026-12-04 v2.4.151）：按压态"只留圆、不留 45% 灰块"（第四十八轮）
//
// 【历史快照】第四十九轮（r330）已改口径：宽羽化 0.38、起手 0.30 / 0.35、长按 easeOut 0.45s、
// 淡出 0.33s。**再跑这个文件会红（3 条起手/羽化断言），属预期**，
// 当前口径看 `r330_mini_assertions.swift`。
//
// 老板："现在的点击反馈动画显得略微生硬，不如上一版的第二层扩散。"
// 上一版（v2.4.148）是两层：① 整行 45% 灰块（硬边、当帧出现）② 从指尖长出的实心圆。
// 这一轮：灰块保持删除（第四十七轮的决定不变），**圆回滚**成实心圆 0.24 起 / 0.78 不透明度，
// 柔边渐变移除——圆的边缘在走，"扩散"才看得出来。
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

print("— 只留圆：起手回到 v2.4.148")
check("起手半径 0.24（从指尖长，不是一按小半行）",
      abs(PressTiming.rippleStartScale - 0.24) < 1e-9, "scale=\(PressTiming.rippleStartScale)")
check("起手不透明度 0.78（靠面积长大，不靠亮度硬顶）",
      abs(PressTiming.rippleStartOpacity - 0.78) < 1e-9, "op=\(PressTiming.rippleStartOpacity)")
check("起手看得见、但没到最终亮度（0.5 < op < 1）",
      PressTiming.rippleStartOpacity > 0.5 && PressTiming.rippleStartOpacity < 1,
      "op=\(PressTiming.rippleStartOpacity)")
check("起手半径小于铺满（还有扩散空间）",
      PressTiming.rippleStartScale > 0.1 && PressTiming.rippleStartScale < 0.5,
      "scale=\(PressTiming.rippleStartScale)")

print("— 时间轴没被这轮改坏")
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("短按仍 0.08s 铺满", quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9, "\(quick)")
check("短按仍从当前进度接着长", quick.startProgress > 0 && quick.startProgress < 0.1, "\(quick.startProgress)")
let handoff = PressTiming.ripplePlan(elapsed: 0.06, handsOffToPage: true)
check("点歌条仍不做恢复，亮到被播放页盖住", handoff.fade == 0
        && handoff.waitBeforeFade >= PressTiming.handoffToPage - 1e-9, "\(handoff)")
check("不弹页的行仍 0.11s 淡回",
      quick.fade > 0 && abs(quick.fade - PressTiming.shortFade) < 1e-9, "\(quick.fade)")
check("短按「铺满+恢复」仍在弹页前走完",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")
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
