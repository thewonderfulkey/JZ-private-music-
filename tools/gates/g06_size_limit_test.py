#!/usr/bin/env python3
"""G06 的考试：601 行的文件、401 行的类型必须红；600/400 必须绿；同行逃逸必须绿。

用法：python tools/gates/g06_size_limit_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g06_size_limit.py")
BASE = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"


def _type_body(lines: int) -> list[str]:
    body = ["struct LongType {"] + ["    let n = 1"] * (lines - 2) + ["}"]
    return body


def _file_with(lines: int, struct_lines: int = 10) -> str:
    head = ["import Foundation", ""]
    body = _type_body(struct_lines)
    pad = ["// filler"] * max(0, lines - len(head) - len(body))
    return "\n".join(head + body + pad) + "\n"


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _expect(failures: list[str], name: str, text: str, want_red: bool, needle: str = "") -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, f"{BASE}/Sample.swift", text)
        code, out = _run(root)
        if want_red and code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:400]}")
        elif want_red and needle and needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:400]}")
        elif not want_red and code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:400]}")


def main() -> int:
    failures: list[str] = []
    _expect(failures, "File601", _file_with(601), True, "文件 601 行")
    _expect(failures, "File600", _file_with(600), False)
    _expect(failures, "Type401", _file_with(500, struct_lines=401), True, "超过 400 行")
    _expect(failures, "Type400", _file_with(500, struct_lines=400), False)
    escaped = _file_with(500, struct_lines=401).replace(
        "struct LongType {", "struct LongType { // gate-g06-ok 生成代码"
    )
    _expect(failures, "Escaped", escaped, False)

    if failures:
        print("❌ G06 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1
    print("✅ G06 考试全过（601 行文件 / 401 行类型 红；600/400 / 同行逃逸 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
