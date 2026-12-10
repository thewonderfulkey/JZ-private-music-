#!/usr/bin/env python3
"""剥注释（逐行处理，不跨行泄漏状态）。

第一版用跨行状态机，被注释里的引号带崩了（`PlaylistImport.swift:625` 的 "http://" 被吃）。
这一版改成：
  · 每行独立扫描，引号只在行内配平；
  · 只有多行字符串（三个双引号）用块标志跟踪（它本来就能跨行）；
  · 不在字符串里的 `//` 才是注释。

保留（约占 0.1%）：
  · 闸的逃逸口：queue-fallback-ok / queue-first-then-append-ok / search-pool-ok / timeout-dup-ok
  · 工具指令：// swiftlint: / // swift-format

用法：
    python tools/dev/strip-comments.py --dry-run
    python tools/dev/strip-comments.py --write
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TARGETS = [ROOT / "ios/JZMusicHelper", ROOT / "ios/SelfTest", ROOT / "ios/JZWidgets"]

KEEP_PREFIXES = ("// swiftlint:", "// swift-format")
KEEP_SUBSTRINGS = (
    "queue-fallback-ok",
    "queue-first-then-append-ok",
    "search-pool-ok",
    "timeout-dup-ok",
)


def find_comment(line: str) -> int:
    """返回行内第一个'注释 //'的位置；-1 表示这行没有注释。引号内不算。"""
    in_str = False
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if in_str:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            i += 1
            continue
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            return i
        i += 1
    return -1


def strip_swift(text: str) -> tuple[str, int, int]:
    out: list[str] = []
    removed = 0
    kept = 0
    in_multiline = False

    for line in text.split("\n"):
        # 多行字符串块：一行里出现奇数个 """ 就切换
        triple = line.count('"""')
        if triple % 2 == 1:
            in_multiline = not in_multiline
            out.append(line)
            continue
        if in_multiline:
            out.append(line)
            continue

        idx = find_comment(line)
        if idx < 0:
            out.append(line)
            continue

        comment = line[idx:]
        if any(comment.startswith(p) for p in KEEP_PREFIXES) or any(s in comment for s in KEEP_SUBSTRINGS):
            out.append(line)
            kept += 1
            continue

        before = line[:idx].rstrip()
        if before == "":
            # 整行注释 → 变成空行（保留行号，二进制才能一致）
            removed += 1
            out.append("")
        else:
            # 行尾注释 → 去掉注释保留代码
            removed += 1
            out.append(before)

    return "\n".join(out), removed, kept


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--only", default=None)
    ap.add_argument("--files", type=int, default=0)
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()
    if not args.dry_run and not args.write:
        print("要 --dry-run 或 --write")
        return 2

    files: list[Path] = []
    for t in TARGETS:
        if not t.exists():
            continue
        for p in sorted(t.rglob("*.swift")):
            rel = p.relative_to(ROOT).as_posix()
            if args.only and f"/{args.only}/" not in rel:
                continue
            files.append(p)
    if args.files:
        files = files[: args.files]

    total_removed = total_kept = changed = 0
    if args.verbose:
        print(f"{'文件':52s} {'删':>5s} {'留':>4s}")
        print("-" * 66)
    for p in files:
        raw = p.read_bytes()
        crlf = b"\r\n" in raw
        text = raw.decode("utf-8")
        if crlf:
            text = text.replace("\r\n", "\n")
        new, removed, kept = strip_swift(text)
        total_removed += removed
        total_kept += kept
        if removed:
            changed += 1
        if args.verbose and len(files) <= 40:
            print(f"{p.relative_to(ROOT).as_posix():52s} {removed:5d} {kept:4d}")
        if args.write and new != text:
            p.write_bytes((new.replace("\n", "\r\n") if crlf else new).encode("utf-8"))

    if args.verbose:
        print("-" * 66)
    print(f"文件 {len(files)} 个，动过 {changed} 个；删注释 {total_removed} 处，保留 {total_kept} 处")
    if args.dry_run:
        print("（dry-run，没写文件）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
