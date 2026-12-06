// r370 迷你自测（2026-12-07 v2.4.182）：长按亮区 = 圆弧端 + 0.80s 慢爬
//   ① 两端是半径 85pt 的弧（LP 前缘在上下两端各内缩约 6px/72px 行高）
//   ② 长满 0.80s、easeInOut（老板："要比现在慢上许多"）
//   ③ 短按一个数没动；亮区 0.08s 出现 / 33% 初宽 / 中心 0.41 没动
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 长按亮区：形状 + 速度")
check("弧半径 85pt（LP 约 77pt）", abs(Double(PressTiming.washArcRadius) - 85) < 1e-9,
      "\(PressTiming.washArcRadius)")
check("长满 0.80s（比 LP 的 0.63s 更慢）",
      abs(PressTiming.washFill - 0.80) < 1e-9, "\(PressTiming.washFill)")
check("比原来的 0.60s 慢 1/3", PressTiming.washFill > 0.60 * 1.3,
      "fill=\(PressTiming.washFill)")
check("亮区 0.08s 出现", abs(PressTiming.washFillStart - 0.08) < 1e-9)
check("一出现就 33% 宽", abs(PressTiming.washFillRatio - 0.33) < 1e-9)
check("中心 0.41", abs(PressTiming.washAnchor - 0.41) < 1e-9)
check("两层叠出来 31%",
      abs((PressTiming.washAlphaTap
           + PressTiming.washFillAlpha * (1 - PressTiming.washAlphaTap))
          - PressTiming.washAlphaHold) < 1e-9)

print("— 短按（不动）")
check("起手 52% / 铺满 0.16s / 亮度 0.10s / 18%",
      abs(PressTiming.washStartWidth - 0.52) < 1e-9
        && abs(PressTiming.washExpand - 0.16) < 1e-9
        && abs(PressTiming.washAlphaIn - 0.10) < 1e-9
        && abs(PressTiming.washAlphaTap - 0.18) < 1e-9)
check("淡出 0.17 / 0.30", abs(PressTiming.tapFade - 0.17) < 1e-9
      && abs(PressTiming.holdFade - 0.30) < 1e-9)

print("— 没被带坏")
check("弹页 0.30s", abs(PressTiming.rowActionDelay - 0.30) < 1e-9)
check("按钮 160ms", abs(PressTiming.minVisible - 0.16) < 1e-9)
check("补时", abs(PressTiming.holdAfterRelease(elapsed: 0.05, minVisible: 0.16) - 0.11) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
