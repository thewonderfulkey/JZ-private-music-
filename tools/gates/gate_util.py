"""M0 静态闸公共件（tools/gates/gate_util.py）。

口径同源：每道闸的规则写在 `<gate>.py`，考试写在 `<gate>_test.py`；
没有考试的闸不许合（见 README.md）。

本文件只做四件事：
1. 仓库根解析（默认从本文件上溯三级 = 仓库根；可用 --root 覆盖）；
2. 改动文件列表（--changed 覆盖；否则 git 基线，--base / --worktree 可调；G13 用）；
3. 违规统一格式 `path:line: [Gxx] message` 与统一 CLI（0=绿 1=红 2=无法执行）；
4. Swift 轻量扫描器：去注释 + 去字符串字面量，保留换行与列位置（G01/G03 用）。

扫描器口径（尽量小、能考试）：
- 支持 `//` 行注释、`/* */` 块注释（含 Swift 的嵌套块注释）；
- 支持 `"..."` 字符串（含 `\\` 转义与 `\\(...)` 插值）与 `\"\"\"...\"\"\"` 多行字符串；
- 注释/字符串内容替换成空格，换行保留 → 行号不漂；
- 不支持 raw string（`#"..."#`）与正则字面量的完整词法，遇到时需要人工看（README 已写明）。

为什么不用 SwiftSyntax：本目录只用标准库、单次全跑 < 10 秒；这些闸抓的是
"文本级残余风险"（§11.1 第 3 层），用轻量扫描器 + 红/绿考试足够，也更容易被下一个人改。
"""
from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Iterable, Sequence

GATE_DIR = Path(__file__).resolve().parent
DEFAULT_ROOT = GATE_DIR.parent.parent  # tools/gates/gate_util.py -> 仓库根


# ---------------------------------------------------------------------------
# 违规与扫描结果
# ---------------------------------------------------------------------------

@dataclass(frozen=True)
class Violation:
    """一处违规。path 是仓库相对路径（posix 分隔符），输出 `path:line: [Gxx] message`。"""

    path: str
    line: int
    rule: str
    message: str

    def format(self) -> str:
        return f"{self.path}:{self.line}: [{self.rule}] {self.message}"


@dataclass
class ScanResult:
    """一道闸的扫描结果：违规列表 + 一行说明（例如扫描了多少文件）。"""

    violations: list[Violation] = field(default_factory=list)
    detail: str = ""


class GateError(Exception):
    """闸无法执行（坏参数、取不到基线等）。统一 CLI 会把它打成红（exit 2）。"""


# ---------------------------------------------------------------------------
# 参数与统一 CLI
# ---------------------------------------------------------------------------

@dataclass
class Options:
    root: Path
    changed: list[str] | None  # None = 未显式给，走 git 检测（G13 用）
    base: str | None
    worktree: bool


def build_parser(gate_id: str, title: str) -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=f"[{gate_id}] {title}")
    parser.add_argument(
        "--root",
        default=None,
        help="仓库根目录（默认从 gate_util.py 上溯三级）",
    )
    parser.add_argument(
        "--changed",
        default=None,
        help="逗号分隔的改动文件（覆盖 git 检测；只有 G13 用）",
    )
    parser.add_argument(
        "--base",
        default=None,
        help="git 基线 rev（只有 G13 用；默认 merge-base HEAD origin/main，退回 HEAD~1）",
    )
    parser.add_argument(
        "--worktree",
        action="store_true",
        help="G13：把工作区已跟踪文件的改动也算进来（默认只查提交）",
    )
    return parser


def _split_changed(raw: str | None) -> list[str] | None:
    if raw is None:
        return None
    return [part.strip() for part in raw.split(",") if part.strip()]


def parse_options(gate_id: str, title: str, argv: Sequence[str] | None = None) -> Options:
    args = build_parser(gate_id, title).parse_args(argv)
    root = Path(args.root).resolve() if args.root else DEFAULT_ROOT
    if not root.is_dir():
        raise GateError(f"仓库根不存在：{root}")
    return Options(
        root=root,
        changed=_split_changed(args.changed),
        base=args.base,
        worktree=args.worktree,
    )


def _force_utf8_stdout() -> None:
    """Windows 控制台默认 cp936 打不出 ✅/❌；统一改成 UTF-8，读不出就放弃（不影响判定）。"""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def main_gate(gate_id: str, title: str, scan: Callable[[Path, Options], ScanResult],
              argv: Sequence[str] | None = None) -> int:
    """统一 CLI：0 = 绿，1 = 红，2 = 闸无法执行。"""
    _force_utf8_stdout()
    try:
        opts = parse_options(gate_id, title, argv)
    except GateError as exc:
        print(f"❌ [{gate_id}] {title} 无法执行：{exc}")
        return 2

    try:
        result = scan(opts.root, opts)
    except GateError as exc:
        print(f"❌ [{gate_id}] {title} 无法执行：{exc}")
        return 2

    suffix = f"（{result.detail}）" if result.detail else ""
    if result.violations:
        print(f"❌ [{gate_id}] {title} 未通过：{len(result.violations)} 处{suffix}")
        for violation in result.violations:
            print("   " + violation.format())
        return 1

    print(f"✅ [{gate_id}] {title} 通过{suffix}")
    return 0


# ---------------------------------------------------------------------------
# 文件与路径
# ---------------------------------------------------------------------------

def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def relative(root: Path, path: Path) -> str:
    """仓库相对路径，统一 posix 分隔符（Windows 上输出 `ios-v3/App/x.swift`）。"""
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def iter_swift_files(root: Path, dir_globs: Iterable[str]) -> list[Path]:
    """按目录 glob 递归收集 .swift（目录不存在时返回空，不报错 —— M0 前 ios-v3 可能还没建）。"""
    files: list[Path] = []
    seen: set[Path] = set()
    for pattern in dir_globs:
        for base in sorted(root.glob(pattern)):
            if not base.is_dir():
                continue
            for path in sorted(base.rglob("*.swift")):
                if path.is_file() and path not in seen:
                    seen.add(path)
                    files.append(path)
    return files


# ---------------------------------------------------------------------------
# Swift 轻量扫描器：去注释 + 去字符串
# ---------------------------------------------------------------------------

def strip_comments_and_strings(text: str) -> str:
    """注释与字符串字面量全部换成空格，换行保留 → 行号与行内其他代码位置不漂。"""
    out = list(text)
    n = len(text)
    # 栈顶状态：code / comment(depth) / string / multiline / interp(depth)
    stack: list[list] = [["code", 0]]
    i = 0

    def blank(j: int) -> None:
        if 0 <= j < n and text[j] != "\n":
            out[j] = " "

    while i < n:
        state = stack[-1][0]
        ch = text[i]

        if state == "code":
            if ch == "/" and i + 1 < n and text[i + 1] == "/":
                j = i
                while j < n and text[j] != "\n":
                    out[j] = " "
                    j += 1
                i = j
                continue
            if ch == "/" and i + 1 < n and text[i + 1] == "*":
                out[i] = " "
                out[i + 1] = " "
                stack.append(["comment", 1])
                i += 2
                continue
            if ch == '"':
                if i + 2 < n and text[i:i + 3] == '"""':
                    out[i] = out[i + 1] = out[i + 2] = " "
                    stack.append(["multiline", 0])
                    i += 3
                    continue
                out[i] = " "
                stack.append(["string", 0])
                i += 1
                continue
            i += 1
            continue

        if state == "comment":
            if ch == "/" and i + 1 < n and text[i + 1] == "*":
                out[i] = out[i + 1] = " "
                stack[-1][1] += 1
                i += 2
                continue
            if ch == "*" and i + 1 < n and text[i + 1] == "/":
                out[i] = out[i + 1] = " "
                stack[-1][1] -= 1
                i += 2
                if stack[-1][1] == 0:
                    stack.pop()
                continue
            if ch != "\n":
                out[i] = " "
            i += 1
            continue

        if state == "string":
            if ch == "\\" and i + 1 < n:
                if text[i + 1] != "\n":
                    out[i] = out[i + 1] = " "
                    if text[i + 1] == "(":
                        stack.append(["interp", 1])
                else:
                    out[i] = " "
                i += 2
                continue
            if ch == '"':
                out[i] = " "
                stack.pop()
                i += 1
                continue
            if ch == "\n":
                # 未闭合的单行字符串：别吞掉后面所有行
                stack.pop()
                i += 1
                continue
            out[i] = " "
            i += 1
            continue

        if state == "multiline":
            if ch == "\\" and i + 1 < n:
                if text[i + 1] != "\n":
                    out[i + 1] = " "
                out[i] = " "
                i += 2
                continue
            if text.startswith('"""', i):
                out[i] = out[i + 1] = out[i + 2] = " "
                stack.pop()
                i += 3
                continue
            if ch != "\n":
                out[i] = " "
            i += 1
            continue

        if state == "interp":
            if ch == "(":
                stack[-1][1] += 1
                out[i] = " "
                i += 1
                continue
            if ch == ")":
                stack[-1][1] -= 1
                out[i] = " "
                i += 1
                if stack[-1][1] == 0:
                    stack.pop()
                continue
            if ch == '"':
                if i + 2 < n and text[i:i + 3] == '"""':
                    out[i] = out[i + 1] = out[i + 2] = " "
                    stack.append(["multiline", 0])
                    i += 3
                    continue
                out[i] = " "
                stack.append(["string", 0])
                i += 1
                continue
            if ch == "/" and i + 1 < n and text[i + 1] == "/":
                out[i] = out[i + 1] = " "
                i += 2
                continue
            if ch != "\n":
                out[i] = " "
            i += 1
            continue

        raise AssertionError(f"scanner 状态坏了：{state}")

    return "".join(out)


def strip_comments_only(text: str) -> str:
    """只把注释替换成空格（保留字符串字面量原样与换行）→ 供需要读参数/字符串的规则使用。

    口径与 `strip_comments_and_strings` 一致：支持 `//`、`/* */`（含嵌套）、`"..."`（含 `\\` 转义）、
    `\"\"\"...\"\"\"` 多行字符串；不支持 raw string（`#"..."#`）与正则字面量的完整词法。
    """
    out = list(text)
    n = len(text)
    state = "code"  # code / comment / string / multiline
    depth = 0
    i = 0
    while i < n:
        ch = text[i]
        if state == "code":
            if ch == "/" and i + 1 < n and text[i + 1] == "/":
                j = i
                while j < n and text[j] != "\n":
                    out[j] = " "
                    j += 1
                i = j
                continue
            if ch == "/" and i + 1 < n and text[i + 1] == "*":
                out[i] = out[i + 1] = " "
                state, depth = "comment", 1
                i += 2
                continue
            if ch == '"':
                if i + 2 < n and text[i:i + 3] == '"""':
                    state = "multiline"
                    i += 3
                    continue
                state = "string"
                i += 1
                continue
            i += 1
            continue
        if state == "comment":
            if ch == "/" and i + 1 < n and text[i + 1] == "*":
                out[i] = out[i + 1] = " "
                depth += 1
                i += 2
                continue
            if ch == "*" and i + 1 < n and text[i + 1] == "/":
                out[i] = out[i + 1] = " "
                depth -= 1
                i += 2
                if depth == 0:
                    state = "code"
                continue
            if ch != "\n":
                out[i] = " "
            i += 1
            continue
        if state == "string":
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == '"':
                state = "code"
                i += 1
                continue
            if ch == "\n":
                # 未闭合的单行字符串：别吞掉后面所有行（同 strip_comments_and_strings 口径）
                state = "code"
                i += 1
                continue
            i += 1
            continue
        # state == "multiline"
        if ch == "\\" and i + 1 < n:
            i += 2
            continue
        if text.startswith('"""', i):
            state = "code"
            i += 3
            continue
        i += 1
    return "".join(out)


def comment_tails(raw: str) -> list[str]:
    """逐行提取真正的 `//` 注释尾巴（字符串、多行字符串与块注释里的同形文本都不算）。

    供 G22/G23 的「同行逃逸标记」判定共用：比逐行找 `//` 多看一层跨行状态
    （`\"\"\"...\"\"\"` 多行字符串与 `/* ... */` 块注释里的 `// gate-xx-ok 理由` 不算注释逃逸）。
    """
    tails = [""] * len(raw.splitlines())
    length = len(raw)
    index = 0
    line = 1
    state = "code"  # code / block / string / multiline
    depth = 0
    while index < length:
        char = raw[index]
        if state == "code":
            if char == "/" and index + 1 < length and raw[index + 1] == "/":
                end = raw.find("\n", index)
                end = length if end < 0 else end
                if 1 <= line <= len(tails):
                    tails[line - 1] = raw[index:end]
                index = end
                continue
            if char == "/" and index + 1 < length and raw[index + 1] == "*":
                state, depth = "block", 1
                index += 2
                continue
            if char == '"':
                if raw.startswith('"""', index):
                    state = "multiline"
                    index += 3
                    continue
                state = "string"
                index += 1
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        if state == "block":
            if char == "/" and index + 1 < length and raw[index + 1] == "*":
                depth += 1
                index += 2
                continue
            if char == "*" and index + 1 < length and raw[index + 1] == "/":
                depth -= 1
                index += 2
                if depth == 0:
                    state = "code"
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        if state == "multiline":
            if char == "\\" and index + 1 < length:
                if raw[index + 1] == "\n":
                    line += 1
                index += 2
                continue
            if raw.startswith('"""', index):
                state = "code"
                index += 3
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        # state == "string"
        if char == "\\" and index + 1 < length:
            if raw[index + 1] == "\n":
                line += 1
            index += 2
            continue
        if char == '"':
            state = "code"
            index += 1
            continue
        if char == "\n":
            # 未闭合的单行字符串：别吞掉后面所有行（同 strip_comments_and_strings 口径）
            state = "code"
            line += 1
            index += 1
            continue
        index += 1
    return tails


def string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G17/G18/G20/G21/G22：只看字符串字面量本身；raw string（`#"..."#`）与
    `\\(...)` 插值里的表达式不细分（R5 的 token 出现在插值文本里时仍按字符串内容判）。
    """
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


def line_of(text: str, index: int) -> int:
    """index 处的 1-based 行号。"""
    if index <= 0:
        return 1
    return text.count("\n", 0, index) + 1
