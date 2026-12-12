#!/usr/bin/env python3
"""G01 内联数字（NFR-ARCH-007 阈值集中；架构 §7.5 / §11.4）。

抓什么：超时 / 预算 / 上限 / 阈值类的数字字面量，出现在 TimeBudget 或 Policies 之外。
为什么编译器管不了：数字是合法语法，`timeout: 12` 和 `timeout: budget` 一样能编译。

可执行口径（只认这四种写法，不泛化成"所有数字"）：
  ① 变量/常量赋值，名字命中关键词表：let timeout = 8 / private let maxRetries: Int = 3
  ② 函数默认参数，名字命中：func fetch(timeout: TimeInterval = 5)
  ③ 时间单位调用：Duration.seconds(8) / .milliseconds(2500) / TimeInterval = 15
  ④ 命名实参，名字命中：fetch(url, timeout: 12) / retry: 2 / limit: 20
  关键词表：timeout deadline budget interval delay retry retries maxAttempts maxCount
            maxRetries capacity limit threshold tolerance duration milliseconds seconds ms secs
  名字按 camelCase/下划线拆词后命中（如 maxRetries、searchTimeoutSeconds），或整名命中。
  数字 0 / 1 不算（循环起点、默认开关之类）；注释和字符串里的数字不扫（公共扫描器已去掉）。

允许的位置（只有这两类，逃逸判据必须可执行）：
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift`（TimeBudget 表）；
  - 路径含 `/Policies/`，或文件名以 `Policies` 开头（`Policies*.swift`）。
逃逸标记：违规同一行写 `// gate-g01-ok`（必须同一行；写在上一行不算）。

用法：python tools/gates/g01_inline_numbers.py --root <repo>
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

GATE_ID = "G01"
TITLE = "内联数字"
ESCAPE = re.compile(r"//\s*gate-g01-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")
TIME_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift"

# 数字字面量：前后不许粘在标识符/小数点（避免 0x1F、player2、.5 之类误抓）
_NUM = r"(?<![\w.])(\d[\d_]*(?:\.\d+)?)(?![\w.])"

# 关键词表：命中即视为"超时/预算/上限/阈值"类名字
WHOLE_KEYWORDS = {
    "timeout", "deadline", "budget", "interval", "delay", "retry", "retries",
    "maxattempts", "maxcount", "maxretries", "capacity", "limit", "threshold",
    "tolerance", "duration", "milliseconds", "seconds", "ms", "secs",
}
# camelCase 拆开后，单个词命中即可（searchTimeoutSeconds / retryDelay ...）
TOKEN_KEYWORDS = {
    "timeout", "deadline", "budget", "interval", "delay", "retry", "retries",
    "capacity", "limit", "threshold", "tolerance", "duration", "milliseconds",
    "seconds", "ms", "secs",
}

_ASSIGN = re.compile(
    r"\b(?:let|var)\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*[^=\n]+)?=\s*([^=\n]+)"
)
_DEFAULT_PARAM = re.compile(
    r"\b([A-Za-z_][A-Za-z0-9_]*)\s*:\s*[^=,()\n]+=\s*([^,)\n]+)"
)
_DURATION_CALL = re.compile(
    r"(?:Duration\s*)?\.\s*(?:seconds|milliseconds|microseconds|nanoseconds|minutes|hours)"
    r"\s*\(\s*" + _NUM + r"\s*\)"
)
_TIME_INTERVAL = re.compile(r"\bTimeInterval\s*=\s*" + _NUM)
_NAMED_ARG = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*:\s*" + _NUM)
_NUM_SEARCH = re.compile(_NUM)


def _split_words(name: str) -> list[str]:
    """camelCase / snake_case -> 小写词列表（maxRetries -> max, retries）。"""
    pieces = re.split(r"[_\s]+", name)
    words: list[str] = []
    for piece in pieces:
        piece = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", piece)
        piece = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1 \2", piece)
        words.extend(w.lower() for w in piece.split() if w)
    return words


def _name_hits(name: str) -> bool:
    compact = re.sub(r"[^a-z0-9]", "", name.lower())
    if compact in WHOLE_KEYWORDS:
        return True
    return any(word in TOKEN_KEYWORDS for word in _split_words(name))


def _is_allowed_number(raw: str) -> bool:
    try:
        value = float(raw.replace("_", ""))
    except ValueError:
        return True
    return value in (0.0, 1.0)


def _first_number(rhs: str) -> str | None:
    for match in _NUM_SEARCH.finditer(rhs):
        if not _is_allowed_number(match.group(1)):
            return match.group(1)
    return None


def _hits(code: str) -> list[tuple[str, str]]:
    """一行（已去注释/字符串）里命中的 (数字, 写法说明)，去重保序。"""
    hits: list[tuple[str, str]] = []

    for match in _ASSIGN.finditer(code):
        name, rhs = match.group(1), match.group(2)
        if not _name_hits(name):
            continue
        number = _first_number(rhs)
        if number is not None:
            hits.append((number, f"`{name}` 赋值"))

    for match in _DEFAULT_PARAM.finditer(code):
        name, default = match.group(1), match.group(2)
        if not _name_hits(name):
            continue
        number = _first_number(default)
        if number is not None:
            hits.append((number, f"`{name}:` 默认参数"))

    for match in _DURATION_CALL.finditer(code):
        number = match.group(1)
        if not _is_allowed_number(number):
            hits.append((number, "时间单位调用"))

    for match in _TIME_INTERVAL.finditer(code):
        number = match.group(1)
        if not _is_allowed_number(number):
            hits.append((number, "`TimeInterval` 赋值"))

    for match in _NAMED_ARG.finditer(code):
        name, number = match.group(1), match.group(2)
        if not (_name_hits(name) and not _is_allowed_number(number)):
            continue
        hits.append((number, f"`{name}:` 命名实参"))

    unique: list[tuple[str, str]] = []
    seen: set[tuple[str, str]] = set()
    for hit in hits:
        if hit not in seen:
            seen.add(hit)
            unique.append(hit)
    return unique


def _is_exempt(rel: str) -> bool:
    if rel == TIME_FILE:
        return True
    if "/Policies/" in rel:
        return True
    return Path(rel).name.startswith("Policies")


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []

    for path in files:
        rel = relative(root, path)
        if _is_exempt(rel):
            continue
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code_lines = strip_comments_and_strings(raw).splitlines()
        for index, code in enumerate(code_lines):
            hits = _hits(code)
            if not hits:
                continue
            raw_line = raw_lines[index] if index < len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            numbers = "、".join(number for number, _ in hits)
            labels = "；".join(label for _, label in hits)
            violations.append(
                Violation(
                    path=rel,
                    line=index + 1,
                    rule=GATE_ID,
                    message=(
                        f"超时/预算/上限类内联数字 {numbers}（{labels}）—— "
                        f"只许定义在 {TIME_FILE} 的 TimeBudget 或 Policies 文件里；"
                        f"此处请引用命名常量，确需特例就在同一行标 // gate-g01-ok"
                    ),
                )
            )
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
