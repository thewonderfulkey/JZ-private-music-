#!/usr/bin/env python3
"""G10 的考试：非诊断模块读诊断必须红，写诊断与普通读取必须绿，逃逸标记有效。

造一个小仓库，直接调 `g10_diagnostics_read.py --root <tmp>`：
  · 红样本：视图模型里 `diagnostics.recent(...)` 被抓（旧版"诊断读数决定行为"的形状）；
  · 红样本：`exporter.export(` / `container.diagnostics.read(` / `.entries(` 被抓；
  · 红样本：临时构造 `DiagnosticsLive().recent(` 也要被抓（名字唯一，不依赖接收者）；
  · 红样本：`recentEntries` 无标记也要红（诊断接收者与任意接收者都红；标记写在上一行仍红）；
  · 绿样本：`reader.recentEntries(...)` 同行 `// diagnostics-read-ok` → 绿；协议声明与实现文件绿；
  · 绿样本：`diagnostics.record(...)`（写）与 `files.read(at:)`（普通文件读）必须绿 —— 防误伤；
  · 白名单：`.../JZPlatform/DiagnosticsLive.swift` 里实现 `recent` / `recentEntries` 必须绿；
  · 逃逸标记：同一行 `// diagnostics-read-ok` → 绿；写在上一行不算；
  · 注释与字符串里的写法不算；
  · 范围样本：Widget 里的读诊断必须绿（闸只管 Sources 与 App）。

用法：python tools/gates/g10_diagnostics_read_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g10_diagnostics_read.py")

WHITELIST_PATH = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DiagnosticsLive.swift"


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


RED_VIEW_MODEL = """import Foundation
import JZDomain

final class RootViewModel {
    private let diagnostics: DiagnosticsPort

    var banner: String {
        if diagnostics.recent(1).contains(where: { $0.level == .error }) {
            return "degraded"
        }
        return ""
    }
}
"""

RED_EXPORT_READ = """import Foundation
import JZPlatform

func dump(container: AppContainer, exporter: DiagnosticsExporting) async {
    let rows = exporter.export()
    let stored = container.diagnostics.read(0)
    let tail = container.diagnostics.entries(5)
    _ = (rows, stored, tail)
}
"""

RED_TEMPORARY = """import Foundation
import JZPlatform

func peek() -> Int {
    DiagnosticsLive().recent(1).count
}
"""

RED_ESCAPE_WRONG_LINE = """import Foundation
import JZDomain

func peek(_ diagnostics: DiagnosticsPort) -> Int {
    // diagnostics-read-ok 标记写在上一行不算
    diagnostics.recent(1).count
}
"""

RED_RECENT_ENTRIES = """import Foundation
import JZDomain

func refresh(_ reader: any DiagnosticsReading) async -> Int {
    await reader.recentEntries(limit: 200).count
}
"""

RED_RECENT_ENTRIES_ANY_RECEIVER = """import Foundation

func peek(_ buffer: Buffer) -> Int {
    let rows = buffer.recentEntries(limit: 2)
    return rows.count
}
"""

RED_RECENT_ENTRIES_WRONG_LINE = """import Foundation
import JZDomain

func peek(_ reader: any DiagnosticsReading) async -> Int {
    // diagnostics-read-ok 标记写在上一行不算
    await reader.recentEntries(limit: 2).count
}
"""

GREEN_WRITE_ONLY = """import Foundation
import JZPlatform

final class WriteOnlyProbe {
    private let diagnostics: DiagnosticsPort
    private let files: FileStore

    func note(_ path: String) async throws {
        diagnostics.record("probe", level: .info)
        let data = try await files.read(at: path)
        _ = data
    }
}
"""

WHITELIST_SAMPLE = """import Foundation
import JZCore
import JZDomain

public final class DiagnosticsLive: DiagnosticsPort, DiagnosticsReading {
    private var entries: [Entry] = []

    public func record(_ event: String, level: DiagnosticLevel) {
        entries.append(Entry(level: level, event: event, at: Date()))
    }

    public func recent(_ limit: Int) -> [Entry] {
        Array(entries.suffix(limit))
    }

    public func recentEntries(_ limit: Int) async -> [Entry] {
        Array(entries.suffix(limit))
    }
}
"""

GREEN_RECENT_ENTRIES_MARKED = """import Foundation
import JZDomain

@MainActor
final class PlaybackDiagnosticsModel {
    private let reader: any DiagnosticsReading
    private var entries: [DiagnosticEntry] = []

    init(reader: any DiagnosticsReading) { self.reader = reader }

    func refresh() async {
        entries = await reader.recentEntries(limit: 200) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支
    }
}
"""

GREEN_RECENT_ENTRIES_PROTOCOL = """import Foundation

public protocol DiagnosticsReading: Sendable {
    func recentEntries(limit: Int) async -> [DiagnosticEntry]
}
"""

ESCAPED = """import Foundation
import JZDomain

struct DiagnosticsPageModel {
    let diagnostics: DiagnosticsPort

    func latestCount() -> Int {
        diagnostics.recent(1).count // diagnostics-read-ok M1 诊断页只展示，不进业务分支
    }
}
"""

GREEN_COMMENT_AND_STRING = """import Foundation

// diagnostics.recent(1) 旧写法已删
/* container.diagnostics.export() */
let sample = "diagnostics.recent(1)"

struct Empty {}
"""

RED_OUT_OF_SCOPE = """import Foundation

final class WidgetReader {
    func peek(_ diagnostics: DiagnosticsPort) -> Int {
        diagnostics.recent(1).count
    }
}
"""


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # 1) 视图模型读诊断 → 必须红
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift",
               RED_VIEW_MODEL)
        code, out = _run(root)
        if code != 1:
            failures.append(f"违规样本没红：exit={code}\n{out[:800]}")
        else:
            if "RootViewModel.swift:8: [G10]" not in out:
                failures.append(f"没抓到第 8 行的 diagnostics.recent(\n{out[:800]}")
            for word in ("recent", "NFR-ARCH-005", "diagnostics-read-ok"):
                if word not in out:
                    failures.append(f"违规消息没点出 {word}\n{out[:800]}")

    # 2) export / read / entries 三种读 API → 必须红；标记写上一行不算
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/App/Dump.swift", RED_EXPORT_READ)
        _write(root, "ios-v3/App/WrongLine.swift", RED_ESCAPE_WRONG_LINE)
        code, out = _run(root)
        if code != 1:
            failures.append(f"export/read/entries 没红：exit={code}\n{out[:800]}")
        else:
            for needle in ("Dump.swift:5: [G10]", "Dump.swift:6: [G10]",
                           "Dump.swift:7: [G10]"):
                if needle not in out:
                    failures.append(f"没抓到 {needle}\n{out[:800]}")
            if "WrongLine.swift:6: [G10]" not in out:
                failures.append(f"逃逸标记写在上一行仍应红（第 6 行）\n{out[:800]}")
            for name in ("export(", "read(", "entries("):
                if name not in out:
                    failures.append(f"违规消息没点出 {name}\n{out[:800]}")

    # 3) 临时构造接收者（DiagnosticsLive().recent）→ 必须红（名字唯一）
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Peek.swift", RED_TEMPORARY)
        code, out = _run(root)
        if code != 1:
            failures.append(f"临时构造接收者的 recent 没红：exit={code}\n{out[:800]}")
        elif "Peek.swift:5: [G10]" not in out:
            failures.append(f"没抓到第 5 行\n{out[:800]}")

    # 3b) recentEntries：无标记红（诊断接收者 / 任意接收者）；标记写上一行仍红
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Settings/BadDiagnosticsModel.swift",
               RED_RECENT_ENTRIES)
        _write(root, "ios-v3/App/PeekEntries.swift", RED_RECENT_ENTRIES_ANY_RECEIVER)
        _write(root, "ios-v3/App/WrongLineEntries.swift", RED_RECENT_ENTRIES_WRONG_LINE)
        code, out = _run(root)
        if code != 1:
            failures.append(f"recentEntries 没红：exit={code}\n{out[:800]}")
        else:
            for needle in (
                "BadDiagnosticsModel.swift:5: [G10]",
                "PeekEntries.swift:4: [G10]",
                "WrongLineEntries.swift:6: [G10]",
            ):
                if needle not in out:
                    failures.append(f"没抓到 {needle}\n{out[:800]}")
            if "recentEntries" not in out:
                failures.append(f"违规消息没点出 recentEntries\n{out[:800]}")

    # 4) 写诊断 + 普通文件读 → 必须绿（防误伤）
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/WriteOnlyProbe.swift",
               GREEN_WRITE_ONLY)
        code, out = _run(root)
        if code != 0:
            failures.append(f"写诊断/普通读取被误判：exit={code}\n{out[:800]}")

    # 5) 白名单文件里实现读 API → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, WHITELIST_PATH, WHITELIST_SAMPLE)
        code, out = _run(root)
        if code != 0:
            failures.append(f"白名单文件没放行：exit={code}\n{out[:800]}")

    # 6) 逃逸标记 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/DiagnosticsPage.swift", ESCAPED)
        code, out = _run(root)
        if code != 0:
            failures.append(f"逃逸标记没生效：exit={code}\n{out[:800]}")

    # 6b) recentEntries 同行标记（播放诊断页合法读点）+ 协议声明 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root,
               "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Settings/PlaybackDiagnosticsModel.swift",
               GREEN_RECENT_ENTRIES_MARKED)
        _write(root, "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Settings/SettingsAdminPorts.swift",
               GREEN_RECENT_ENTRIES_PROTOCOL)
        code, out = _run(root)
        if code != 0:
            failures.append(f"同行标记的 recentEntries/协议声明被误判：exit={code}\n{out[:800]}")

    # 7) 注释 / 字符串里的写法 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Notes.swift",
               GREEN_COMMENT_AND_STRING)
        code, out = _run(root)
        if code != 0:
            failures.append(f"注释/字符串被误判：exit={code}\n{out[:800]}")

    # 8) Widget 不在范围 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Widget/JZWidgets.swift", RED_OUT_OF_SCOPE)
        code, out = _run(root)
        if code != 0:
            failures.append(f"扫描范围跑出了 Sources/App：exit={code}\n{out[:800]}")

    if failures:
        print("❌ G10 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G10 考试全过（recent/recentEntries/export/read/entries 红 / 写诊断·普通读取 绿 / "
          "白名单文件 绿 / 注释与字符串 绿 / Widget 越界绿 / 同行逃逸绿 / recentEntries "
          "同行标记与协议声明绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
