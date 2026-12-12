#!/usr/bin/env python3
"""G02 的考试：视图层禁用 API 必须红，合规 import 必须绿，逃逸标记有效。

造一个小仓库，直接调 `g02_view_layer_apis.py --root <tmp>`：
  · 红样本：JZFeatures 里 `import AVFoundation` 与 `URL(string:` 都必须被抓；
  · 绿样本：只 import SwiftUI / JZCore / JZDomain / JZUI，普通视图代码；
  · 范围样本：JZNetwork（实现层）用 URLSession / FileManager / Timer 必须绿 —— 闸只管视图层；
  · 逃逸标记：同一行 `// gate-g02-ok` → 绿。

用法：python tools/gates/g02_view_layer_apis_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g02_view_layer_apis.py")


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


RED_SEARCH_VIEW = """import SwiftUI
import AVFoundation

struct SearchView: View {
    var body: some View {
        let url = URL(string: rawLink)
        Text(url.absoluteString)
    }
}
"""

RED_STORAGE_VIEW = """import SwiftUI

struct SettingsView: View {
    var body: some View {
        Text(UserDefaults.standard.string(forKey: "theme") ?? "")
    }
}
"""

GREEN_FEATURE = """import SwiftUI
import JZCore
import JZDomain
import JZUI

struct SearchView: View {
    let model: SearchViewModel
    var body: some View {
        SongList(rows: model.rows)
    }
}
"""

GREEN_UI = """import SwiftUI
import JZCore

struct SongRow: View {
    let row: SongRowModel
    var body: some View {
        Text(row.title)
    }
}
"""

GREEN_NETWORK_OUT_OF_SCOPE = """import Foundation

final class URLSessionHTTPClient {
    func send() async throws {
        let session = URLSession.shared
        let files = FileManager.default
        _ = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
    }
}
"""

ESCAPED = """import SwiftUI
import AVFoundation // gate-g02-ok 迁移期临时保留，M1 删
"""


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # 1) 视图层禁用 API → 必须红，import AVFoundation 与 URL(string: 都要抓
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/SearchView.swift",
               RED_SEARCH_VIEW)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZUI/Components/SettingsView.swift",
               RED_STORAGE_VIEW)
        code, out = _run(root)
        if code != 1:
            failures.append(f"违规样本没红：exit={code}\n{out[:800]}")
        else:
            for needle in ("SearchView.swift:2: [G02]", "SearchView.swift:6: [G02]",
                           "SettingsView.swift:5: [G02]"):
                if needle not in out:
                    failures.append(f"违规样本没抓到 {needle}\n{out[:800]}")
            if "AVFoundation" not in out or "URL(string:" not in out:
                failures.append(f"违规消息没点出具体 token\n{out[:800]}")

    # 2) 合规 import + 普通视图 → 必须绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/SearchView.swift",
               GREEN_FEATURE)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZUI/Components/SongRow.swift",
               GREEN_UI)
        code, out = _run(root)
        if code != 0:
            failures.append(f"合规样本没绿：exit={code}\n{out[:800]}")

    # 3) 实现层（JZNetwork）用 URLSession/FileManager/Timer → 必须绿（范围正确）
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZNetwork/URLSessionHTTPClient.swift",
               GREEN_NETWORK_OUT_OF_SCOPE)
        code, out = _run(root)
        if code != 0:
            failures.append(f"扫描范围跑出了视图层：exit={code}\n{out[:800]}")

    # 4) 逃逸标记 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/AppRoot.swift", ESCAPED)
        code, out = _run(root)
        if code != 0:
            failures.append(f"逃逸标记没生效：exit={code}\n{out[:800]}")

    if failures:
        print("❌ G02 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G02 考试全过（AVFoundation·URL(string:·UserDefaults 红 / "
          "SwiftUI·JZCore·JZDomain·JZUI 绿 / JZNetwork 越界绿 / 逃逸标记绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
