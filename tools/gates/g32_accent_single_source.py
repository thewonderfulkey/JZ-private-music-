#!/usr/bin/env python3
"""G32 主色单源门（U06 / P1；P14 六道 UI 门之「设计令牌门」）。

抓什么：浅色主色回到朱砂（不是青绿）、明暗两套主色只有一个真值源：
  ① `AppearancePolicies.swift`：light accent 必须是朱砂（red > green/blue），且 accent == accentFill；
     dark accent == dark accentFill；
  ② `AccentColor.colorset`：必须含 light/dark 两值，且与 `AppearanceTheme.light/dark.accent` 一致
     （否则系统控件与自绘控件两套主色 —— U06 的「青绿返回键 + 珊瑚自绘」）；
  ③ `DesignTokens.swift`：Palette 必须从 `AppearanceTheme.palette` 动态取色（单一源），
     不得再写死旧青绿/旧主色；
  ④ `RootShellView.swift`：根层 `.tint(Palette.accent)` 在位（系统控件统一主色）。
逃逸：违规同一行写 `// gate-g32-ok`（当前不需要）。

用法：python tools/gates/g32_accent_single_source.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from gate_util import ScanResult, Violation, main_gate, read_text, relative

GATE_ID = "G32"
TITLE = "主色单源门（朱砂 / AccentColor 明暗 / 根 tint）"
ESCAPE = re.compile(r"//\s*gate-g32-ok")

POLICIES = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/AppearancePolicies.swift"
TOKENS = "ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift"
ACCENT = "ios-v3/App/Resources/Assets.xcassets/AccentColor.colorset/Contents.json"
ROOT = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"
TOL = 0.002
OLD_TEAL = ("338C7A", "297869", "0.20, green: 0.55", "0.16, green: 0.47")


def _bad(v: list[Violation], path: str, message: str, line: int = 1) -> None:
    v.append(Violation(path=path, line=line, rule=GATE_ID, message=message))


def _close(a: float, b: float) -> bool:
    return abs(a - b) <= TOL


def _triple(text: str, key: str) -> tuple[float, float, float] | None:
    m = re.search(
        key + r":\s*AppearanceColor\(red:\s*([\d.]+),\s*green:\s*([\d.]+),\s*blue:\s*([\d.]+)\)",
        text,
    )
    if not m:
        return None
    return float(m.group(1)), float(m.group(2)), float(m.group(3))


def _policies(root: Path, v: list[Violation]) -> tuple[tuple[float, ...] | None, tuple[float, ...] | None]:
    path = root / POLICIES
    text = read_text(path) or ""
    if not text:
        _bad(v, POLICIES, "缺少 AppearancePolicies.swift")
        return None, None
    light_m = re.search(r"static let light = AppearancePalette\((.*?)\n\s*\)", text, re.S)
    dark_m = re.search(r"static let dark = AppearancePalette\((.*?)\n\s*\)", text, re.S)
    if not light_m or not dark_m:
        _bad(v, POLICIES, "找不到 light/dark 两套 AppearancePalette")
        return None, None
    light_a = _triple(light_m.group(1), "accent")
    light_f = _triple(light_m.group(1), "accentFill")
    dark_a = _triple(dark_m.group(1), "accent")
    dark_f = _triple(dark_m.group(1), "accentFill")
    if light_a is None or light_f is None or dark_a is None or dark_f is None:
        _bad(v, POLICIES, "light/dark 的 accent / accentFill 必须都是 AppearanceColor(red:green:blue:) 字面量（单一真值源）")
        return light_a, dark_a
    if not (light_a[0] > light_a[1] and light_a[0] > light_a[2]):
        _bad(v, POLICIES, f"浅色主色必须是朱砂（red > green/blue），实际 {light_a}（青绿回退？）")
    if not (dark_a[0] > dark_a[1] and dark_a[0] > dark_a[2]):
        _bad(v, POLICIES, f"暗色主色必须是朱砂/珊瑚（red 最大），实际 {dark_a}")
    if not all(_close(x, y) for x, y in zip(light_a, light_f)):
        _bad(v, POLICIES, f"浅色 accent 与 accentFill 应同一主色（单一主色源），实际 {light_a} vs {light_f}")
    if not all(_close(x, y) for x, y in zip(dark_a, dark_f)):
        _bad(v, POLICIES, f"暗色 accent 与 accentFill 应同一主色（单一主色源），实际 {dark_a} vs {dark_f}")
    return light_a, dark_a


def _accent_asset(root: Path, v: list[Violation], light_a, dark_a) -> None:
    path = root / ACCENT
    if not path.is_file():
        _bad(v, ACCENT, "缺少 AccentColor.colorset（系统控件主色；v3 曾只有青绿单色）")
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        _bad(v, ACCENT, f"AccentColor 不是合法 JSON：{exc}")
        return
    colors = data.get("colors") or []
    light = [c for c in colors if isinstance(c, dict) and not c.get("appearances")]
    dark = [c for c in colors if isinstance(c, dict) and c.get("appearances")]
    if not light or not dark:
        _bad(v, ACCENT, f"AccentColor 必须含 light+dark 两值（实际 light={len(light)} dark={len(dark)}；单值会让深色系统控件与自绘控件两套主色）")
        return

    def rgb(entry: dict) -> tuple[float, float, float] | None:
        comp = (entry.get("color") or {}).get("components") or {}
        try:
            return float(comp.get("red", -1)), float(comp.get("green", -1)), float(comp.get("blue", -1))
        except (TypeError, ValueError):
            return None

    lrgb = rgb(light[0])
    drgb = rgb(dark[0])
    if lrgb is None or drgb is None:
        _bad(v, ACCENT, "AccentColor 条目缺 rgb components")
        return
    if light_a is not None and not all(_close(x, y) for x, y in zip(lrgb, light_a)):
        _bad(v, ACCENT, f"AccentColor 浅色 {lrgb} 与 AppearanceTheme.light.accent {light_a} 不一致（两套主色）")
    if dark_a is not None and not all(_close(x, y) for x, y in zip(drgb, dark_a)):
        _bad(v, ACCENT, f"AccentColor 暗色 {drgb} 与 AppearanceTheme.dark.accent {dark_a} 不一致（两套主色）")
    if not (lrgb[0] > lrgb[1] and lrgb[0] > lrgb[2]):
        _bad(v, ACCENT, f"AccentColor 浅色必须是朱砂（red 最大），实际 {lrgb}")


def _tokens_and_root(root: Path, v: list[Violation]) -> None:
    tok_path = root / TOKENS
    tok = read_text(tok_path) or ""
    if not tok:
        _bad(v, TOKENS, "缺少 DesignTokens.swift")
    else:
        if "AppearanceTheme.palette" not in tok or r"dynamicColor(\.accent)" not in tok:
            _bad(v, TOKENS, "Palette.accent 必须由 AppearanceTheme.palette 动态取色（单一主色源）；不得写死旧青绿/旧主色")
        for bad in OLD_TEAL:
            if bad in tok:
                _bad(v, TOKENS, f"DesignTokens 仍含旧青绿主色片段 {bad!r}（应已回到朱砂）")
    root_path = root / ROOT
    rt = read_text(root_path) or ""
    if not rt:
        _bad(v, ROOT, "缺少 RootShellView.swift")
    elif ".tint(Palette.accent)" not in rt:
        _bad(v, ROOT, "根层缺 `.tint(Palette.accent)`（系统控件会退回 AccentColor 之外的第二主色）")
    # JZFeatures/JZUI 里不得遗留旧青绿字面量
    base = root / "ios-v3/Packages/JZMusicUI/Sources"
    if base.is_dir():
        for path in sorted(base.rglob("*.swift")):
            text = read_text(path) or ""
            for bad in OLD_TEAL[:2]:
                if bad in text:
                    _bad(v, relative(root, path), f"仍含旧青绿主色 #{bad}（应已回到朱砂）")


def scan(root: Path, _opts) -> ScanResult:
    violations: list[Violation] = []
    light_a, dark_a = _policies(root, violations)
    _accent_asset(root, violations, light_a, dark_a)
    _tokens_and_root(root, violations)
    return ScanResult(violations, "检查 AppearancePolicies 朱砂 / AccentColor 明暗 / Palette 单源 / 根 tint")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
