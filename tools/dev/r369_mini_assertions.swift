// r369 迷你自测（2026-12-07 v2.4.181）：长按亮区 = 0.08s 出现、33% 初宽、中心 0.41、0.60s 长满
//   ① 亮区出现时刻、初宽、起点，对齐 LP 长按实测（0.10s 33% / 中心 200~235px）
//   ② 短按一个数没动（52% / 0.16s / 18% / 0.17s）
//   ③ 两层叠出来仍是 31%；弹页 0.30s、按钮 160ms 没被带坏
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 长按亮区（本轮改的三件事）")
check("0.08s 就出现（LP 0.07~0.10s）",
      abs(PressTiming.washFillStart - 0.08) < 1e-9, "\(PressTiming.washFillStart)")
check("一出现就 33% 宽（LP 首帧 75..255px）",
      abs(PressTiming.washFillRatio - 0.33) < 1e-9, "\(PressTiming.washFillRatio)")
check("中心在 0.41（LP 200~235px / 540）",
      abs(PressTiming.washAnchor - 0.41) < 1e-9, "\(PressTiming.washAnchor)")
check("比底色铺满更早出现", PressTiming.washFillStart < PressTiming.washExpand,
      "start=\(PressTiming.washFillStart) expand=\(PressTiming.washExpand)")
check("长满 0.60s（LP 约 0.63s）",
      abs(PressTiming.washFill - 0.60) < 1e-9, "\(PressTiming.washFill)")
check("两层叠出来 31%",
      abs((PressTiming.washAlphaTap
           + PressTiming.washFillAlpha * (1 - PressTiming.washAlphaTap))
          - PressTiming.washAlphaHold) < 1e-9,
      "fill=\(PressTiming.washFillAlpha)")

print("— 短按（这轮不动的口径）")
check("起手 52%", abs(PressTiming.washStartWidth - 0.52) < 1e-9)
check("铺满 0.16s", abs(PressTiming.washExpand - 0.16) < 1e-9)
check("亮度 0.10s", abs(PressTiming.washAlphaIn - 0.10) < 1e-9)
check("底色 18%", abs(PressTiming.washAlphaTap - 0.18) < 1e-9)
check("淡出 0.17s / 长按 0.30s",
      abs(PressTiming.tapFade - 0.17) < 1e-9 && abs(PressTiming.holdFade - 0.30) < 1e-9)

print("— 没被带坏")
check("弹页 0.30s", abs(PressTiming.rowActionDelay - 0.30) < 1e-9)
check("按钮 160ms", abs(PressTiming.minVisible - 0.16) < 1e-9)
check("补时", abs(PressTiming.holdAfterRelease(elapsed: 0.05, minVisible: 0.16) - 0.11) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
