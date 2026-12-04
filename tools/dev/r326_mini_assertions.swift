// r326 迷你自测（2026-12-04 v2.4.148）：点击反馈时间轴（第四十五轮）
//
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止，后面的断言跑不到；
// 这里用同一批源文件、只替换 main，把本轮的时间轴钉一遍：
//   ① 起手底色 / 起手圆必须肉眼可见（"延迟感"的真凶）
//   ② 短按：0.08s 铺满 → 立刻 0.11s 恢复（中间不再停 0.10s）
//   ③ 恢复在播放页弹出（0.22s）前走完，且留至少一帧空档
//   ④ 长按整段沿用第三十九轮口径（老板说"长按没有问题"）
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 起手必须看得见")
check("起手底色 0.2 < baseWash < 1",
      PressTiming.baseWash > 0.2 && PressTiming.baseWash < 1.0,
      "base=\(PressTiming.baseWash)")
check("扩散圆起手半径 > 0.06（第三十七轮那颗暗点）",
      PressTiming.rippleStartScale > 0.06 && PressTiming.rippleStartScale < 0.5,
      "scale=\(PressTiming.rippleStartScale)")
check("扩散圆起手不透明度 > 0.40",
      PressTiming.rippleStartOpacity > 0.4 && PressTiming.rippleStartOpacity <= 1.0,
      "op=\(PressTiming.rippleStartOpacity)")

print("— 短按：铺满就退")
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("松手后 0.08s 快速铺满",
      quick.restart && abs(quick.duration - PressTiming.fastRipple) < 1e-9, "\(quick)")
check("从当前进度接着长，不回到 0",
      quick.startProgress > 0 && quick.startProgress < 0.1, "start=\(quick.startProgress)")
check("铺满立刻退，不再停 0.10s",
      abs(quick.waitBeforeFade - PressTiming.fastRipple) < 1e-9,
      "wait=\(quick.waitBeforeFade)")
check("恢复 0.11s，不是长按的 0.40s",
      abs(quick.fade - PressTiming.shortFade) < 1e-9, "fade=\(quick.fade)")

print("— 恢复必须赶在播放页弹出之前")
check("铺满+恢复 ≤ 播放页延迟（总时长一分不增）",
      PressTiming.shortTapTotal <= PressTiming.rowActionDelay,
      "total=\(PressTiming.shortTapTotal) delay=\(PressTiming.rowActionDelay)")
check("恢复完到弹页之间留 ≥ 1 帧",
      PressTiming.rowActionDelay - PressTiming.shortTapTotal >= 1.0 / 60.0,
      "gap=\(PressTiming.rowActionDelay - PressTiming.shortTapTotal)")

print("— 长按口径不动")
let medium = PressTiming.ripplePlan(elapsed: 0.30)
check("300ms：不重启，慢速走完 + 停 0.10s + 0.40s 退",
      !medium.restart
        && abs(medium.waitBeforeFade
               - ((PressTiming.slowRipple - 0.30) + PressTiming.holdBeforeFade)) < 1e-9
        && abs(medium.fade - PressTiming.longFade) < 1e-9,
      "\(medium)")
let long = PressTiming.ripplePlan(elapsed: 0.60)
check("600ms：已铺满，只等 0.10s",
      !long.restart && long.waitBeforeFade == PressTiming.holdBeforeFade, "\(long)")
let late = PressTiming.ripplePlan(elapsed: 0.20)
check("200ms 松手：约 30% 进度接着铺满，不闪回",
      late.restart && late.startProgress > 0.20 && late.startProgress < 0.40,
      "start=\(late.startProgress)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
