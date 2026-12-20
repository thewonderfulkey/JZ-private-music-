#!/usr/bin/env python3
"""G32 的考试：青绿/单值/两套主色/无根 tint/写死主色 → 红；朱砂 + 明暗 + 单源 + 根 tint → 绿。

用法：python tools/gates/g32_accent_single_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g32_accent_single_source.py")
POLICIES = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/AppearancePolicies.swift"
TOKENS = "ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift"
ACCENT = "ios-v3/App/Resources/Assets.xcassets/AccentColor.colorset/Contents.json"
ROOT = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"

LIGHT = "0.690, green: 0.227, blue: 0.180"
DARK = "1.0, green: 0.541, blue: 0.463"

POLICIES_OK = f"""import Foundation
public enum AppearanceTheme {{
    public static let light = AppearancePalette(
        background: AppearanceColor(red: 0.980, green: 0.973, blue: 0.953),
        surface: AppearanceColor(red: 1.000, green: 0.992, blue: 0.973),
        primaryText: AppearanceColor(red: 0.180, green: 0.165, blue: 0.141),
        secondaryText: AppearanceColor(red: 0.455, green: 0.424, blue: 0.376),
        accent: AppearanceColor(red: {LIGHT}),
        accentFill: AppearanceColor(red: {LIGHT}),
        onAccent: AppearanceColor(red: 1, green: 1, blue: 1)
    )
    public static let dark = AppearancePalette(
        background: AppearanceColor(red: 0.055, green: 0.051, blue: 0.043),
        surface: AppearanceColor(red: 0.106, green: 0.098, blue: 0.086),
        primaryText: AppearanceColor(red: 0.949, green: 0.933, blue: 0.902),
        secondaryText: AppearanceColor(red: 0.718, green: 0.690, blue: 0.643),
        accent: AppearanceColor(red: {DARK}),
        accentFill: AppearanceColor(red: {DARK}),
        onAccent: AppearanceColor(red: 0.106, green: 0.098, blue: 0.086)
    )
}}
"""

TOKENS_OK = """import SwiftUI
import JZCore
public enum Palette {
    public static let accent = dynamicColor(\\.accent)
}
private func dynamicColor(_ keyPath: KeyPath<AppearancePalette, AppearanceColor>) -> Color {
    let palette = AppearanceTheme.palette(for: .system, systemIsDark: false)
    return Color(uiColor: .clear)
}
"""

ROOT_OK = """import SwiftUI
public struct RootShellView: View {
    public var body: some View { Color.clear.tint(Palette.accent) }
}
"""


def _accent_json(light=(0.690, 0.227, 0.180), dark=(1.0, 0.541, 0.463), with_dark=True) -> str:
    def entry(rgb, is_dark=False):
        e = {"color": {"color-space": "srgb", "components": {
            "alpha": "1.000", "red": f"{rgb[0]:.3f}", "green": f"{rgb[1]:.3f}", "blue": f"{rgb[2]:.3f}"}},
            "idiom": "universal"}
        if is_dark:
            e["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        return e
    colors = [entry(light)]
    if with_dark:
        colors.append(entry(dark, True))
    return json.dumps({"colors": colors, "info": {"author": "xcode", "version": 1}})


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _fixture(root: Path) -> None:
    _write(root, POLICIES, POLICIES_OK)
    _write(root, TOKENS, TOKENS_OK)
    _write(root, ACCENT, _accent_json())
    _write(root, ROOT, ROOT_OK)


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run([sys.executable, str(GATE), "--root", str(root)],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


def _case(name: str, mutate, expect_red: bool) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _fixture(root)
        mutate(root)
        code, out = _run(root)
        if expect_red and code == 0:
            raise SystemExit(f"✘ {name}：应红但绿了\n{out}")
        if not expect_red and code != 0:
            raise SystemExit(f"✘ {name}：应绿但红了\n{out}")


def main() -> int:
    _case("齐全（朱砂 + 明暗 + 单源 + 根 tint）", lambda r: None, False)
    _case("AccentColor 只有单值", lambda r: _write(r, ACCENT, _accent_json(with_dark=False)), True)
    _case("AccentColor 与令牌不一致", lambda r: _write(r, ACCENT, _accent_json(dark=(0.2, 0.55, 0.48))), True)
    _case("浅色主色退回青绿", lambda r: _write(r, POLICIES, POLICIES_OK.replace(LIGHT, "0.20, green: 0.55, blue: 0.48")), True)
    _case("accent != accentFill", lambda r: _write(r, POLICIES, POLICIES_OK.replace(
        f"accentFill: AppearanceColor(red: {LIGHT})", "accentFill: AppearanceColor(red: 0.590, green: 0.227, blue: 0.180)")), True)
    _case("根层没有 tint", lambda r: _write(r, ROOT, "import SwiftUI\nstruct RootShellView: View { var body: some View { Color.clear } }\n"), True)
    _case("Palette 不动态取色", lambda r: _write(r, TOKENS, "import SwiftUI\npublic enum Palette {\n    public static let accent = Color.red\n}\n"), True)
    _case("源码残留旧青绿 #338C7A", lambda r: _write(r, TOKENS, TOKENS_OK + "\n// #338C7A\n"), True)
    print("✅ G32 考试通过：青绿/单值/两套主色/无根 tint/写死主色都红；朱砂单源正确绿")
    return 0


if __name__ == "__main__":
    sys.exit(main())
