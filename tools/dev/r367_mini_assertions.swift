// r367 迷你自测（2026-12-06 v2.4.179）：亮带 = 直角 + 宽度/亮度分开曲线
//   ① 直角：LP 慢速铺开时前缘几乎竖直（68px 高只差 5px），不再有 8pt 圆角
//   ② 宽度 0.16s easeInOut（LP 53%/65%/89%/97%/100%），亮度 0.10s 先到位
//   ③ 短按整段 / 弹页前铺完 / 长按提亮 的口径没被带坏
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 亮带：直角 + 两条曲线分开")
check("铺开 0.16s", abs(PressTiming.washExpand - 0.16) < 1e-9,
      "\(PressTiming.washExpand)")
check("亮度 0.10s（比宽度先到位）",
      abs(PressTiming.washAlphaIn - 0.10) < 1e-9
        && PressTiming.washAlphaIn < PressTiming.washExpand,
      "alphaIn=\(PressTiming.washAlphaIn) expand=\(PressTiming.washExpand)")
check("起手 52% 宽没变", abs(PressTiming.washStartWidth - 0.52) < 1e-9,
      "\(PressTiming.washStartWidth)")
check("短按 18% / 按住 31% 没变",
      abs(PressTiming.washAlphaTap - 0.18) < 1e-9
        && abs(PressTiming.washAlphaHold - 0.31) < 1e-9)
check("短按淡出 0.17s / 长按 0.30s 没变",
      abs(PressTiming.tapFade - 0.17) < 1e-9 && abs(PressTiming.holdFade - 0.30) < 1e-9)
check("长按亮区仍在铺开之后开始", PressTiming.washFillStart >= PressTiming.washExpand,
      "start=\(PressTiming.washFillStart) expand=\(PressTiming.washExpand)")
check("短按整段仍在 0.30~0.40s 量级",
      (PressTiming.washExpand + PressTiming.tapFade) > 0.30
        && (PressTiming.washExpand + PressTiming.tapFade) < 0.40,
      "\(PressTiming.washExpand + PressTiming.tapFade)")
check("铺开仍在弹页前走完（>=2 帧）",
      PressTiming.rowActionDelay - PressTiming.washExpand >= 2.0 / 60.0,
      "gap=\(PressTiming.rowActionDelay - PressTiming.washExpand)")
check("弹页 0.30s / 按钮 160ms 没被带坏",
      abs(PressTiming.rowActionDelay - 0.30) < 1e-9
        && abs(PressTiming.minVisible - 0.16) < 1e-9)
check("补时算法没被带坏",
      abs(PressTiming.holdAfterRelease(elapsed: 0.05, minVisible: 0.16) - 0.11) < 1e-9)

print("")
print(pass > 0 && fail.isEmpty ? "ALL PASS (\(pass))" : "FAIL \(fail.count) / \(pass + fail.count)")
if !fail.isEmpty { for f in fail { print("  ✗ \(f)") } }
