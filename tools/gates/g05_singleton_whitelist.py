#!/usr/bin/env python3
"""G05 单例白名单（NFR-ARCH-013；架构 §5.13 / §11.4）。

抓什么：新增的全局单例 / 可写全局。
为什么编译器管不了：`static let shared = SettingsStore()` 与"由 AppContainer 构造一次再注入"
都是合法 Swift，编译结果一模一样 —— 编译器不会问这个实例到底有几份。旧版两份
`SettingsStore`（`play_mode` / `quality` 两个真值源）就是从"再来一个 shared"长出来的。
所以这道闸不是"禁单例"，而是"每个单例都必须显式登记"。

可执行口径（去注释、去字符串后判；注释/字符串里的写法不算）：
  ① `static` / `class` 修饰的 `let|var`，名字恰为 `shared` 或 `instance`：
     `public static let shared`、`nonisolated static let shared`、`static var shared`、
     `static private(set) var shared`、`class var shared`、`static let instance = …` 都算；
  ② 花括号深度 0（文件级）的 `var`：`var globalSettings = SettingsStore()` —— 可写全局。
  名字按整词判：`sharedDefaults` / `instanceCount` / `myShared` 不算（不误伤普通常量与计算属性）。

允许（不抓）：经 `AppContainer` 构造并向下注入的实例；`static let` 普通常量
（如 `static let iso8601 = ISO8601DateFormatter()`）；普通实例属性；SwiftUI 的
`@State` / `@Environment` / `@AppStorage` 状态包装。名字不叫 shared/instance 的
"单例式缓存"不在本闸口径内（见 README「G05 单例白名单」的口径边界）。

逃逸标记：违规同一行写 `// singleton-ok`（必须同一行；写在上一行不算），
标记后面写清"唯一持有者是谁、为什么必须单例"。它只放行同一行的那一个声明，不放行同文件其它行。

扫描范围：`ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`
（Tests、Widget 等其它 target 不在范围 —— 它们不是长期运行的产品状态）。

用法：python tools/gates/g05_singleton_whitelist.py --root <repo>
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

GATE_ID = "G05"
TITLE = "单例白名单"
ESCAPE = re.compile(r"//\s*singleton-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

# ① static/class + shared/instance：名字整词匹配，避免 sharedDefaults / instanceCount 误伤
SINGLETON_DECL = re.compile(
    r"\b(?:static|class)\s+"
    r"(?:private\s*\(\s*set\s*\)\s*)?"
    r"(?:let|var)\s+"
    r"(?P<name>shared|instance)\b"
)

# ② 行首的文件级 var（花括号深度另算）：顶层可写全局
TOP_LEVEL_VAR = re.compile(
    r"(?m)^[ \t]*"
    r"(?:@[A-Za-z_][A-Za-z0-9_]*(?:[ \t]*\([^)\n]*\))?[ \t]+)*"
    r"(?:(?:public|internal|private|fileprivate|package"
    r"|nonisolated(?:[ \t]*\([^)\n]*\))?|weak|unowned)[ \t]+)*"
    r"var[ \t]+(?P<name>[A-Za-z_][A-Za-z0-9_]*)"
)


def _depth_at(code: str, index: int) -> int:
    """index 处的花括号深度（去注释/字符串后数，字符串里的花括号已不存在）。"""
    return code.count("{", 0, index) - code.count("}", 0, index)


def _has_escape(raw_lines: list[str], line: int) -> bool:
    index = line - 1
    return 0 <= index < len(raw_lines) and ESCAPE.search(raw_lines[index]) is not None


def _hits(code: str) -> list[tuple[int, str]]:
    """返回 (1-based 行号, 违规描述)，按行号排序。"""
    hits: list[tuple[int, str]] = []

    for match in SINGLETON_DECL.finditer(code):
        form = re.sub(r"\s+", " ", match.group(0)).strip()
        hits.append((
            line_of(code, match.start()),
            f"新增全局单例 `{form}`",
        ))

    for match in TOP_LEVEL_VAR.finditer(code):
        if _depth_at(code, match.start()) != 0:
            continue
        hits.append((
            line_of(code, match.start()),
            f"新增文件级可写全局 `var {match.group('name')}`",
        ))

    hits.sort(key=lambda item: item[0])
    return hits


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
        for line, form in _hits(code):
            if _has_escape(raw_lines, line):
                continue
            violations.append(
                Violation(
                    path=rel,
                    line=line,
                    rule=GATE_ID,
                    message=(
                        f"{form} —— 全局状态只许在 AppContainer 构造一次再注入"
                        f"（NFR-ARCH-013）；旧版两份 SettingsStore 就是第二个 shared 长出来的。"
                        f"确需单例就在同一行标 // singleton-ok 并写明唯一持有者与原因"
                    ),
                )
            )
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
