#!/usr/bin/env python3
"""G05 的考试：新增单例/可写全局必须红，注入写法与普通常量必须绿，逃逸标记有效。

造一个小仓库，直接调 `g05_singleton_whitelist.py --root <tmp>`：
  · 红样本：`static let shared` / `static var shared` / `nonisolated static let shared` /
    `static let instance =` / `class var shared` / `static private(set) var shared` 逐行被抓，
    同文件的 `sharedDefaults` 不误伤；
  · 红样本：文件级 `var`（可写全局）被抓，类型内部的 `var` 不误伤；
  · 绿样本：`AppContainer` 注入式写法、`static let` 普通常量、值类型里的普通属性；
  · 逃逸标记：同一行 `// singleton-ok` → 绿；标记只放行同一行（同文件另一行仍红）；
  · 注释与字符串里的写法不算；
  · 范围样本：Widget / Tests 里的单例必须绿（闸只管 Sources 与 App）。

用法：python tools/gates/g05_singleton_whitelist_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g05_singleton_whitelist.py")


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


RED_SINGLETONS = """import Foundation

public final class SettingsStore {
    public static let shared = SettingsStore()
    static var shared: SettingsStore?
    nonisolated static let shared = SettingsStore()
    static let instance = SettingsStore()
    class var shared: SettingsStore { SettingsStore() }
    static let sharedDefaults = SettingsStore()
    static private(set) var shared: SettingsStore?
}
"""

RED_PARTIAL_ESCAPE = """import Foundation

final class LegacyA {
    static let shared = LegacyA() // singleton-ok 迁移期唯一实例
    static let instance = LegacyA()
}
"""

RED_TOP_LEVEL_VAR = """import Foundation

var globalSettings = SettingsStore()

struct Holder {
    var local: Int = 0
}
"""

GREEN_INJECTED = """import Foundation

struct Formatters {
    static let iso8601 = ISO8601DateFormatter()
    let name: String
    var count: Int
}

final class SettingsStore {
    let value: Int
    init(value: Int) { self.value = value }
}

@MainActor
final class AppContainer {
    let settings: SettingsStore
    init() { settings = SettingsStore(value: 0) }
}
"""

GREEN_ESCAPED = """import Foundation

final class LegacySettings {
    static let shared = LegacySettings() // singleton-ok 迁移期唯一实例，M2 由 AppContainer 接管
}
"""

GREEN_COMMENT_AND_STRING = """import Foundation

// static let shared = SettingsStore()
/* static var shared: SettingsStore? */
let note = "static let shared = SettingsStore()"

struct Holder {
    let value: Int
}
"""

RED_OUT_OF_SCOPE = """import Foundation

final class WidgetSettings {
    static let shared = WidgetSettings()
}
"""


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # 1) 六种单例写法 → 必须红；sharedDefaults 不误伤；逃逸标记只放行同一行
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/SettingsStore.swift",
               RED_SINGLETONS)
        _write(root, "ios-v3/App/PartialEscape.swift", RED_PARTIAL_ESCAPE)
        code, out = _run(root)
        if code != 1:
            failures.append(f"违规样本没红：exit={code}\n{out[:800]}")
        else:
            for needle in ("SettingsStore.swift:4: [G05]", "SettingsStore.swift:5: [G05]",
                           "SettingsStore.swift:6: [G05]", "SettingsStore.swift:7: [G05]",
                           "SettingsStore.swift:8: [G05]", "SettingsStore.swift:10: [G05]"):
                if needle not in out:
                    failures.append(f"违规样本没抓到 {needle}\n{out[:800]}")
            if "SettingsStore.swift:9: [G05]" in out:
                failures.append(f"sharedDefaults 被误伤（第 9 行不该红）\n{out[:800]}")
            if "PartialEscape.swift:5: [G05]" not in out:
                failures.append(f"同行标记只该放行一行，第 5 行仍应红\n{out[:800]}")
            if "PartialEscape.swift:4: [G05]" in out:
                failures.append(f"同行标记没放行第 4 行\n{out[:800]}")
            for word in ("shared", "instance", "class var", "NFR-ARCH-013"):
                if word not in out:
                    failures.append(f"违规消息没点出 {word}\n{out[:800]}")

    # 2) 文件级可写全局 → 必须红；类型内部 var 不误伤
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/App/Globals.swift", RED_TOP_LEVEL_VAR)
        code, out = _run(root)
        if code != 1:
            failures.append(f"文件级 var 没红：exit={code}\n{out[:800]}")
        else:
            if "Globals.swift:3: [G05]" not in out:
                failures.append(f"文件级 var 没抓到第 3 行\n{out[:800]}")
            if "文件级可写全局" not in out:
                failures.append(f"违规消息没说清是文件级可写全局\n{out[:800]}")
            if "Globals.swift:6: [G05]" in out:
                failures.append(f"类型内部 var 被误伤（第 6 行不该红）\n{out[:800]}")

    # 3) 注入式写法 + 普通 static let 常量 → 必须绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/App/AppContainer.swift", GREEN_INJECTED)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZUI/Formatters.swift", GREEN_INJECTED)
        code, out = _run(root)
        if code != 0:
            failures.append(f"合规样本没绿：exit={code}\n{out[:800]}")

    # 4) 逃逸标记 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/App/LegacySettings.swift", GREEN_ESCAPED)
        code, out = _run(root)
        if code != 0:
            failures.append(f"逃逸标记没生效：exit={code}\n{out[:800]}")

    # 5) 注释 / 字符串里的写法 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Notes.swift",
               GREEN_COMMENT_AND_STRING)
        code, out = _run(root)
        if code != 0:
            failures.append(f"注释/字符串被误判：exit={code}\n{out[:800]}")

    # 6) Widget / Tests 不在范围 → 绿
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/Widget/JZWidgets.swift", RED_OUT_OF_SCOPE)
        _write(root, "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/SettingsTests.swift",
               RED_OUT_OF_SCOPE)
        code, out = _run(root)
        if code != 0:
            failures.append(f"扫描范围跑出了 Sources/App：exit={code}\n{out[:800]}")

    if failures:
        print("❌ G05 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G05 考试全过（shared/instance/class var/private(set)/文件级 var 红 / "
          "注入写法·普通常量 绿 / 注释与字符串 绿 / Widget·Tests 越界绿 / 逃逸标记绿且只放行同行）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
