#!/usr/bin/env python3
"""G13 的考试：文档追溯的四条主路径必须对，外加豁免格式与 git 基线兜底。

造临时目录（不写仓库内文件），直接调 `g13_doc_trace.py --root <tmp>`：
  ① 业务文件改动 + TRACE-EXEMPT 命中 → 绿；
  ② 业务文件改动 + docs/requirements 变更 → 绿；
  ③ 业务文件改动、无豁免无文档 → 红（必须报出具体业务文件）；
  ④ 只改 Package.swift / Tests / Resources / App 基建默认豁免 → 绿；
  ⑤ 豁免行只写 glob 不写理由 → 红（无理由的豁免不许合）；
  ⑥ 豁免 glob 不命中该业务文件 → 仍红；
  ⑦ 默认 git 检测：merge-base 取不到时退回 HEAD~1，业务改动仍会被抓（环境有 git 时执行）；
  ⑧ 业务改动 + 只改了 TRACE-EXEMPT.txt（新加命中行）→ 必须红：
     TRACE-EXEMPT.txt 自身的改动不算"改了需求文档"，新豁免行不能放行同一笔业务改动；
  ⑨ 业务改动 + 改了 TRACE-EXEMPT.txt，但业务文件命中原有豁免行 → 绿（只认原有豁免行）；
  ⑩ 业务改动 + TRACE-EXEMPT.txt 改动 + 真需求文档改动 → 绿（真文档变化才算数）；
  ⑪ 豁免 glob 语义：`*` 不跨 `/`（嵌套文件仍红），`**` 递归（嵌套文件绿）。

用法：python tools/gates/g13_doc_trace_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g13_doc_trace.py")

BUSINESS = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift"
BUSINESS_OTHER = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"
DOC = "docs/requirements/2026-12-12-iOS重写-需求文档.md"
EXEMPT = "docs/requirements/TRACE-EXEMPT.txt"


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path, *extra: str) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root), *extra],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _git(root: Path, *args: str) -> tuple[int, str]:
    proc = subprocess.run(
        [
            "git", "-C", str(root),
            "-c", "user.name=GateTest",
            "-c", "user.email=gate@test.local",
            *args,
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _scenario_exempt_ok(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "# 纯基建改动\n"
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  M0 骨架代码\n")
        code, out = _run(root, "--changed", BUSINESS)
        if code != 0:
            failures.append(f"① 豁免命中没绿：exit={code}\n{out[:800]}")


def _scenario_docs_ok(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, DOC, "# 需求文档\n")
        code, out = _run(root, "--changed", f"{BUSINESS},{DOC}")
        if code != 0:
            failures.append(f"② 带需求文档没绿：exit={code}\n{out[:800]}")


def _scenario_missing_red(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        code, out = _run(root, "--changed", BUSINESS)
        if code != 1 or "G13" not in out:
            failures.append(f"③ 无文档无豁免没红：exit={code}\n{out[:800]}")
        elif BUSINESS not in out:
            failures.append(f"③ 红没报出具体业务文件：\n{out[:800]}")


def _scenario_infra_ok(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        changed = ",".join([
            "ios-v3/Packages/JZCoreKit/Package.swift",
            "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/TimeTests.swift",
            "ios-v3/App/JZMusicApp.swift",
            "ios-v3/App/AppDelegate.swift",
            "ios-v3/App/AppContainer.swift",
            "ios-v3/App/Resources/Info.plist",
        ])
        code, out = _run(root, "--changed", changed)
        if code != 0:
            failures.append(f"④ 基建改动没绿：exit={code}\n{out[:800]}")


def _scenario_bad_exemption_red(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT, "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift\n")
        code, out = _run(root, "--changed", BUSINESS)
        if code != 1 or "理由" not in out:
            failures.append(f"⑤ 无理由豁免没红：exit={code}\n{out[:800]}")


def _scenario_wrong_glob_red(failures: list[str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "ios-v3/Packages/JZMusicUI/Sources/JZUI/*.swift  另一个包的豁免\n")
        code, out = _run(root, "--changed", BUSINESS)
        if code != 1 or BUSINESS not in out:
            failures.append(f"⑥ 不命中的豁免不该放行：exit={code}\n{out[:800]}")


def _scenario_exempt_self_change_red(failures: list[str]) -> None:
    """⑧ TRACE-EXEMPT.txt 自身改动不算需求文档变更，新豁免行不能放行同一笔业务改动。"""
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  新加的豁免（想放行这次改动）\n")
        code, out = _run(root, "--changed", f"{BUSINESS},{EXEMPT}")
        if code != 1 or BUSINESS not in out:
            failures.append(f"⑧ 只改 TRACE-EXEMPT + 业务改动没红：exit={code}\n{out[:800]}")
        elif "自身的改动不算" not in out:
            failures.append(f"⑧ 红消息没说明 TRACE-EXEMPT.txt 自身改动不算：\n{out[:800]}")


def _scenario_preexisting_exemption_ok(failures: list[str]) -> None:
    """⑨ 命中原有豁免行 → 绿（即使同一次变更也动了 TRACE-EXEMPT.txt）。"""
    if shutil.which("git") is None:
        print("   （没有 git，跳过 ⑨ 原有豁免行）")
        return
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "# 老豁免（基线里就有的行）\n"
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  原有豁免：M0 骨架\n")
        _git(root, "init", "-q")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "base")
        if ok != 0:
            failures.append(f"⑨ 临时仓库初始提交失败：\n{out[:800]}")
            return
        # 第二次提交：改业务文件 + 动 TRACE-EXEMPT.txt（只加注释、不动豁免行）
        _write(root, BUSINESS, "import Foundation\nlet value = 2\n")
        _write(root, EXEMPT,
               "# 老豁免（基线里就有的行）\n"
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  原有豁免：M0 骨架\n"
               "# 本次只加注释\n")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "business + exempt comment")
        if ok != 0:
            failures.append(f"⑨ 临时仓库第二次提交失败：\n{out[:800]}")
            return
        code, out = _run(root)  # 默认 git 检测，base = HEAD~1
        if code != 0:
            failures.append(f"⑨ 命中原有豁免行却没绿：exit={code}\n{out[:800]}")


def _scenario_docs_plus_exempt_ok(failures: list[str]) -> None:
    """⑩ 真需求文档变化 + TRACE-EXEMPT 变化 → 绿（真文档变化才算数，不靠豁免）。"""
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  新豁免\n")
        _write(root, DOC, "# 需求文档\n")
        code, out = _run(root, "--changed", f"{BUSINESS},{EXEMPT},{DOC}")
        if code != 0:
            failures.append(f"⑩ 带真需求文档却红了：exit={code}\n{out[:800]}")


def _scenario_glob_semantics(failures: list[str]) -> None:
    """⑪ 豁免 glob 按路径段匹配：`*` 不跨 `/`，`**` 才递归。"""
    nested = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Internal/Nested.swift"
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, nested, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  只豁免直接文件\n")
        code, out = _run(root, "--changed", nested)
        if code != 1:
            failures.append(f"⑪ `*` 跨了目录（豁免过宽）：exit={code}\n{out[:800]}")
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, nested, "import Foundation\nlet value = 1\n")
        _write(root, EXEMPT,
               "ios-v3/Packages/JZCoreKit/Sources/JZCore/**  递归豁免\n")
        code, out = _run(root, "--changed", nested)
        if code != 0:
            failures.append(f"⑪ `**` 没递归匹配：exit={code}\n{out[:800]}")


def _scenario_git_fallback(failures: list[str]) -> None:
    if shutil.which("git") is None:
        print("   （没有 git，跳过 ⑦ git 基线兜底）")
        return
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _write(root, DOC, "# 需求文档\n")
        _git(root, "init", "-q")
        ok, out = _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "base")
        if ok != 0:
            failures.append(f"⑦ 临时仓库初始提交失败：\n{out[:800]}")
            return
        # 第二次提交：只改业务文件（不带需求文档）
        _write(root, BUSINESS, "import Foundation\nlet value = 2\n")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "business only")
        if ok != 0:
            failures.append(f"⑦ 临时仓库第二次提交失败：\n{out[:800]}")
            return

        code, out = _run(root)  # 无 --changed：走 git，merge-base 失败 → HEAD~1
        if code != 1 or BUSINESS not in out:
            failures.append(f"⑦ git 默认检测（HEAD~1 兜底）没红：exit={code}\n{out[:800]}")

        code, out = _run(root, "--base", "HEAD")  # 基线就是 HEAD → 没有改动
        if code != 0:
            failures.append(f"⑦ --base HEAD 应绿：exit={code}\n{out[:800]}")


def _scenario_git_cjk_doc_ok(failures: list[str]) -> None:
    """git diff 输出中文路径时必须仍认得出「改了需求文档」。

    真仓库的需求文档就叫 `2026-12-12-iOS重写-需求文档.md`；git 默认把非 ASCII 路径
    转义成 `"docs/requirements/2026-12-12-iOS\\351\\207\\215..."`，闸若按原始输出
    解析，就会把"带了需求文档"误判成红（本机 verify 就是这样红的）。
    """
    if shutil.which("git") is None:
        print("   （没有 git，跳过 ⑫ 中文路径）")
        return
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _git(root, "init", "-q")
        ok, out = _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "base")
        if ok != 0:
            failures.append(f"⑫ 临时仓库初始提交失败：\n{out[:800]}")
            return
        _write(root, BUSINESS, "import Foundation\nlet value = 2\n")
        _write(root, DOC, "# 需求文档 v2\n")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "business + cjk doc")
        if ok != 0:
            failures.append(f"⑫ 临时仓库第二次提交失败：\n{out[:800]}")
            return
        code, out = _run(root)
        if code != 0:
            failures.append(f"⑫ 带中文名需求文档应绿：exit={code}\n{out[:800]}")


def _scenario_pure_rename_ok(failures: list[str]) -> None:
    """纯移动/重命名（R100）不改变行为，不该逼人改需求文档。"""
    if shutil.which("git") is None:
        print("   （没有 git，跳过 ⑬ 纯重命名）")
        return
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _git(root, "init", "-q")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "base")
        if ok != 0:
            failures.append(f"⑬ 初始提交失败：\n{out[:800]}")
            return
        moved = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Moved.swift"
        ok, out = _git(root, "mv", BUSINESS, moved)
        if ok != 0:
            failures.append(f"⑬ git mv 失败：\n{out[:800]}")
            return
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "pure rename")
        if ok != 0:
            failures.append(f"⑬ 重命名提交失败：\n{out[:800]}")
            return
        code, out = _run(root)
        if code != 0:
            failures.append(f"⑬ 纯重命名应绿：exit={code}\n{out[:800]}")


def _scenario_rename_with_change_red(failures: list[str]) -> None:
    """重命名时还改了内容（R<100 或 A+D）仍然要追溯。"""
    if shutil.which("git") is None:
        print("   （没有 git，跳过 ⑭ 带改动的重命名）")
        return
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, BUSINESS, "import Foundation\nlet value = 1\n")
        _git(root, "init", "-q")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "base")
        if ok != 0:
            failures.append(f"⑭ 初始提交失败：\n{out[:800]}")
            return
        moved = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Moved.swift"
        _git(root, "mv", BUSINESS, moved)
        _write(root, moved, "import Foundation\nfunc renamedAndChanged() -> Int { 42 }\n")
        _git(root, "add", "-A")
        ok, out = _git(root, "commit", "-q", "-m", "rename and change")
        if ok != 0:
            failures.append(f"⑭ 提交失败：\n{out[:800]}")
            return
        code, out = _run(root)
        if code != 1 or moved not in out:
            failures.append(f"⑭ 带改动的重命名应红并报出 {moved}：exit={code}\n{out[:800]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    _scenario_exempt_ok(failures)
    _scenario_docs_ok(failures)
    _scenario_missing_red(failures)
    _scenario_infra_ok(failures)
    _scenario_bad_exemption_red(failures)
    _scenario_wrong_glob_red(failures)
    _scenario_exempt_self_change_red(failures)
    _scenario_preexisting_exemption_ok(failures)
    _scenario_docs_plus_exempt_ok(failures)
    _scenario_glob_semantics(failures)
    _scenario_git_fallback(failures)
    _scenario_git_cjk_doc_ok(failures)
    _scenario_pure_rename_ok(failures)
    _scenario_rename_with_change_red(failures)

    if failures:
        print("❌ G13 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G13 考试全过（豁免命中绿 / 带需求文档绿 / 无追溯红 / "
          "Package.swift·Tests·Resources·App 基建绿 / 无理由豁免红 / "
          "不命中豁免红 / TRACE-EXEMPT 自身改动不算文档红 / 原有豁免行绿 / "
          "真文档变化绿 / glob `*` 不跨目录·`**` 递归 / "
          "git HEAD~1 兜底抓到 + --base HEAD 绿 / 中文路径需求文档绿 / "
          "纯重命名绿 / 带改动的重命名红）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
