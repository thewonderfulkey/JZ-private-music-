#!/usr/bin/env python3
"""G16 队列入口（FR-PLAY-003 / D4；架构 §5.5 / §11.4）。

抓什么：绕过唯一工厂造队列、或提供"只播一首"的入口 —— "点一行只播一首"三次复发的根因。
为什么编译器管不了：`PlayQueue` 的 init 已经是 fileprivate，但有人把它改成 public、
或另写一个 `playSingle(song:)`、或给 Feature 一个只收一首歌的 `play(song:)`，编译器都不拦。

可执行口径：
  ① `PlayQueue(` 出现在 `JZCore/Playback.swift` 之外（唯一构造点）；
  ② 出现 `playSingle` / `playOnly` / `playSolo` / `playOne` 标识符；
  ③ 定义一个只收单首歌的公开入口：`func play(_ song: DisplayedTrack)` / `func play(song: Track)` 之类。
白名单：`JZCore/Playback.swift`（`PlayQueue` 的 fileprivate init 与 `QueueFactory` 都在这里）。
逃逸：违规同一行写 `// gate-g16-ok`（必须同一行）。

用法：python tools/gates/g16_queue_entry.py --root <repo>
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

GATE_ID = "G16"
TITLE = "队列入口"
ESCAPE = re.compile(r"//\s*gate-g16-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

WHITELIST = ("ios-v3/Packages/JZCoreKit/Sources/JZCore/Playback.swift",)

_PLAYQUEUE_CTOR = re.compile(r"\bPlayQueue\s*\(")
_SINGLE_HELPER = re.compile(r"\b(playSingle|playOnly|playSolo|playOne)\b")
_SINGLE_ENTRY = re.compile(
    r"\bfunc\s+play\s*\(\s*(?:_\s+)?[A-Za-z_][A-Za-z0-9_]*\s*:\s*"
    r"(?:DisplayedTrack|Track|Song|RenderableTrack)\b")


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
        rel = relative(root, path)
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)
        if rel not in WHITELIST:
            for match in _PLAYQUEUE_CTOR.finditer(code):
                _report(violations, raw_lines, rel, code, match.start(),
                        "在唯一工厂之外构造 `PlayQueue(` —— 队列只能由 "
                        "QueueFactory.make(visible:tapped:origin:) 造出来（D4）")
        for match in _SINGLE_HELPER.finditer(code):
            _report(violations, raw_lines, rel, code, match.start(),
                    f"出现 `{match.group(1)}` —— 「只播一首」在类型上没有出口，"
                    "点行必须传整列（FR-PLAY-003）")
        for match in _SINGLE_ENTRY.finditer(code):
            _report(violations, raw_lines, rel, code, match.start(),
                    "定义只收单首歌的播放入口 —— 起播入口只收整列"
                    "（QueueStarting.play(from:tapped:origin:)）")
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
