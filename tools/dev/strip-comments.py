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
    python tools/dev/strip-comments.py --check      # 判据用：有可删注释就退出 1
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


def scan_comments(text: str) -> list[tuple[int, str, str]]:
    """逐行找注释，返回 [(行号, 代码部分, 注释部分)]；三引号块整体跳过。"""
    hits: list[tuple[int, str, str]] = []
    in_multiline = False
    for ln, line in enumerate(text.split("\n"), 1):
        # 多行字符串块：一行里出现奇数个 """ 就切换
        triple = line.count('"""')
        if triple % 2 == 1:
            in_multiline = not in_multiline
            continue
        if in_multiline:
            continue
        idx = find_comment(line)
        if idx < 0:
            continue
        hits.append((ln, line[:idx].rstrip(), line[idx:]))
    return hits


def is_allowed(comment: str) -> bool:
    """只有闸的逃逸口和工具指令能留在代码里。"""
    return (any(comment.startswith(p) for p in KEEP_PREFIXES)
            or any(s in comment for s in KEEP_SUBSTRINGS))


def strip_swift(text: str) -> tuple[str, int, int]:
    lines = text.split("\n")
    hits = {ln: (code, comment) for ln, code, comment in scan_comments(text)}
    out: list[str] = []
    removed = 0
    kept = 0
    for ln, line in enumerate(lines, 1):
        hit = hits.get(ln)
        if hit is None:
            out.append(line)
            continue
        code, comment = hit
        if is_allowed(comment):
            out.append(line)
            kept += 1
            continue
        removed += 1
        # 整行注释 → 变成空行（保留行号，二进制才能一致）；行尾注释 → 只留代码
        out.append(code)
    return "\n".join(out), removed, kept


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--only", default=None)
    ap.add_argument("--files", type=int, default=0)
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()
    if not args.dry_run and not args.write and not args.check:
        print("要 --dry-run / --write / --check")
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

    if args.check:
        bad: list[str] = []
        for p in files:
            text = p.read_bytes().decode("utf-8").replace("\r\n", "\n")
            for ln, _code, comment in scan_comments(text):
                if is_allowed(comment):
                    continue
                bad.append(f"{p.relative_to(ROOT).as_posix()}:{ln}  {comment.strip()}")
        if bad:
            print(f"❌ 有 {len(bad)} 处可删注释（只许留闸的逃逸口和工具指令）：")
            for item in bad[:40]:
                print("   · " + item)
            if len(bad) > 40:
                print(f"   …还有 {len(bad) - 40} 处")
            return 1
        print(f"✅ 注释只剩闸标记（扫描 {len(files)} 个文件）")
        return 0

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
