#!/usr/bin/env python3
"""G07 焦点结构（FR-SRCH-015；架构 §11.4）。

抓什么：输入控件出现在会被条件重建的位置 —— 搜索框丢焦点的根因（旧版 6 个版本修不住）。
可执行口径（只认这四种，不泛化成"所有 TextField"）：
  ① `List { ... }` 块内出现 `TextField(`；
  ② `Form { ... }` 块内出现 `TextField(`；
  ③ `Section(header: ...)` 的 header 括号内出现 `TextField(`；
  ④ `if ... { ... }` 条件块内出现 `TextField(`。
为什么编译器管不了：条件插入是合法 SwiftUI 代码，键盘只在真机上消失。
逃逸：违规同一行写 `// gate-g07-ok`（必须同一行）。

用法：python tools/gates/g07_focus_structure.py --root <repo>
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

GATE_ID = "G07"
TITLE = "焦点结构"
ESCAPE = re.compile(r"//\s*gate-g07-ok")

SCOPE_GLOBS = (
    "ios-v3/Packages/JZMusicUI/Sources/JZFeatures",
    "ios-v3/Packages/JZMusicUI/Sources/JZUI",
)

_TEXT_FIELD = re.compile(r"\bTextField\s*\(")
_LIST = re.compile(r"\b(?:List|Form)\s*(?:\([^)]*\))?\s*\{")
_SECTION_HEADER = re.compile(r"\bSection\s*\(\s*header\s*:")
_IF = re.compile(r"\bif\b[^{}\n]*\{")


def _brace_end(text: str, open_index: int) -> int:
    depth = 0
    for index in range(open_index, len(text)):
        char = text[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index
    return len(text)


def _paren_end(text: str, open_index: int) -> int:
    depth = 0
    for index in range(open_index, len(text)):
        char = text[index]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                return index
    return len(text)


def _report(violations: list[Violation], raw_lines: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
    if ESCAPE.search(raw_line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        for match in _LIST.finditer(code):
            start = match.end() - 1
            end = _brace_end(code, start)
            body = code[start:end]
            field = _TEXT_FIELD.search(body)
            if field:
                offset = start + field.start()
                _report(violations, raw_lines, rel, code, offset,
                        f"`{match.group(0).split('(')[0].strip()}` 块里有 TextField —— "
                        "输入控件会被列表条件重建，键盘会丢（FR-SRCH-015）")

        for match in _SECTION_HEADER.finditer(code):
            start = match.end() - 1
            end = _paren_end(code, start)
            header = code[start:end]
            field = _TEXT_FIELD.search(header)
            if field:
                offset = start + field.start()
                _report(violations, raw_lines, rel, code, offset,
                        "Section header 里有 TextField —— 段头条件高度会重建输入控件（FR-SRCH-015）")

        for match in _IF.finditer(code):
            start = match.end() - 1
            end = _brace_end(code, start)
            body = code[start:end]
            field = _TEXT_FIELD.search(body)
            if field:
                offset = start + field.start()
                _report(violations, raw_lines, rel, code, offset,
                        "TextField 在 if 条件块里 —— 条件一变输入控件重建，焦点丢失（FR-SRCH-015）")

    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件（List/Form/Section header/if 块）")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
