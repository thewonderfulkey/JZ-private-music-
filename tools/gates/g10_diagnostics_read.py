#!/usr/bin/env python3
"""G10 诊断进判断（NFR-ARCH-005；架构 §5.14 / §11.4）。

抓什么：`Diagnostics` 的读 API 出现在白名单（诊断实现文件）之外的模块。
为什么编译器管不了：读诊断和写诊断都是同类型上的合法方法调用，编译器和类型系统不会问
"这个读值有没有进 if"。旧版「下载列表有时 80 行、有时 8 行」就是诊断读数决定了行为 ——
所以诊断必须是**只写端口**（`DiagnosticsPort` 只有 `record`），读 API 只给诊断页/探针。

可执行口径（去注释、去字符串后判；注释和字符串里的写法不算）：
  读 API 名字表 = `recent` / `recentEntries` / `export` / `read` / `entries`
  （新增读 API 时把名字加进 READ_NAMES；唯一指向诊断缓冲的名字加进 UNIQUE_READ_NAMES）。
  ① `.recent(` 与 `.recentEntries(`：本仓库这两个名字唯一指向诊断缓冲，**任何接收者都判红**
     （含 `DiagnosticsLive().recent(`、`reader.recentEntries(`、`source.recentEntries(`）；
  ② `.export(` / `.read(` / `.entries(`：接收者链里出现 `diagnostic` / `diag` / `export`
     才判红（`diagnostics.read(`、`container.diagnostics.export(`、`exporter.export(`），
     避免把 `fileStore.read(at:)` 这类正常读取误判；
  ③ 白名单文件 `DiagnosticsLive.swift` 整文件跳过（唯一的合法实现处）。

允许清单只有一处：`ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DiagnosticsLive.swift`。
**新增合法读点 = 在文件里写逃逸标记并说明用途**，不许往路径白名单里无限加文件：
M1 会出现 Diagnostics 导出页，它读 `recent` / `export` 时同样会红，必须在读取那一行标
`// diagnostics-read-ok` 并写清"给哪个页面/探针用、为什么不会进业务分支"。
M5-S4 新增的 `recentEntries`（`DiagnosticsReading.recentEntries(limit:)`，给播放诊断页/关于页
展示）走同一口径：`JZFeatures/Settings/PlaybackDiagnosticsModel.swift` 的读取行同行标
`// diagnostics-read-ok` 并写用途（只展示，不进任何业务分支）。

逃逸标记：`// diagnostics-read-ok`，必须与读取调用同一行。

扫描范围：`ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`
（Tests 不在范围：测试要断言诊断缓冲，标记得了）。

用法：python tools/gates/g10_diagnostics_read.py --root <repo>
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

GATE_ID = "G10"
TITLE = "诊断进判断"
ESCAPE = re.compile(r"//\s*diagnostics-read-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

WHITELIST = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DiagnosticsLive.swift"

# 读 API 名字表：新增读 API 时把名字加进来（与 README「新增合法读点」一节同源）
READ_NAMES = ("entries", "export", "read", "recent", "recentEntries")

# 唯一指向诊断缓冲的名字：任何接收者都判红（也覆盖 Foo().recent( 这类接收者）。
# M5-S4 新增 recentEntries（DiagnosticsReading.recentEntries(limit:)），与 recent 同口径。
UNIQUE_READ_NAMES = ("recent", "recentEntries")

# 带接收者的读调用：container.diagnostics.recent( / exporter.export(
SCOPED_CALL = re.compile(
    r"(?P<recv>[A-Za-z_][A-Za-z0-9_.]*)\s*\.\s*(?P<name>" + "|".join(READ_NAMES) + r")\s*\("
)
# 本仓库唯一指向诊断缓冲的名字：任何 .recent( / .recentEntries( 都算
UNIQUE_CALL = re.compile(
    r"\.\s*(?P<name>" + "|".join(UNIQUE_READ_NAMES) + r")\s*\("
)

# 接收者链里出现这些词，才认为读的是诊断对象
RECEIVER_TOKENS = ("diagnostic", "diag", "export")


def _diagnostic_receiver(receiver: str) -> bool:
    lowered = receiver.lower()
    return any(token in lowered for token in RECEIVER_TOKENS)


def _has_escape(raw_lines: list[str], line: int) -> bool:
    index = line - 1
    return 0 <= index < len(raw_lines) and ESCAPE.search(raw_lines[index]) is not None


def _hits(code: str) -> list[tuple[int, str, str]]:
    """返回 (1-based 行号, 读 API 名, 接收者或空串)，按行号排序、同行同名去重。"""
    found: dict[tuple[int, str], str] = {}

    for match in SCOPED_CALL.finditer(code):
        name, receiver = match.group("name"), match.group("recv")
        if name not in UNIQUE_READ_NAMES and not _diagnostic_receiver(receiver):
            continue
        found[(line_of(code, match.start()), name)] = receiver

    for match in UNIQUE_CALL.finditer(code):
        found.setdefault((line_of(code, match.start()), match.group("name")), "")

    return [(line, name, receiver) for (line, name), receiver in sorted(found.items())]


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []

    for path in files:
        rel = relative(root, path)
        if rel == WHITELIST:
            continue
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)
        for line, name, receiver in _hits(code):
            if _has_escape(raw_lines, line):
                continue
            target = f"`{name}(`（接收者 `{receiver}`）" if receiver else f"`{name}(`"
            violations.append(
                Violation(
                    path=rel,
                    line=line,
                    rule=GATE_ID,
                    message=(
                        f"诊断读 API {target} 出现在诊断实现文件之外 —— 诊断是只写端口"
                        f"（架构 §5.14 / NFR-ARCH-005），读数决定行为是旧版"
                        f"「下载列表 80 行/8 行」事故的根。诊断页/探针确需读，就在同一行标"
                        f" // diagnostics-read-ok 并写明用途与消费者"
                    ),
                )
            )
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
