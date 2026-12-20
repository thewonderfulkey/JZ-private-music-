#!/usr/bin/env python3
"""把老板 `ui-tuning.json` 落码：改 `VisualPolicies.swift` 默认值 + 同步 `VisualPoliciesTests` 的默认值快照。

用法：
  python tools/dev/apply_ui_tuning.py <ui-tuning.json>            # dry-run：只列将改的行
  python tools/dev/apply_ui_tuning.py <ui-tuning.json> --apply    # 真写（写前先看 dry-run；git 可回退）

只改：
  - ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/VisualPolicies.swift 里三组 struct 的 `public var x: T = 默认值`
  - ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/VisualPoliciesTests.swift 里 `testTuningDefaultsMatchOldAppLayout` 对应的断言
保留原文件换行风格（CRLF/LF，不整文件 diff）；数值等价（0.30 vs 0.3）不算变化。
不自动做的事（落码后手动/脚本）：
  1. 跑 `swift test` + `run_all.py`；
  2. 删 `ios-v3/Packages/JZMusicUI/Package.swift` 两处 `.define("JZ_UI_TUNING")` → 正式包（G31 转正式态）；
  3. 重建正式包；`TuningUITests` 自动转「无调参入口」断言（不 skip）；更新文档/证据/对照图。
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SWIFT = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/VisualPolicies.swift"
TESTS = ROOT / "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/VisualPoliciesTests.swift"

SECTIONS = {"player": "PlayerVisualTuning", "lyrics": "LyricVisualTuning", "chrome": "ChromeVisualTuning"}

# 只同步 testTuningDefaultsMatchOldAppLayout 里被 pin 的字段（其它字段变化不影响该测试）。
PINNED = {
    ("player", "coverMaxSide"), ("player", "coverCornerRadius"), ("player", "titleFontSize"),
    ("player", "titleFontWeight"), ("player", "artistFontSize"), ("player", "playDiameter"),
    ("player", "progressThickness"), ("player", "backdropBlur"),
    ("lyrics", "fontSize"), ("lyrics", "otherFontSize"), ("lyrics", "otherOpacity"),
    ("lyrics", "currentWeight"),
    ("chrome", "tabBarHeight"), ("chrome", "miniHeight"), ("chrome", "miniCoverSide"),
    ("chrome", "rowMinHeight"), ("chrome", "rowArtworkSide"), ("chrome", "rowArtworkRadius"),
}


def read_text(path: Path) -> tuple[str, bool]:
    raw = path.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    return raw.replace("\r\n", "\n"), crlf


def write_text(path: Path, text: str, crlf: bool) -> None:
    data = text.replace("\n", "\r\n") if crlf else text
    path.write_bytes(data.encode("utf-8"))


def is_enum(typ: str, old_lit: str) -> bool:
    return typ.startswith("Tuning") or old_lit.startswith(".")


def swift_literal(value, typ: str, old_lit: str) -> str:
    if typ == "String":
        return json.dumps(value, ensure_ascii=False)
    if typ == "Bool":
        return "true" if value else "false"
    if is_enum(typ, old_lit):
        return f".{value}"
    if typ == "Double":
        return str(value) if isinstance(value, int) else f"{float(value):g}"
    if typ == "Int":
        return str(int(value))
    return str(value)


def normalized(value, typ: str, old_lit: str):
    """把 JSON 值 / Swift 字面量归一成可比较值。"""
    if typ == "Bool":
        return bool(value)
    if typ == "String":
        return str(value)
    if is_enum(typ, old_lit):
        return str(value).lstrip(".")
    if typ in ("Double", "Int"):
        return float(value)
    return str(value)


def same_value(new_value, typ: str, old_lit: str) -> bool:
    try:
        return normalized(new_value, typ, old_lit) == normalized(
            old_lit.strip('"'), typ, old_lit
        )
    except (TypeError, ValueError):
        return False


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("path")
    ap.add_argument("--apply", action="store_true")
    args = ap.parse_args()
    data = json.loads(Path(args.path).read_text(encoding="utf-8"))
    values = data.get("values", data)
    if not isinstance(values, dict):
        print("✘ JSON 不是对象/缺 values")
        return 1

    sw, sw_crlf = read_text(SWIFT)
    tests, tests_crlf = read_text(TESTS)
    changes: list[tuple[str, str, str, str, str]] = []  # (section, field, typ, old_lit, new_lit)

    struct_spans: dict[str, tuple[int, int]] = {}
    for section, struct in SECTIONS.items():
        m = re.search(rf"public struct {struct}:.*?\{{(.*?)\n\}}", sw, re.S)
        if not m:
            print(f"✘ 找不到 struct {struct}")
            return 1
        struct_spans[section] = (m.start(1), m.end(1))
        body = sw[m.start(1):m.end(1)]
        got = values.get(section) or {}
        for line_m in re.finditer(r"public var (\w+): (\w+) = ([^\n]+)", body):
            field, typ, old_lit = line_m.group(1), line_m.group(2), line_m.group(3).strip()
            if field not in got:
                continue
            if same_value(got[field], typ, old_lit):
                continue
            changes.append((section, field, typ, old_lit, swift_literal(got[field], typ, old_lit)))

    if not changes:
        print("✔ 没有字段变化（JSON 与当前默认值语义一致）")
        return 0

    print(f"将改 {len(changes)} 个默认值：")
    for section, field, typ, old, new in changes:
        print(f"  {section}.{field}: {old} → {new} ({typ})")

    test_updates: list[tuple[str, str]] = []
    for section, field, typ, _old, _new in changes:
        if (section, field) not in PINNED:
            continue
        exp = swift_literal(values[section][field], typ, _old)
        if is_enum(typ, _old):
            exp = f".{values[section][field]}"
        pat = re.compile(rf"XCTAssertEqual\(values\.{re.escape(section)}\.{re.escape(field)}, ([^)]+)\)")
        tm = pat.search(tests)
        if tm and tm.group(1).strip() != exp:
            test_updates.append((tm.group(0), f"XCTAssertEqual(values.{section}.{field}, {exp})"))
    if test_updates:
        print(f"\n同步测试快照 {len(test_updates)} 行：")
        for old, new in test_updates:
            print(f"  {old}  →  {new}")
    if not args.apply:
        print("\n（dry-run；加 --apply 才写文件）")
        return 0

    # 1) VisualPolicies.swift：在各自 struct 体内精确替换（保留注释/换行）
    for section, field, typ, old, new in changes:
        start, end = struct_spans[section]
        body = sw[start:end]
        pat = re.compile(
            rf"(public var {re.escape(field)}: {re.escape(typ)} = ){re.escape(old)}(?=\s*(?://.*)?$)",
            re.M,
        )
        body, n = pat.subn(lambda mm: mm.group(1) + new, body, count=1)
        if n != 1:
            print(f"✘ 替换 {section}.{field} 失败（匹配 {n} 处）")
            return 1
        sw = sw[:start] + body + sw[end:]
        # 后续字段在文件中位置不变（只替换字面量），span 仍有效。
    write_text(SWIFT, sw, sw_crlf)

    # 2) tests
    if test_updates:
        for old, new in test_updates:
            if old not in tests:
                print(f"✘ 测试快照找不到：{old}")
                return 1
            tests = tests.replace(old, new, 1)
        write_text(TESTS, tests, tests_crlf)

    print(f"\n✔ 已写入 {SWIFT.relative_to(ROOT)}" + (f" 与 {TESTS.relative_to(ROOT)}" if test_updates else ""))
    print("下一步：swift test → 删 Package.swift 两处 JZ_UI_TUNING → run_all → 正式包。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
