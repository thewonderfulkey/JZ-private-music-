// r366 迷你自测（2026-12-06 v2.4.178）：行按压亮带 = LP 的单层横向铺开
//   ① 只有一层：短按 18%、按住 31%，提亮不是第二层
//   ② 只横向铺：起手 52% 宽，0.15s 铺满，圆角 8
//   ③ 松手：短按 0.17s / 长按 0.30s；铺开在弹页前走完
// 为什么单独编：本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在"歌词解密"那节中止。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 行按压亮带：单层 + 横向铺开（LP 逐帧实测）")
check("起手 52% 宽", abs(PressTiming.washStartWidth - 0.52) < 1e-9,
      "\(PressTiming.washStartWidth)")
check("短按 18% 白（LP 45/255）", abs(PressTiming.washAlphaTap - 0.18) < 1e-9,
      "\(PressTiming.washAlphaTap)")
check("按住 31% 白（LP 79/255）", abs(PressTiming.washAlphaHold - 0.31) < 1e-9,
      "\(PressTiming.washAlphaHold)")
check("长按只是提亮，不再叠第二层", PressTiming.washAlphaHold > PressTiming.washAlphaTap)
check("铺开 0.15s", abs(PressTiming.washExpand - 0.15) < 1e-9,
      "\(PressTiming.washExpand)")
check("先长满再提亮", PressTiming.holdLiftDelay > PressTiming.washExpand,
      "lift=\(PressTiming.holdLiftDelay) expand=\(PressTiming.washExpand)")
check("圆角 8", PressTiming.washCornerRadius == 8, "\(PressTiming.washCornerRadius)")
check("短按淡出 0.17s", abs(PressTiming.tapFade - 0.17) < 1e-9,
      "\(PressTiming.tapFade)")
check("长按淡出 0.30s", abs(PressTiming.holdFade - 0.30) < 1e-9,
      "\(PressTiming.holdFade)")
check("短按整段 ≈ 0.35s",
      abs((PressTiming.washExpand + PressTiming.tapFade) - 0.35) < 0.05,
      "\(PressTiming.washExpand + PressTiming.tapFade)")
check("铺开在弹页前走完（>=2 帧）",
      PressTiming.rowActionDelay - PressTiming.washExpand >= 2.0 / 60.0,
      "gap=\(PressTiming.rowActionDelay - PressTiming.washExpand)")
check("弹页那 0.30s 没被这轮改掉", abs(PressTiming.rowActionDelay - 0.30) < 1e-9,
      "\(PressTiming.rowActionDelay)")
check("按钮最短可见仍是 160ms", abs(PressTiming.minVisible - 0.16) < 1e-9,
      "\(PressTiming.minVisible)")
check("补时算法没被带坏",
      abs(PressTiming.holdAfterRelease(elapsed: 0.05, minVisible: 0.16) - 0.11) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
