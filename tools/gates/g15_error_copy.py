#!/usr/bin/env python3
"""G15 错误文案（NFR-MULTI-007；架构 §11.4）。

抓什么：用户可见的失败/空态文案散落在视图里 —— 改一版文案要全仓搜，旧版同义词满天飞。

可执行口径（扫描 `JZFeatures/**` 与 `JZUI/**`）：
  字符串字面量（含插值外的文本）里出现下列任一词 → 红：
  `失败` `错误` `无法` `超时` `重试` `暂无` `网络` `请稍后` `不可用` `不能播放`
  文案必须来自 `JZCore/FailureCopy.swift`（`FailureCopy.xxx`）。
逃逸：违规同一行写 `// gate-g15-ok`。

说明：这里只判"错误/空态"这一类词，普通界面文案（歌名、按钮"播放"）不拦。

用法：python tools/gates/g15_error_copy.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import ScanResult, Violation, iter_swift_files, main_gate, read_text, relative

GATE_ID = "G15"
TITLE = "错误文案"
ESCAPE = re.compile(r"//\s*gate-g15-ok")

SCOPE_GLOBS = (
    "ios-v3/Packages/JZMusicUI/Sources/JZFeatures",
    "ios-v3/Packages/JZMusicUI/Sources/JZUI",
)

ERROR_WORDS = ("失败", "错误", "无法", "超时", "重试", "暂无", "网络", "请稍后",
               "不可用", "不能播放")


def string_literals(raw: str):
    """产出 (行号, 字面量内容)：跳过行注释、块注释，支持 `\"` 转义与三引号。"""
    index = 0
    length = len(raw)
    line = 1
    while index < length:
        char = raw[index]
        if char == "\n":
            line += 1
            index += 1
            continue
        if char == "/" and index + 1 < length and raw[index + 1] == "/":
            end = raw.find("\n", index)
            index = length if end < 0 else end
            continue
        if char == "/" and index + 1 < length and raw[index + 1] == "*":
            depth = 1
            index += 2
            while index < length and depth:
                if raw.startswith("/*", index):
                    depth += 1
                    index += 2
                elif raw.startswith("*/", index):
                    depth -= 1
                    index += 2
                else:
                    if raw[index] == "\n":
                        line += 1
                    index += 1
            continue
        if char == '"':
            triple = raw.startswith('"""', index)
            quote = '"""' if triple else '"'
            start_line = line
            cursor = index + len(quote)
            buffer: list[str] = []
            while cursor < length:
                if triple and raw.startswith('"""', cursor):
                    break
                if not triple and raw[cursor] == '"':
                    break
                if raw[cursor] == "\\" and cursor + 1 < length:
                    cursor += 2
                    continue
                if raw[cursor] == "\n":
                    line += 1
                buffer.append(raw[cursor])
                cursor += 1
            yield start_line, "".join(buffer)
            index = cursor + len(quote)
            continue
        index += 1


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        rel = relative(root, path)
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        for line, text in string_literals(raw):
            hit = next((word for word in ERROR_WORDS if word in text), None)
            if hit is None:
                continue
            raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            violations.append(Violation(
                path=rel, line=line, rule=GATE_ID,
                message=f"错误/空态文案「{text}」写死在视图里（含「{hit}」）—— "
                        "改成 FailureCopy 里的常量",
            ))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
