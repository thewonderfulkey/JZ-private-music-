#!/usr/bin/env python3
"""G03 静默失败（NFR-REL-001 / NFR-REL-002；架构 §7.5 / §11.4）。

抓什么：把失败吞掉的两种写法——`try?` 和空 `catch { }`。
为什么编译器管不了：两者都是合法语法，编译器不会告诉你"这个错误被丢了"。

扫描范围（核心 / 领域 / 网络三处最容易吞错的地方）：
  - ios-v3/Packages/JZCoreKit/Sources/JZCore/**
  - ios-v3/Packages/JZCoreKit/Sources/JZDomain/**
  - ios-v3/Packages/JZMusicUI/Sources/JZNetwork/**

可执行口径（去注释、去字符串后）：
  ① `try` 后面跟 `?`（try?）→ 红；
  ② `catch` 的花括号里没有任何语句（`catch {}` / `catch { }` / 跨行的空 catch）→ 红。
  允许：`catch { return }`、`catch { throw ... }`、`catch { mapFailure(...) }` 等有语句的 catch
        —— 失败必须映射成 AppFailure 并向上返回。
逃逸标记：`// gate-g03-ok`。try? 标在同一行；空 catch 标在 catch 起始行到 `}` 之间任一行即可。

用法：python tools/gates/g03_silent_failure.py --root <repo>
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

GATE_ID = "G03"
TITLE = "静默失败"
ESCAPE = re.compile(r"//\s*gate-g03-ok")

SCOPE_GLOBS = (
    "ios-v3/Packages/JZCoreKit/Sources/JZCore",
    "ios-v3/Packages/JZCoreKit/Sources/JZDomain",
    "ios-v3/Packages/JZMusicUI/Sources/JZNetwork",
)

_TRY_OPTIONAL = re.compile(r"\btry\s*\?")
# catch [let x / (error)] 后紧跟只有空白的 {}（{ 前不许跨过别的花括号）
_EMPTY_CATCH = re.compile(r"\bcatch\b[^{}]*\{\s*\}")


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []

    for path in files:
        rel = relative(root, path)
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)
        code_lines = code.splitlines()

        # ① try?
        for index, line in enumerate(code_lines):
            match = _TRY_OPTIONAL.search(line)
            if not match:
                continue
            raw_line = raw_lines[index] if index < len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            violations.append(
                Violation(
                    path=rel,
                    line=index + 1,
                    rule=GATE_ID,
                    message=(
                        "try? 把错误吞掉了 —— 失败必须映射成 AppFailure 并向上返回"
                        "（throw / 返回 Result / 交给上层处理）；确需特例标 // gate-g03-ok"
                    ),
                )
            )

        # ② 空 catch（可能跨行）
        for match in _EMPTY_CATCH.finditer(code):
            start_line = line_of(code, match.start())
            end_line = line_of(code, max(match.start(), match.end() - 1))
            escaped = any(
                ESCAPE.search(raw_lines[lineno - 1])
                for lineno in range(start_line, end_line + 1)
                if 0 < lineno <= len(raw_lines)
            )
            if escaped:
                continue
            violations.append(
                Violation(
                    path=rel,
                    line=start_line,
                    rule=GATE_ID,
                    message=(
                        "空 catch {} 把失败静默掉了 —— catch 里必须有动作"
                        "（映射 AppFailure / 记录并上报），确需特例标 // gate-g03-ok"
                    ),
                )
            )

    # 同一行不重复报（try? 与空 catch 一般不同行，防御性去重）
    unique: dict[tuple[str, int], Violation] = {}
    for violation in violations:
        unique.setdefault((violation.path, violation.line), violation)
    return ScanResult(list(unique.values()), f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
