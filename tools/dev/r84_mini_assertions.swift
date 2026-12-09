// r84 迷你自测（2026-12-09 v2.4.195）：定位不再卡死的"滑行计划"
//
// 现象（老板录屏）：在「我的歌单」（733 首）点「定位」，画面整屏不动 5.3 秒（还停在旧的
// 第 39–44 行）→ 瞬间跳到位 → 又冻 6.2 秒；另一次冻 4.1s + 到位后 4.4s。
// 根因：`LazyVStack` 为了让 `scrollTo(目标)` 有坐标，把中间每一行都先造出来。
// 改法：列表统一 `List`（O(1)），定位拆两拍（瞬移到目标上方 7 行 → 软弹簧滑进正中）。
//
// 为什么单独编：本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止。
// 用法：bash tools/dev/run_mini_assertions.sh tools/dev/r84_mini_assertions.swift
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 定位滑行计划：拆在哪")
let settle = LocateGlide.settleRows
check("settleRows 是 7（半屏多一点，够看出在滑）", settle == 7, "\(settle)")

let far = LocateGlide.plan(target: 239, count: 733)
check("远跳：第①拍落在目标上方 7 行", far.jump == 232, "jump=\(String(describing: far.jump))")
check("远跳：第②拍要滑", far.animated)

let first = LocateGlide.plan(target: 0, count: 733)
check("第 0 行：不瞬移、不滑", first.jump == nil && !first.animated)

let near = LocateGlide.plan(target: 3, count: 733)
check("第 3 行：落点 0、要滑", near.jump == 0 && near.animated, "jump=\(String(describing: near.jump))")

let edge = LocateGlide.plan(target: 7, count: 733)
check("正好第 7 行：落点 0、要滑", edge.jump == 0 && edge.animated, "jump=\(String(describing: edge.jump))")

let last = LocateGlide.plan(target: 732, count: 733)
check("最后一行：落点 725", last.jump == 725 && last.animated, "jump=\(String(describing: last.jump))")

let over = LocateGlide.plan(target: 999, count: 733)
check("越界夹到末行", over.jump == 725, "jump=\(String(describing: over.jump))")

let under = LocateGlide.plan(target: -5, count: 733)
check("负下标夹到 0（不动）", under.jump == nil && !under.animated)

let empty = LocateGlide.plan(target: 3, count: 0)
check("空列表：不动、不滑", empty.jump == nil && !empty.animated)

let tiny = LocateGlide.plan(target: 1, count: 2)
check("两行列表：落点 0、要滑", tiny.jump == 0 && tiny.animated, "jump=\(String(describing: tiny.jump))")

print("— 定位滑行计划：节奏参数")
check("滑行 0.2–0.6 秒",
      LocateGlide.durationSeconds >= 0.2 && LocateGlide.durationSeconds <= 0.6,
      "\(LocateGlide.durationSeconds)")
check("两拍之间 ≥ 16ms（一帧）", LocateGlide.prepMilliseconds >= 16,
      "\(LocateGlide.prepMilliseconds)")

print("")
if fail.isEmpty {
    print("通过 \(pass) / 失败 0")
} else {
    print("通过 \(pass) / 失败 \(fail.count)")
    for f in fail { print("  ✗ \(f)") }
    exit(1)
}
