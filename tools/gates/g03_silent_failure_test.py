#!/usr/bin/env python3
"""G03 的考试：静默失败必须红，有动作的 catch 必须绿，逃逸标记有效。

造一个小仓库，直接调 `g03_silent_failure.py --root <tmp>`：
  · 红样本：`try?` 与三种空 catch（`catch {}` / `catch { }` / 跨行的空 catch）都必须被抓；
  · 绿样本：`try await`、`catch { return }`、`catch { throw ... }` 必须有语句；
  · 范围样本：JZUI 里的 try? 必须绿（闸只管 JZCore/JZDomain/JZNetwork）；
  · 逃逸标记：同一行 `// gate-g03-ok` → 绿。

用法：python tools/gates/g03_silent_failure_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g03_silent_failure.py")


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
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


RED_SAMPLE = """import Foundation

func load() async {
    let value = try? fetch()
    do { try run() } catch {}
    do { try run2() } catch { }
    do {
        try run3()
    } catch {
    }
}
"""

GREEN_SAMPLE = """import Foundation

func load() async throws {
    let value = try await fetch()
    do { try run() } catch { return }
    do { try run2() } catch { throw AppFailure.network }
    do { try run3() } catch let error { report(error) }
}
"""

ESCAPED_TRY = """import Foundation

func load() async {
    let value = try? fetch() // gate-g03-ok 兼容旧接口，M2 删
}
"""

ESCAPED_CATCH = """import Foundation

func load() async {
    do {
        try run()
    } catch { // gate-g03-ok 旧实现不留动作
    }
}
"""


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # 1) try? + 三种空 catch → 必须红，逐行报出
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Engine.swift", RED_SAMPLE)
        code, out = _run(root)
        if code != 1:
            failures.append(f"违规样本没红：exit={code}\n{out[:800]}")
        else:
            lines = out.splitlines()
            for lineno in (4, 5, 6, 9):
                if not any(f":{lineno}: [G03]" in line for line in lines):
                    failures.append(f"违规样本第 {lineno} 行没被抓到（输出里没有 :{lineno}: [G03]）\n{out[:800]}")
            if "try?" not in out and "try" not in out:
                failures.append(f"违规消息没点出 try?\n{out[:800]}")

    # 2) 有动作的 catch + try await → 必须绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Engine.swift", GREEN_SAMPLE)
        code, out = _run(root)
        if code != 0:
            failures.append(f"合规样本没绿：exit={code}\n{out[:800]}")

    # 3) 范围样本：JZUI 里的 try? → 必须绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZUI/Components/Bad.swift",
               "import SwiftUI\nlet value = try? load()\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"扫描范围跑出了核心/领域/网络：exit={code}\n{out[:800]}")

    # 4) 逃逸标记：try? 同行 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Engine.swift", ESCAPED_TRY)
        code, out = _run(root)
        if code != 0:
            failures.append(f"try? 逃逸标记没生效：exit={code}\n{out[:800]}")

    # 5) 逃逸标记：跨行空 catch 的 catch 行 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Engine.swift", ESCAPED_CATCH)
        code, out = _run(root)
        if code != 0:
            failures.append(f"空 catch 逃逸标记没生效：exit={code}\n{out[:800]}")

    if failures:
        print("❌ G03 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G03 考试全过（try?·空 catch·空 catch{}·跨行空 catch 红 / "
          "try await·catch return·catch throw·catch let 绿 / JZUI 越界绿 / 两种逃逸绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
