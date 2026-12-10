#!/usr/bin/env python3
"""闸的考试（Evals 最小版）：证明 check_engine_hygiene.py 真的会红、也会绿。

为什么需要：一道永远绿的闸比没有更糟——它让你以为有防线。R4 上线那天红过（真实存量
17 处），但以后如果有人把正则改坏、或者把白名单改宽，闸会静默失效。这个脚本就是它的
单元测试：造一个假仓库，灌违规进去，看它红不红；再灌合规的，看它绿不绿。

用法（仓库根目录）：python tools/ios/check_engine_hygiene_test.py
退出码 0 = 闸的四种行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().parent / "check_engine_hygiene.py"

CONST_DEF = """import Foundation
enum NetTimeouts {
    static let standard: TimeInterval = 8
}
"""


def run_gate(root: Path) -> tuple[int, str]:
    p = subprocess.run([sys.executable, str(GATE)], cwd=str(root),
                       capture_output=True, text=True, timeout=120)
    return p.returncode, p.stdout + p.stderr


def write(root: Path, rel: str, text: str) -> None:
    p = root / "ios/JZMusicHelper" / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def main() -> int:
    failures: list[str] = []

    # 1) 同一个超时值写在两个文件 → 必须红
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "let a = 1\nfunc f() { let r = URLRequest(url: u); r.timeoutInterval = 8 }\n")
        write(root, "Services/B.swift", "let b = 2\nfunc g() { let r = URLRequest(url: u); r.timeoutInterval = 8 }\n")
        code, out = run_gate(root)
        if code != 1 or "R4" not in out:
            failures.append(f"违规样本没红：exit={code}，输出里没有 R4\n{out[:500]}")

    # 2) 同值只在定义文件里 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "let a = 1\nfunc f() { let r = URLRequest(url: u); r.timeoutInterval = NetTimeouts.standard }\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"合规样本没绿：exit={code}\n{out[:500]}")

    # 3) 白名单逃逸口（timeout-dup-ok）要真的能放行
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "func f() { let r = URLRequest(url: u); r.timeoutInterval = 8 }  // timeout-dup-ok 第三方要求\n")
        write(root, "Services/B.swift", "func g() { let r = URLRequest(url: u); r.timeoutInterval = 8 }  // timeout-dup-ok 同上\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"逃逸口没生效：exit={code}\n{out[:500]}")

    # 4) playSingle 在业务文件里 → 必须红（R1 的回归保护）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SomeView.swift", "func go() { player.playSingle(song) }\n")
        code, out = run_gate(root)
        if code != 1 or "R1" not in out:
            failures.append(f"R1 没拦住：exit={code}\n{out[:500]}")

    if failures:
        print("❌ 闸的考试没过：")
        for f in failures:
            print("   · " + f.splitlines()[0])
            for line in f.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ 闸的考试全过（R4 违规红 / R4 合规绿 / 逃逸口放行 / R1 拦截）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
