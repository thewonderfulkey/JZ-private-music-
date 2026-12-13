#!/usr/bin/env python3
"""G12 设计令牌（NFR-UI-002/005；架构 §8.5 / §11.4）。

抓什么：视图层硬编码字号/颜色 —— 设计一改就要全仓搜数字，旧版就是这么散的。

可执行口径（扫描 `JZFeatures/**` 与 `JZUI/**`，`DesignTokens.swift` 除外）：
  ① `.font(.system(size: ...))` —— 字号必须用 `Typography` / `LyricType`；
  ② `Color(red:` / `Color(white:` / `Color(hue:` —— 颜色必须用 `Palette`；
  ③ `UIColor(` / `#colorLiteral` —— 同上。
逃逸：违规同一行写 `// gate-g12-ok`。

用法：python tools/gates/g12_design_tokens.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    iter_swift_files,
    line_of,
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
)

GATE_ID = "G12"
TITLE = "设计令牌"
ESCAPE = re.compile(r"//\s*gate-g12-ok")

SCOPE_GLOBS = (
    "ios-v3/Packages/JZMusicUI/Sources/JZFeatures",
    "ios-v3/Packages/JZMusicUI/Sources/JZUI",
)
WHITELIST = ("ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift",)

PATTERNS = (
    (re.compile(r"\.font\s*\(\s*\.system\s*\(\s*size\s*:"),
     "硬编码字号 —— 用 Typography / LyricType 里的令牌"),
    (re.compile(r"\bColor\s*\(\s*(?:red|white|hue)\s*:"),
     "硬编码颜色 —— 用 Palette 里的令牌"),
    (re.compile(r"\bUIColor\s*\("),
     "视图直接构造 UIColor —— 颜色只许来自 Palette"),
    (re.compile(r"#colorLiteral"),
     "颜色字面量 —— 颜色只许来自 Palette"),
)


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        rel = relative(root, path)
        if rel in WHITELIST:
            continue
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)
        for pattern, message in PATTERNS:
            for match in pattern.finditer(code):
                line = line_of(code, match.start())
                raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
                if ESCAPE.search(raw_line):
                    continue
                violations.append(Violation(path=rel, line=line, rule=GATE_ID,
                                            message=message))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
