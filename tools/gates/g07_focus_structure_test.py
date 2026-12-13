#!/usr/bin/env python3
"""G07 的考试：输入控件放进 List/Form/Section header/if 块必须红；固定 header 必须绿。

用法：python tools/gates/g07_focus_structure_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g07_focus_structure.py")

RED_LIST = """import SwiftUI

struct Screen: View {
    var body: some View {
        List {
            TextField("搜索", text: .constant(""))
            Text("行")
        }
    }
}
"""

RED_SECTION_HEADER = """import SwiftUI

struct Screen: View {
    var body: some View {
        List {
            Section(header:
                TextField("搜索", text: .constant(""))
            ) {
                Text("行")
            }
        }
    }
}
"""

RED_IF_BLOCK = """import SwiftUI

struct Screen: View {
    @State private var show = true
    var body: some View {
        VStack {
            if show {
                TextField("搜索", text: .constant(""))
            }
        }
    }
}
"""

GREEN_FIXED_HEADER = """import SwiftUI

struct Screen: View {
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 0) {
            TextField("搜索", text: .constant(""))
                .focused($focused)
            List {
                Text("结果")
            }
        }
    }
}
"""

GREEN_ESCAPE = """import SwiftUI

struct Screen: View {
    var body: some View {
        List {
            TextField("搜索", text: .constant("")) // gate-g07-ok 迁移期例外
        }
    }
}
"""


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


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


def _check_red(failures: list[str], name: str, sample: str, needle: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, f"ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/{name}.swift", sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
        elif needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:600]}")


def _check_green(failures: list[str], name: str, sample: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, f"ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/{name}.swift", sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    _check_red(failures, "ListField", RED_LIST, "[G07]")
    _check_red(failures, "SectionHeaderField", RED_SECTION_HEADER, "[G07]")
    _check_red(failures, "IfField", RED_IF_BLOCK, "[G07]")
    _check_green(failures, "FixedHeaderField", GREEN_FIXED_HEADER)
    _check_green(failures, "EscapedField", GREEN_ESCAPE)

    if failures:
        print("❌ G07 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G07 考试全过（List / Section header / if 块里的 TextField 红；"
          "固定 header 绿；同行逃逸标记绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
