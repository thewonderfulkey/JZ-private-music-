#!/usr/bin/env python3
"""G13 文档追溯（NFR-ARCH-010；架构 §11.4 / §11.6）。

抓什么：改了业务源码，但同一次变更没改需求文档、也没有登记豁免。
为什么编译器管不了："代码改了文档没改"是跨文件、跨目录的语义关系（§11.4）。

可执行口径：
  业务源码 = `ios-v3/Packages/*/Sources/**/*.swift` 与 `ios-v3/App/**/*.swift`；
  排除 `Package.swift`、`**/Tests/**`、`**/Resources/**`，
  以及 M0 基建默认豁免的 `ios-v3/App/JZMusicApp.swift` / `AppDelegate.swift` / `AppContainer.swift`。
  判定：变更清单里只要有业务源码，就必须同时有 `docs/requirements/**` 的变更，
        或该业务文件被 `docs/requirements/TRACE-EXEMPT.txt` 的某一行 glob 命中；
        否则每一处未覆盖的业务文件报一条红。

  防"闸自己开洞"：`TRACE-EXEMPT.txt` 自身的改动**不算**"改了需求文档"，
  且本次变更里新加的豁免行不能放行同一笔业务改动 —— 只认基线（git）里已有、
  现在还在的豁免行；取不到基线（临时目录/无 git）时按空豁免处理（保守，不授权）。

变更清单怎么来：
  - `--changed a,b,c`：显式覆盖（逗号分隔，相对仓库根）；
  - 否则 git：基线 = `--base <rev>`，缺省取 `git merge-base HEAD origin/main`，
    取不到退回 `HEAD~1`；比较 `git diff --name-only <base>...HEAD`（只看提交，CI 语义）；
  - `--worktree`：把工作区已跟踪文件的改动也算进来（本地预检用；未 git add 的新文件不算）。

TRACE-EXEMPT.txt 格式：每行 `glob  理由`，`#` 开头的整行是注释；只写 glob 不写理由 = 红
（无理由的豁免三个月后没人敢删，也没有人知道它为什么在）。

用法：python tools/gates/g13_doc_trace.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import fnmatch
import subprocess
import sys
from pathlib import Path

from gate_util import GateError, ScanResult, Violation, main_gate, read_text

GATE_ID = "G13"
TITLE = "文档追溯"

BUSINESS_APP_PREFIX = "ios-v3/App/"
# M0 骨架期的入口/组合根：动它们不算"行为改动"，默认豁免（见任务口径）
APP_INFRA_DEFAULT = {
    "ios-v3/App/JZMusicApp.swift",
    "ios-v3/App/AppDelegate.swift",
    "ios-v3/App/AppContainer.swift",
}
TRACE_EXEMPT = "docs/requirements/TRACE-EXEMPT.txt"
REQUIREMENTS_PREFIX = "docs/requirements/"


# ---------------------------------------------------------------------------
# 变更清单
# ---------------------------------------------------------------------------

def _git(root: Path, *args: str) -> str | None:
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "-c", "core.quotepath=false", *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise GateError(f"git 不可用：{exc}") from exc
    if proc.returncode != 0:
        return None
    return proc.stdout.strip()


def _default_base(root: Path) -> str | None:
    """默认基线：merge-base HEAD origin/main；取不到退回 HEAD~1。"""
    for args in (("merge-base", "HEAD", "origin/main"), ("rev-parse", "HEAD~1")):
        out = _git(root, *args)
        if out:
            return out.splitlines()[0].strip()
    return None


def _normalize(raw: str, root: Path) -> str:
    rel = raw.strip().replace("\\", "/")
    if not rel:
        return ""
    while rel.startswith("./"):
        rel = rel[2:]
    path = Path(rel)
    if path.is_absolute():
        try:
            rel = path.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            return rel
    return rel


def gather_changes(opts) -> tuple[list[tuple[str, str]], str]:
    """返回 [(git status 字母或 R100, 文件路径)]。

    纯重命名（`R100`）单独标出来：移动文件/包拆分不改变行为，不该逼人改需求文档；
    名字变了还改了内容的（`R<100`）按"改动"处理，照样要追溯。

    - `--changed a,b,c`：全部按 `M` 处理（显式清单没有 rename 概念）；
    - 否则 git：`git diff --name-status -M`（`--worktree` 时比较工作区）。
    """
    if opts.changed is not None:
        entries = [("M", path) for path in (_normalize(x, opts.root) for x in opts.changed) if path]
        return entries, "命令行 --changed"

    base = opts.base or _default_base(opts.root)
    if not base:
        raise GateError("取不到 git 基线（--base / merge-base HEAD origin/main / HEAD~1 都失败）")

    revision = base if opts.worktree else f"{base}...HEAD"
    out = _git(opts.root, "diff", "--name-status", "-M", revision)
    if out is None:
        raise GateError(f"git diff 失败（基线 {base}）")
    entries: list[tuple[str, str]] = []
    for raw in out.splitlines():
        fields = raw.split("\t")
        if len(fields) < 2:
            continue
        status = fields[0]
        if status.startswith("R") and len(fields) >= 3:
            entries.append((f"R{status[1:]}", _normalize(fields[2], opts.root)))
            continue
        entries.append((status[:1], _normalize(fields[1], opts.root)))
    note = f"git 基线 {base[:12]}" + ("（含工作区）" if opts.worktree else "")
    return entries, note


# ---------------------------------------------------------------------------
# 业务源码 / 豁免
# ---------------------------------------------------------------------------

def is_business_source(rel: str) -> bool:
    """业务源码的唯一定义：iOS 重写目录里的产品 Swift（不含测试、资源、工程清单）。"""
    if not rel.endswith(".swift"):
        return False
    if "/Tests/" in rel or "/Resources/" in rel:
        return False
    if rel.rsplit("/", 1)[-1] == "Package.swift":
        return False
    if rel in APP_INFRA_DEFAULT:
        return False
    if rel.startswith(BUSINESS_APP_PREFIX):
        return True
    parts = rel.split("/")
    # ios-v3 / Packages / <包名> / Sources / <target> / ...
    return (
        len(parts) >= 5
        and parts[0] == "ios-v3"
        and parts[1] == "Packages"
        and parts[3] == "Sources"
    )


def _parse_exemptions(text: str) -> tuple[list[tuple[str, str]], list[int]]:
    """解析豁免文件：返回 (glob, 理由) 列表 + 缺理由的行号（行号用于报红）。"""
    patterns: list[tuple[str, str]] = []
    bad_lines: list[int] = []
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split(None, 1)
        if len(fields) < 2 or not fields[1].strip():
            bad_lines.append(lineno)
            continue
        patterns.append((fields[0].replace("\\", "/"), fields[1].strip()))
    return patterns, bad_lines


def load_exemptions(root: Path) -> tuple[list[tuple[str, str]], list[Violation]]:
    path = root / TRACE_EXEMPT
    if not path.exists():
        return [], []
    patterns, bad_lines = _parse_exemptions(read_text(path))
    violations = [
        Violation(
            path=TRACE_EXEMPT,
            line=lineno,
            rule=GATE_ID,
            message=(
                "豁免行缺少理由（格式 `glob  理由`）—— 只写 glob 的豁免不许合；"
                "没有理由，下一个人不敢删也不知道它为什么在"
            ),
        )
        for lineno in bad_lines
    ]
    return patterns, violations


def _requirements_changed(changed: list[str]) -> bool:
    """「已改需求文档」只认 docs/requirements/ 下除 TRACE-EXEMPT.txt 以外的文件。

    TRACE-EXEMPT.txt 自身是闸的配置：如果它的改动也算"改了需求文档"，
    那每次为了让闸变绿加一行豁免，就能顺手夹带业务代码改动 —— 闸自己开了洞。
    """
    return any(
        path.startswith(REQUIREMENTS_PREFIX) and path != TRACE_EXEMPT
        for path in changed
    )


def _usable_exemptions(
    root: Path,
    opts,
    changed: list[str],
    current: list[tuple[str, str]],
) -> set[str]:
    """本次变更可用的豁免 glob（只认"原有豁免行"）。

    - TRACE-EXEMPT.txt 不在本次变更里 → 它没被改，当前内容就是基线内容，全部可用；
    - 它在变更里 → 只认基线（git show <base>:<file>）与当前内容都存在的 glob：
      新加的豁免行不能放行同一笔业务改动（否则加一行就绕过去了）；
      基线取不到（临时目录 / 没有 git / 文件在基线不存在）→ 保守按空豁免处理，不给授权。
    """
    current_globs = {pattern for pattern, _reason in current}
    if TRACE_EXEMPT not in changed:
        return current_globs
    try:
        base = opts.base or _default_base(root)
        if base:
            base_text = _git(root, "show", f"{base}:{TRACE_EXEMPT}")
            if base_text is not None:
                base_patterns, _bad = _parse_exemptions(base_text)
                return current_globs & {pattern for pattern, _reason in base_patterns}
    except GateError:
        pass
    return set()


def _glob_match(pattern: str, path: str) -> bool:
    """仓库内路径 glob：`*`/`?`/`[...]` 不跨 `/`，`**` 跨目录（gitignore 口径）。

    用 fnmatch 直接匹配会把 `JZCore/*.swift` 也匹配到 `JZCore/Sub/Foo.swift`（fnmatch 的
    `*` 会吃掉 `/`），豁免会比登记人以为的更宽 —— 闸自己就漏了。这里按路径段匹配。
    """
    return _match_segments(pattern.split("/"), path.split("/"))


def _match_segments(patterns: list[str], segments: list[str]) -> bool:
    if not patterns:
        return not segments
    head = patterns[0]
    if head == "**":
        return _match_segments(patterns[1:], segments) or (
            bool(segments) and _match_segments(patterns, segments[1:])
        )
    if not segments:
        return False
    if not fnmatch.fnmatchcase(segments[0], head):
        return False
    return _match_segments(patterns[1:], segments[1:])


def _match_exemption(rel: str, patterns: set[str]) -> bool:
    return any(_glob_match(pattern, rel) for pattern in patterns)


# ---------------------------------------------------------------------------
# 扫描
# ---------------------------------------------------------------------------

def scan(root: Path, opts) -> ScanResult:
    try:
        entries, note = gather_changes(opts)
    except GateError as exc:
        return ScanResult(
            [
                Violation(
                    path="<git>",
                    line=0,
                    rule=GATE_ID,
                    message=f"{exc}；可用 --changed 显式传入改动文件清单",
                )
            ],
            "git 检测失败",
        )

    patterns, violations = load_exemptions(root)
    changed = [path for _status, path in entries]
    moved = [path for status, path in entries if status == "R100"]
    business = list(dict.fromkeys(
        path for status, path in entries
        if status != "R100" and is_business_source(path)
    ))

    if not business:
        move_note = f"，纯重命名/移动 {len(moved)} 个（不算行为改动）" if moved else ""
        return ScanResult(
            violations,
            f"{note}，改动 {len(changed)} 个文件，业务源码 0 个{move_note}",
        )

    if _requirements_changed(changed):
        return ScanResult(
            violations,
            f"{note}，业务源码 {len(business)} 个，已带 docs/requirements 变更",
        )

    usable = _usable_exemptions(root, opts, changed, patterns)
    uncovered: list[str] = []
    for rel in business:
        if _match_exemption(rel, usable):
            continue
        uncovered.append(rel)

    exempt_note = ""
    if TRACE_EXEMPT in changed:
        exempt_note = (
            "（注意：TRACE-EXEMPT.txt 自身的改动不算改了需求文档，"
            "本次新加的豁免行不能放行同一笔业务改动；只认基线里已有、现在还在的豁免行）"
        )
    for rel in uncovered:
        violations.append(
            Violation(
                path=rel,
                line=1,
                rule=GATE_ID,
                message=(
                    "业务源码有改动，但同一次变更没有改 docs/requirements/**（不含 "
                    "TRACE-EXEMPT.txt），也没有被「原有豁免行」命中 —— "
                    "补需求条目（行为改动），或先单独提交豁免登记再改代码（纯基建改动）"
                    + exempt_note
                ),
            )
        )

    move_note = f"，纯重命名/移动 {len(moved)} 个（不算行为改动）" if moved else ""
    detail = (
        f"{note}，业务源码 {len(business)} 个，"
        f"豁免 {len(business) - len(uncovered)} 个，未追溯 {len(uncovered)} 个{move_note}"
    )
    return ScanResult(violations, detail)


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
