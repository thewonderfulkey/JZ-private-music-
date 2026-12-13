#!/usr/bin/env python3
"""G15 的考试：写死的失败/空态文案必须红；FailureCopy 引用 / 注释里的同词必须绿。

用法：python tools/gates/g15_error_copy_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g15_error_copy.py")
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player"

RED_LITERAL = """import SwiftUI
struct Bad: View {
    var body: some View {
        Text("加载失败，请重试")
    }
}
"""

RED_INTERPOLATION = """import SwiftUI
struct Bad: View {
    let count = 0
    var body: some View {
        Text("暂无歌词（\\(count) 条）")
    }
}
"""

GREEN_COPY = """import SwiftUI
import JZCore
struct Good: View {
    var body: some View {
        Button(FailureCopy.retry) { }
    }
}
"""

GREEN_PLAIN = """import SwiftUI
struct Good: View {
    var body: some View {
        Text("播放列表")
    }
}
"""

GREEN_COMMENT = """import SwiftUI
// 这里曾经写死过「加载失败」，后来改成 FailureCopy
struct Good: View {
    var body: some View {
        Text("播放")
    }
}
"""

GREEN_ESCAPE = """import SwiftUI
struct Good: View {
    var body: some View {
        Text("失败") // gate-g15-ok 诊断页原文
    }
}
"""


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


def _expect(failures: list[str], name: str, text: str, want_red: bool,
            needle: str = "") -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, f"{FEATURES}/Sample.swift", text)
        code, out = _run(root)
        if want_red and code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:400]}")
        elif want_red and needle and needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:400]}")
        elif not want_red and code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:400]}")


def main() -> int:
    failures: list[str] = []
    _expect(failures, "HardcodedFailure", RED_LITERAL, True, "加载失败")
    _expect(failures, "InterpolatedEmpty", RED_INTERPOLATION, True, "暂无歌词")
    _expect(failures, "CopyReference", GREEN_COPY, False)
    _expect(failures, "PlainLabel", GREEN_PLAIN, False)
    _expect(failures, "CommentMention", GREEN_COMMENT, False)
    _expect(failures, "EscapeGreen", GREEN_ESCAPE, False)

    if failures:
        print("❌ G15 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1
    print("✅ G15 考试全过（写死失败/空态文案红；FailureCopy·普通文案·注释·同行逃逸 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
