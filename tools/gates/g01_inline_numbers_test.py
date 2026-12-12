#!/usr/bin/env python3
"""G01 的考试：红样本必须红、绿样本必须绿、逃逸标记只认同一行。

为什么需要考试（架构 §11.1/§11.4）：一道永远绿的闸比没有更糟 —— 它让人以为有防线。
这里用临时目录造小型仓库，直接调 `g01_inline_numbers.py --root <tmp>`：
  · 违规样本（赋值 / 默认参数 / Duration 调用 / TimeInterval / 命名实参）→ 必须 exit 1 且逐行报出；
  · 合规样本（Time.swift 的 TimeBudget、Policies 文件、0/1、注释与字符串里的数字、
    不命中关键词的普通常量、Tests 目录）→ 必须 exit 0；
  · 逃逸标记：同一行 → 绿；写在上一行 → 仍然红。

用法：python tools/gates/g01_inline_numbers_test.py
退出码 0 = 闸的四种行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g01_inline_numbers.py")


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

struct SearchAdapter {
    private let timeout: TimeInterval = 15
    private let maxRetries = 3
    func load(retry: Int = 2) async {
        let budget = Duration.seconds(8)
        await fetch(timeout: 12)
        let ms = .milliseconds(2500)
    }
}
"""

GREEN_TIME = """import Foundation

enum TimeBudget {
    static let searchAllPlatforms = Duration.seconds(8)
    static let firstAudio = Duration.seconds(8)
    static let suggestion = Duration.milliseconds(2500)
    static let defaultTimeout: TimeInterval = 15
}
"""

GREEN_POLICIES = """import Foundation

enum SearchPolicy {
    static let maxCount = 40
    static let retryLimit: Int = 3
}
"""

GREEN_NORMAL = """import Foundation

enum Counters {
    static let page = 0
    static let offset = 1
    static let retryDelay = Duration.seconds(0)
    static let initialDelay = Duration.seconds(1)
    static let itemCount = 42
    static let label = "timeout: 30"
    // 超时 30 秒、重试 3 次
    /* 15 秒 */
}
"""

ESCAPED = """import Foundation

func fetch() {
    let timeout: TimeInterval = 15 // gate-g01-ok 兼容旧接口
}
"""

ESCAPE_WRONG_LINE = """import Foundation

// gate-g01-ok
let timeout: TimeInterval = 15
"""


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # 1) 五种违规写法 → 必须红，且逐行报出
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/SearchAdapter.swift", RED_SAMPLE)
        code, out = _run(root)
        if code != 1:
            failures.append(f"违规样本没红：exit={code}\n{out[:800]}")
        else:
            lines = out.splitlines()
            for lineno in (4, 5, 6, 7, 8, 9):
                if not any(f":{lineno}: [G01]" in line for line in lines):
                    failures.append(f"违规样本第 {lineno} 行没被抓到（输出里没有 :{lineno}: [G01]）\n{out[:800]}")
            for kind in ("赋值", "默认参数", "时间单位调用", "命名实参"):
                if kind not in out:
                    failures.append(f"违规样本没有报出「{kind}」这一类\n{out[:800]}")

    # 2) 合规样本 → 必须绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift", GREEN_TIME)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Policies/SearchPolicy.swift", GREEN_POLICIES)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Counters.swift", GREEN_NORMAL)
        # Tests 目录不在扫描范围，写违规也必须绿（证明范围正确）
        _write(root, "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/Bad.swift",
               "let timeout: TimeInterval = 15\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"合规样本没绿：exit={code}\n{out[:800]}")

    # 3) 逃逸标记在同一行 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Net.swift", ESCAPED)
        code, out = _run(root)
        if code != 0:
            failures.append(f"同行逃逸标记没生效：exit={code}\n{out[:800]}")

    # 4) 逃逸标记写在上一行 → 仍然红（口径是"同一行"）
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Net.swift", ESCAPE_WRONG_LINE)
        code, out = _run(root)
        if code != 1 or "[G01]" not in out:
            failures.append(f"上一行逃逸标记不该生效：exit={code}\n{out[:800]}")

    if failures:
        print("❌ G01 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G01 考试全过（5 种违规写法全红 / TimeBudget·Policies·0/1·注释字符串·Tests 绿 / "
          "同行逃逸绿 / 上一行逃逸仍红）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
