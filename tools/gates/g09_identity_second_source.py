#!/usr/bin/env python3
"""G09 第二套身份（NFR-ARCH-001/002；架构 §5.2 / §11.4）。

抓什么：在 `JZCore/Identity.swift` 之外另写归一化/身份判定/版本类 —— 旧版 5 套口径的根因。
可执行口径：
  ① 定义身份函数名：normTitle / identityKey / normalizedKey / titleKey / titleSimilarity /
     sameRecording / isSameRecording / classifyVersion / singerTokens；
  ② 定义含 VersionClass 或 IdentityVerdict 的类型；
  ③ 同一行出现 `lowercased()` + `.contains(` + title/name/song/track（用包含判同曲的典型写法）；
  ④ 定义名字含 Similarity / Normalized 的函数。
白名单（只减不增）：JZCore/Identity.swift、JZCore/TextFold.swift、JZCore/Policies/IdentityPolicies.swift。
逃逸：违规同一行写 `// gate-g09-ok`（必须同一行）。

用法：python tools/gates/g09_identity_second_source.py --root <repo>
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

GATE_ID = "G09"
TITLE = "第二套身份"
ESCAPE = re.compile(r"//\s*gate-g09-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources",)

WHITELIST = (
    "ios-v3/Packages/JZCoreKit/Sources/JZCore/Identity.swift",
    "ios-v3/Packages/JZCoreKit/Sources/JZCore/TextFold.swift",
    "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/IdentityPolicies.swift",
)

_IDENTITY_FUNC = re.compile(
    r"\bfunc\s+(normTitle|identityKey|normalizedKey|titleKey|titleSimilarity|"
    r"sameRecording|isSameRecording|classifyVersion|singerTokens)\b")
_DERIVED_FUNC = re.compile(r"\bfunc\s+[A-Za-z_][A-Za-z0-9_]*(?:Similarity|Normalized)\b")
_SECOND_TYPE = re.compile(r"\b(?:enum|struct|class)\s+([A-Za-z_][A-Za-z0-9_]*)")
_LOWER_CONTAINS = re.compile(r"lowercased\s*\(\s*\)[^\n]*\.contains\s*\(")
_IDENTITY_WORDS = re.compile(r"\b(?:title|name|song|track)\b", re.IGNORECASE)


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
        if rel in WHITELIST:
            continue
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        for match in _IDENTITY_FUNC.finditer(code):
            _report(violations, raw_lines, rel, code, match.start(),
                    f"在身份白名单之外定义 `{match.group(1)}` —— 身份原语只许在 "
                    "JZCore/Identity.swift 有一份（NFR-ARCH-001）")

        for match in _SECOND_TYPE.finditer(code):
            name = match.group(1)
            if "VersionClass" not in name and "IdentityVerdict" not in name:
                continue
            _report(violations, raw_lines, rel, code, match.start(),
                    f"在身份白名单之外定义 `{name}` —— 版本类/身份判定只许一份")

        for match in _DERIVED_FUNC.finditer(code):
            _report(violations, raw_lines, rel, code, match.start(),
                    f"在身份白名单之外定义相似度/归一化函数 `{match.group(0)}`")

        for number, line_text in enumerate(code.splitlines(), start=1):
            if _LOWER_CONTAINS.search(line_text) and _IDENTITY_WORDS.search(line_text):
                raw_line = raw_lines[number - 1] if number - 1 < len(raw_lines) else ""
                if ESCAPE.search(raw_line):
                    continue
                violations.append(Violation(
                    path=rel, line=number, rule=GATE_ID,
                    message="`lowercased()` + `.contains(` 判同一首歌 —— 用 IdentityEngine.verdict"
                            "（NFR-ARCH-002）"))

    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
