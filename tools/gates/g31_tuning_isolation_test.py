#!/usr/bin/env python3
"""G31 的考试：开关扩散/入口漏 guard/正式态不关 → 必须红；测试包态与正式态正确 → 必须绿。

用法：python tools/gates/g31_tuning_isolation_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g31_tuning_isolation.py")
PKG = "ios-v3/Packages/JZMusicUI/Package.swift"
CORE_PKG = "ios-v3/Packages/JZCoreKit/Package.swift"
TOPBAR = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerTopBar.swift"
PLAYER = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift"
STORE = "ios-v3/Packages/JZMusicUI/Sources/JZUI/TuningStore.swift"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
VERSION = "ios-v3/App/Version.xcconfig"
APP = "ios-v3/App/JZMusicApp.swift"

PKG_TEST = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "JZMusicUI", targets: [
    .target(name: "JZUI", dependencies: [], swiftSettings: [
        .define("JZ_UI_TUNING"),
    ]),
    .target(name: "JZFeatures", dependencies: ["JZUI"], swiftSettings: [
        .define("JZ_UI_TUNING"),
    ]),
])
"""
PKG_PROD = PKG_TEST.replace('        .define("JZ_UI_TUNING"),\n', "")

TOPBAR_OK = """import SwiftUI
struct PlayerTopBar: View {
    // 标识：`player.tuning` 只在测试包出现
    @ViewBuilder private var tuningButton: some View {
        #if JZ_UI_TUNING
        if UITuningStore.isEnabled {
            Button("调参") {}
                .accessibilityIdentifier("player.tuning")
        }
        #else
        EmptyView()
        #endif
    }
}
"""

PLAYER_OK = """import SwiftUI
struct PlayerScreen: View {
    @ViewBuilder private var tuningOverlay: some View {
        #if JZ_UI_TUNING
        if isTuning {
            PlayerTuningOverlay(showsLyrics: $showsLyrics, model: model, favorites: favorites)
        }
        #else
        EmptyView()
        #endif
    }
}
"""

STORE_OK = """import Foundation
@MainActor @Observable final class UITuningStore {
    public static var isEnabled: Bool {
        #if JZ_UI_TUNING
        return true
        #else
        return false
        #endif
    }
    public func scheduleSave() {
        #if JZ_UI_TUNING
        saveTask = Task { await saveNow() }
        #endif
    }
    public func saveNow() {
        #if JZ_UI_TUNING
        let ok = persistence?.saveTuningData(data)
        #endif
    }
    private func loadIfNeeded() {
        #if JZ_UI_TUNING
        let data = persistence?.loadTuningData()
        #endif
    }
}
"""


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _fixture(root: Path, pkg: str = PKG_TEST) -> None:
    _write(root, PKG, pkg)
    _write(root, CORE_PKG, 'let package = Package(name: "JZCoreKit", targets: [])\n')
    _write(root, TOPBAR, TOPBAR_OK)
    _write(root, PLAYER, PLAYER_OK)
    _write(root, STORE, STORE_OK)
    _write(root, PBXPROJ, "/* pbxproj */\n")
    _write(root, VERSION, "MARKETING_VERSION = 2.5.1\n")
    _write(root, APP, "import SwiftUI\nstruct JZMusicApp {}\n")


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run([sys.executable, str(GATE), "--root", str(root)],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


def _case(name: str, mutate, expect_red: bool) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _fixture(root)
        mutate(root)
        code, out = _run(root)
        if expect_red and code == 0:
            raise SystemExit(f"✘ {name}：应红但绿了\n{out}")
        if not expect_red and code != 0:
            raise SystemExit(f"✘ {name}：应绿但红了\n{out}")


def main() -> int:
    _case("测试包态（2 个 define + 全部 guard）", lambda r: None, False)
    _case("正式态（0 个 define）", lambda r: _write(r, PKG, PKG_PROD), False)

    def one_define(r: Path) -> None:
        _write(r, PKG, PKG_PROD.replace(
            '.target(name: "JZUI", dependencies: [], swiftSettings: [\n    ]),',
            '.target(name: "JZUI", dependencies: [], swiftSettings: [\n        .define("JZ_UI_TUNING"),\n    ]),'))

    _case("只开 1 个 target", one_define, True)
    _case("其它包也定义开关", lambda r: _write(r, CORE_PKG, 'let x = "JZ_UI_TUNING"\n'), True)
    _case("xcconfig 设置开关", lambda r: _write(r, VERSION, "MARKETING_VERSION = 2.5.1\nSWIFT_ACTIVE_COMPILATION_CONDITIONS = JZ_UI_TUNING\n"), True)
    _case("pbxproj 设置开关", lambda r: _write(r, PBXPROJ, "JZ_UI_TUNING = 1;\n"), True)
    _case("App 源码引用开关", lambda r: _write(r, APP, '#if JZ_UI_TUNING\n#endif\n'), True)
    _case("入口漏 guard", lambda r: _write(r, TOPBAR, TOPBAR_OK.replace(
        "        #else\n        EmptyView()\n        #endif\n", "        #endif\n        Button(\"漏\") {}.accessibilityIdentifier(\"player.tuning\")\n")), True)
    _case("面板漏 guard", lambda r: _write(r, PLAYER, PLAYER_OK.replace(
        "        #else\n        EmptyView()\n        #endif\n", "        #endif\n        Text(\"x\")\n        // PlayerTuningOverlay\n") + "\nlet leak = PlayerTuningOverlay.self\n"), True)
    _case("isEnabled 恒 true", lambda r: _write(r, STORE, STORE_OK.replace(
        "        #if JZ_UI_TUNING\n        return true\n        #else\n        return false\n        #endif\n",
        "        return true\n")), True)
    _case("saveNow 未包 flag", lambda r: _write(r, STORE, STORE_OK.replace(
        "    public func saveNow() {\n        #if JZ_UI_TUNING\n        let ok = persistence?.saveTuningData(data)\n        #endif\n    }",
        "    public func saveNow() {\n        let ok = persistence?.saveTuningData(data)\n    }")), True)
    print("✅ G31 考试通过：开关扩散/入口漏 guard/正式态不关都红；测试包态与正式态正确都绿")
    return 0


if __name__ == "__main__":
    sys.exit(main())
