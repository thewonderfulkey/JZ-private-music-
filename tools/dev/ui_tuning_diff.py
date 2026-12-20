#!/usr/bin/env python3
"""把老板调参的 `ui-tuning.json` 与当前默认值对比，列出需要落码的字段。

用法：
  python tools/dev/ui_tuning_diff.py [ui-tuning.json] [--swift]

默认读 `evidence/v3-UI-S1/tuning/ui-tuning.json`；`--swift` 额外打印每个字段当前在
`ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/VisualPolicies.swift` 里的默认行，
方便逐项改默认值（不自动改文件，避免把未复核的值直接写进唯一源）。

只读：不修改任何文件。退出码 0 = 解析成功（无论是否有差异）；1 = 文件/格式问题。
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SWIFT = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/VisualPolicies.swift"
DEFAULT_JSON = ROOT / "evidence/v3-UI-S1/tuning/ui-tuning.json"

SECTIONS = {
    "player": "PlayerVisualTuning",
    "lyrics": "LyricVisualTuning",
    "chrome": "ChromeVisualTuning",
}


def parse_defaults() -> dict[str, dict[str, tuple[str, str]]]:
    """{section: {field: (type, raw_default)}} 从 VisualPolicies.swift 的 struct 默认值解析。"""
    text = SWIFT.read_text(encoding="utf-8")
    out: dict[str, dict[str, tuple[str, str]]] = {}
    for section, struct in SECTIONS.items():
        m = re.search(rf"public struct {struct}:.*?\{{(.*?)\n\}}", text, re.S)
        if not m:
            raise SystemExit(f"✘ 找不到 struct {struct}（{SWIFT}）")
        body = m.group(1)
        fields: dict[str, tuple[str, str]] = {}
        for line in body.splitlines():
            fm = re.match(r"\s*public var (\w+): (\w+) = (.+?)\s*$", line)
            if fm:
                fields[fm.group(1)] = (fm.group(2), fm.group(3))
        out[section] = fields
    return out


def load_values(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict) and isinstance(data.get("values"), dict):
        values = data["values"]
    else:
        values = data
    if not isinstance(values, dict):
        raise SystemExit("✘ JSON 不是对象")
    return values


def norm(raw: str):
    """Swift 默认字面量 → Python 可比较值。"""
    raw = raw.strip()
    if raw.startswith('"') and raw.endswith('"'):
        return raw[1:-1]
    if raw in ("true", "false"):
        return raw == "true"
    if raw.startswith("."):  # 枚举 rawValue 简写（.system → "system"）
        return raw[1:]
    try:
        if "." in raw:
            return float(raw)
        return int(raw)
    except ValueError:
        return raw


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("path", nargs="?", default=str(DEFAULT_JSON))
    ap.add_argument("--swift", action="store_true", help="打印当前默认行（便于逐项改）")
    args = ap.parse_args()
    path = Path(args.path)
    if not path.is_file():
        print(f"✘ 找不到调参文件：{path}")
        return 1
    defaults = parse_defaults()
    values = load_values(path)

    changes: list[tuple[str, str, object, object, str]] = []
    unknown: list[str] = []
    missing_sections = [s for s in SECTIONS if s not in values]
    for section, fields in defaults.items():
        got = values.get(section, {})
        if not isinstance(got, dict):
            print(f"✘ {section} 不是对象")
            return 1
        for key, (typ, raw) in fields.items():
            if key not in got:
                continue
            new = got[key]
            old = norm(raw)
            if isinstance(old, float) and isinstance(new, (int, float)):
                same = abs(old - float(new)) < 1e-9
            else:
                same = old == new
            if not same:
                changes.append((section, key, old, new, typ))
        for key in got:
            if key not in fields:
                unknown.append(f"{section}.{key}")

    print(f"调参文件：{path}")
    print(f"默认值来源：{SWIFT.relative_to(ROOT)}")
    if missing_sections:
        print(f"⚠ JSON 缺少整组：{', '.join(missing_sections)}（按无改动处理）")
    if unknown:
        print(f"⚠ 未知字段（当前实现不消费）：{', '.join(unknown)}")
    if not changes:
        print("✔ 与当前默认值完全一致：无需落码（或老板只保存了默认值）")
        return 0
    print(f"\n需要落码的字段：{len(changes)} 项\n")
    print(f"{'字段':38} {'当前默认':>14}   →   {'调参值':>14}")
    print("-" * 78)
    for section, key, old, new, typ in changes:
        print(f"{section + '.' + key:38} {str(old):>14}   →   {str(new):>14}   ({typ})")
    print("\nJSON 变更摘要：")
    summary: dict = {}
    for section, key, old, new, typ in changes:
        summary.setdefault(section, {})[key] = new
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    if args.swift:
        print("\n当前默认行（改这些行；改完跑 swift test + 阶段1 回归/正式包）：")
        text = SWIFT.read_text(encoding="utf-8")
        for section, key, old, new, typ in changes:
            pat = re.compile(rf"public var {re.escape(key)}: {re.escape(typ)} = [^\n]+")
            m = pat.search(text)
            if m:
                print(f"  [{section}] {m.group(0)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
