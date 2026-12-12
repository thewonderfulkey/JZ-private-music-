#!/usr/bin/env python3
"""剥注释工具的考试：证明它分得清「代码里的 //」和「注释」。

为什么需要：`strip-comments.py` 是「注释只留 1%」的唯一实现，也是 verify.sh 的一道
判据。它坏一次，代码里的 URL 会被截断（2026-12 真实事故：`PlaylistImport.swift:625`
的 "http://" 被跨行状态机吃掉），而闸会一直绿——所以它也要有考试。

用法（仓库根目录）：python tools/dev/strip_comments_test.py
退出码 0 = 工具的四种行为都对；非 0 = 工具坏了。
"""
from __future__ import annotations

import importlib.util
from pathlib import Path

TOOL = Path(__file__).resolve().parent / "strip-comments.py"
spec = importlib.util.spec_from_file_location("strip_comments", TOOL)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

fails: list[str] = []


def check(name: str, cond: bool, detail: str = "") -> None:
    if not cond:
        fails.append(f"{name} {detail}".strip())


# 1) 行尾注释认得出
hits = mod.scan_comments("let a = 1 // 说明\n")
check("行尾注释能认出", len(hits) == 1 and hits[0][2].strip() == "// 说明", str(hits))

# 2) 字符串里的 // 不是注释（历史事故：URL 被吃）
hits = mod.scan_comments('let u = "https://example.com/a"\n')
check("字符串里的 // 不算注释", hits == [], str(hits))

# 3) 三引号块里的 // 不算注释
src = 'let s = """\nhttp://a/b\n"""\n'
check("三引号块整体跳过", mod.scan_comments(src) == [], str(mod.scan_comments(src)))

# 4) 闸的逃逸口必须保留
new, removed, kept = mod.strip_swift("let t: TimeInterval = 8  // timeout-dup-ok 排序窗口\n")
check("逃逸口保留", removed == 0 and kept == 1, f"removed={removed} kept={kept}")

# 5) 工具指令必须保留
new, removed, kept = mod.strip_swift("// swiftlint:disable all\nlet a = 1\n")
check("swiftlint 指令保留", removed == 0 and kept == 1, f"removed={removed} kept={kept}")

# 6) 整行注释删成空行，行号不变
src = "let a = 1\n// 说明\nlet b = 2\n"
new, removed, kept = mod.strip_swift(src)
check("整行注释删掉", removed == 1 and new.split("\n")[1] == "", repr(new))
check("行数不变", len(new.split("\n")) == len(src.split("\n")), f"{len(new.split(chr(10)))}")

# 7) `///` 文档注释也按注释算（项目口径：只有闸标记能留）
hits = mod.scan_comments("/// 文档\nfunc f() {}\n")
check("/// 也算注释", len(hits) == 1, str(hits))

# 8) 行尾注释只去掉注释，代码一个字符不变
new, _, _ = mod.strip_swift("let a = 1 + 2   // 说明\n")
check("代码原样保留", new.split("\n")[0] == "let a = 1 + 2", repr(new))

# 9) `--check` 的判定口径：普通注释不放行、逃逸口放行
check("is_allowed 放行逃逸口", mod.is_allowed("// queue-fallback-ok：这里只能单曲") is True)
check("is_allowed 拦普通注释", mod.is_allowed("// 2026-12-12 真机：以前是 X") is False)

if fails:
    print("❌ 剥注释工具的考试没过：")
    for f in fails:
        print("   · " + f)
    raise SystemExit(1)

print("✅ 剥注释工具考试全过（行尾/整行/URL/三引号/逃逸口/指令/行号不变）")
raise SystemExit(0)
