#!/usr/bin/env python3
"""G06 规模上限（NFR-ARCH-011；架构 §11.4）。

抓什么：单文件 > 600 行、单类型 > 400 行 —— 旧版 `NowPlayingView` 1958 行、`AudioPlayer` 2426 行
都是这么长出来的：编译器不管文件多长，长到一定程度就没人敢拆、没人敢看。

可执行口径：
  - 扫描 `ios-v3/Packages/*/Sources/**/*.swift` 与 `ios-v3/App/**/*.swift`（不含 Tests）；
  - 文件行数 > `MAX_FILE_LINES` → 红（报在第 1 行）；
  - 单个 `class/struct/enum/actor/protocol/extension` 从声明到右花括号 > `MAX_TYPE_LINES` → 红。
逃逸：违规同一行写 `// gate-g06-ok`（拆不开的生成代码/大表格）。

用法：python tools/gates/g06_size_limit.py --root <repo>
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
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
)

GATE_ID = "G06"
TITLE = "规模上限"
ESCAPE = re.compile(r"//\s*gate-g06-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

MAX_FILE_LINES = 600
MAX_TYPE_LINES = 400

TYPE_DECL = re.compile(
    r"^[ \t]*(?:@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?\s+)*"
    r"(?:public\s+|internal\s+|private\s+|fileprivate\s+|open\s+|final\s+)*"
    r"(class|struct|enum|actor|protocol|extension)\s+([A-Za-z_][A-Za-z0-9_]*)",
    re.MULTILINE,
)


def _extent(code: str, start: int) -> int:
    """从声明位置到配对的 `}`，返回结束下标；找不到返回 -1。"""
    begin = code.find("{", start)
    if begin < 0:
        return -1
    depth = 0
    for index in range(begin, len(code)):
        char = code[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index
    return -1


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        rel = relative(root, path)
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        if len(raw_lines) > MAX_FILE_LINES and not ESCAPE.search(raw_lines[0]):
            violations.append(Violation(
                path=rel, line=1, rule=GATE_ID,
                message=f"文件 {len(raw_lines)} 行，超过 {MAX_FILE_LINES} 行上限 —— "
                        "按面板/职责拆文件（G06）",
            ))
        code = strip_comments_and_strings(raw)
        for match in TYPE_DECL.finditer(code):
            end = _extent(code, match.end())
            if end < 0:
                continue
            start_line = code.count("\n", 0, match.start()) + 1
            end_line = code.count("\n", 0, end) + 1
            span = end_line - start_line + 1
            if span <= MAX_TYPE_LINES:
                continue
            raw_line = raw_lines[start_line - 1] if start_line - 1 < len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            violations.append(Violation(
                path=rel, line=start_line, rule=GATE_ID,
                message=f"{match.group(1)} {match.group(2)} 有 {span} 行，"
                        f"超过 {MAX_TYPE_LINES} 行上限 —— 拆成面板/子类型（G06）",
            ))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
