// r368 迷你自测（2026-12-06 v2.4.180）：长按 = 亮区持续长大；短按不动
//   ① 短按：仍是 18% 单层、0.16s 铺满、0.17s 淡出（一个数都没改）
//   ② 长按：底层铺满之后再有亮区从中间长满，0.50s；叠出来刚好 31%
//   ③ 弹页 0.30s / 按钮 160ms / 补时算法没被带坏
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 短按（这轮明确不动）")
check("起手 52% 宽", abs(PressTiming.washStartWidth - 0.52) < 1e-9)
check("铺满 0.16s", abs(PressTiming.washExpand - 0.16) < 1e-9)
check("亮度 0.10s", abs(PressTiming.washAlphaIn - 0.10) < 1e-9)
check("底色 18%（单层）", abs(PressTiming.washAlphaTap - 0.18) < 1e-9)
check("短按淡出 0.17s", abs(PressTiming.tapFade - 0.17) < 1e-9)

print("— 长按：亮区持续长大")
check("亮区在底层铺满之后才开始", PressTiming.washFillStart >= PressTiming.washExpand,
      "start=\(PressTiming.washFillStart) expand=\(PressTiming.washExpand)")
check("亮区长满用 0.50s（LP 实测 0.55~0.64s）",
      abs(PressTiming.washFill - 0.50) < 1e-9, "\(PressTiming.washFill)")
check("两层叠出来 = 31%",
      abs((PressTiming.washAlphaTap
           + PressTiming.washFillAlpha * (1 - PressTiming.washAlphaTap))
          - 0.31) < 1e-9,
      "fill=\(PressTiming.washFillAlpha)")
check("亮区比底色亮（不然长按看不出「长大」）",
      PressTiming.washFillAlpha > 0.10 && PressTiming.washFillAlpha < PressTiming.washAlphaTap,
      "fill=\(PressTiming.washFillAlpha)")
check("长按淡出 0.30s", abs(PressTiming.holdFade - 0.30) < 1e-9)

print("— 没被带坏的口径")
check("弹页仍 0.30s", abs(PressTiming.rowActionDelay - 0.30) < 1e-9)
check("按钮最短可见仍 160ms", abs(PressTiming.minVisible - 0.16) < 1e-9)
check("补时算法", abs(PressTiming.holdAfterRelease(elapsed: 0.05, minVisible: 0.16) - 0.11) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
