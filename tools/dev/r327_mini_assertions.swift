// r327 迷你自测（2026-12-04 v2.4.149）：去掉"高亮之后的恢复"（第四十六轮）
//
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止，后面的断言跑不到；
// 这里用同一批源文件、只替换 main，把本轮两条路各钉一遍：
//   ① 点歌 → 会弹播放页的行：不做恢复（fade == 0），高亮一直亮到被播放页盖住才清
//   ② 不弹页的行（歌词/联想/歌单/播放列表）：仍然 0.11s 淡回，别被这轮带坏
//   ③ 填充与起手（第四十五轮的口径）不许被回退
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— ① 点歌条：铺满后不做恢复")
let handoff = PressTiming.ripplePlan(elapsed: 0.06, handsOffToPage: true)
check("fade == 0（硬清留给被盖住之后）", handoff.fade == 0, "fade=\(handoff.fade)")
check("一直亮到「播放页已盖住这一行」才清",
      handoff.waitBeforeFade >= PressTiming.handoffToPage - 1e-9,
      "wait=\(handoff.waitBeforeFade) handoff=\(PressTiming.handoffToPage)")
check("清的时机晚于弹页 + 盖住的耗时",
      PressTiming.handoffToPage > PressTiming.rowActionDelay
        && PressTiming.handoffToPage - PressTiming.rowActionDelay
             >= PressTiming.pageCoversRow - 1e-9,
      "handoff=\(PressTiming.handoffToPage) delay=\(PressTiming.rowActionDelay)")
check("仍从当前进度 0.08s 铺满（填充没被改坏）",
      handoff.restart
        && abs(handoff.duration - PressTiming.fastRipple) < 1e-9
        && handoff.startProgress > 0 && handoff.startProgress < 0.1,
      "\(handoff)")

print("— ② 不弹页的行仍保留恢复")
let quick = PressTiming.ripplePlan(elapsed: 0.06)
check("fade == 0.11（歌词/联想/歌单/播放列表照旧淡回）",
      quick.fade > 0 && abs(quick.fade - PressTiming.shortFade) < 1e-9,
      "fade=\(quick.fade)")
check("铺满立刻开始退（不再停 0.10s）",
      abs(quick.waitBeforeFade - PressTiming.fastRipple) < 1e-9,
      "wait=\(quick.waitBeforeFade)")

print("— ③ 起手与长按口径不回退")
check("起手底色 / 半径 / 不透明度仍是第四十五轮的肉眼可见值",
      PressTiming.baseWash > 0.2 && PressTiming.rippleStartScale > 0.06
        && PressTiming.rippleStartOpacity > 0.4,
      "base=\(PressTiming.baseWash) scale=\(PressTiming.rippleStartScale) op=\(PressTiming.rippleStartOpacity)")
let long = PressTiming.ripplePlan(elapsed: 0.60)
check("600ms 长按：不重启、只等 0.10s、0.40s 退（老板说长按没问题）",
      !long.restart && long.waitBeforeFade == PressTiming.holdBeforeFade
        && abs(long.fade - PressTiming.longFade) < 1e-9,
      "\(long)")

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
