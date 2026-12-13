#!/usr/bin/env python3
"""G12 的考试：视图里写死字号/颜色必须红；用令牌必须绿；DesignTokens 自己与同行逃逸必须绿。

用法：python tools/gates/g12_design_tokens_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g12_design_tokens.py")
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player"
UI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"

RED_FONT = """import SwiftUI
struct Bad: View {
    var body: some View {
        Text("x").font(.system(size: 20))
    }
}
"""

RED_COLOR = """import SwiftUI
struct Bad: View {
    var body: some View {
        Text("x").foregroundStyle(Color(red: 0.1, green: 0.2, blue: 0.3))
    }
}
"""

RED_UIKIT = """import SwiftUI
struct Bad: View {
    var body: some View {
        Text("x").background(UIColor(named: "x") as? Color)
    }
}
"""

GREEN_TOKENS = """import SwiftUI
import JZUI
struct Good: View {
    var body: some View {
        Text("x").font(Typography.body).foregroundStyle(Palette.primaryText)
    }
}
"""

GREEN_TOKENS_FILE = """import SwiftUI
public enum Palette {
    public static let accent = Color(red: 0.2, green: 0.5, blue: 0.4)
    public static let title = Font.system(size: 22, weight: .semibold)
}
"""

GREEN_ESCAPE = """import SwiftUI
struct Good: View {
    var body: some View {
        Text("x").font(.system(size: 20)) // gate-g12-ok 系统组件需要固定尺寸
    }
}
"""


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _expect(failures: list[str], name: str, rel: str, text: str, want_red: bool,
            needle: str = "") -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, text)
        code, out = _run(root)
        if want_red and code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:400]}")
        elif want_red and needle and needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:400]}")
        elif not want_red and code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:400]}")


def main() -> int:
    failures: list[str] = []
    _expect(failures, "HardcodedFont", f"{FEATURES}/Bad.swift", RED_FONT, True, "硬编码字号")
    _expect(failures, "HardcodedColor", f"{FEATURES}/Bad2.swift", RED_COLOR, True, "硬编码颜色")
    _expect(failures, "UIColorLiteral", f"{FEATURES}/Bad3.swift", RED_UIKIT, True, "UIColor")
    _expect(failures, "TokensGreen", f"{FEATURES}/Good.swift", GREEN_TOKENS, False)
    _expect(failures, "DesignTokensWhitelist", f"{UI}/DesignTokens.swift", GREEN_TOKENS_FILE, False)
    _expect(failures, "EscapeGreen", f"{FEATURES}/Escape.swift", GREEN_ESCAPE, False)

    if failures:
        print("❌ G12 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1
    print("✅ G12 考试全过（写死字号/颜色/UIColor 红；令牌·DesignTokens·同行逃逸 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
