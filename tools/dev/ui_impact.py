#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""改动文件 → 受影响 UI 测试类（环一 ui-targeted 的唯一口径）。

用法：
  git diff --name-only BASE HEAD | python3 tools/dev/ui_impact.py --from-stdin
  python3 tools/dev/ui_impact.py --files ios-v3/.../DownloadsScreen.swift
  python3 tools/dev/ui_impact.py --selftest

输出（单行）：
  ALL    = 跑全部 UI 类（共享层 / 工程文件 / 未知文件，保守扩大）
  NONE   = 不需要跑 UI（改动不涉及 ios-v3）
  其余   = 空格分隔的 UI 测试类名（只跑这些类）

规则（保守优先，不确定就 ALL）：
  - 任意一行 `__FORCE_ALL__` → ALL
  - ios-v3/UITests/<File>.swift → 该文件声明的 XCTestCase 类；无类声明的 helper → ALL
  - ios-v3/Packages/JZMusicUI/Sources/JZFeatures/<Area>/ → 区域映射（AREA_TESTS）
  - JZCoreKit / JZMusicAdapters / JZUI / JZFeatures 的其它区域（Shell、Cover 等）→ ALL
  - ios-v3/App/**、ios-v3/JZMusicHelper.xcodeproj/**、其它 ios-v3 包 → ALL
  - ios-v3/Widget/** → SystemSurfaceUITests
  - 其它 ios-v3 文件 → ALL
  - 非 ios-v3 文件 → 忽略
"""
import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
UITESTS_DIR = os.path.join(ROOT, "ios-v3", "UITests")

ALL = "ALL"
NONE = "NONE"
FORCE = "__FORCE_ALL__"

# 区域 → 该区域改动影响的 UI 测试类。
AREA_TESTS = {
    "Discover": ["DiscoverUITests"],
    "Download": ["DownloadsUITests", "ImportMetadataUITests"],
    "Library": ["FavoritesUITests", "FavoritesScrollMemoryUITests"],
    "Player": ["PlayerUITests", "HeartbeatUITests", "TuningUITests"],
    "Recognize": ["RecognizeUITests"],
    "Search": ["SearchFocusUITests"],
    "Settings": ["SettingsUITests"],
    "Sleep": ["SleepUITests"],
}

CLASS_RE = re.compile(r"^\s*final\s+class\s+(\w+)\s*:\s*XCTestCase\b", re.M)


def classes_by_file(uiteests_dir=UITESTS_DIR):
    """{相对路径: [类名]}；只列出含 XCTestCase 类的文件。"""
    out = {}
    if not os.path.isdir(uiteests_dir):
        return out
    for name in sorted(os.listdir(uiteests_dir)):
        if not name.endswith(".swift"):
            continue
        path = os.path.join(uiteests_dir, name)
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        classes = CLASS_RE.findall(text)
        rel = "ios-v3/UITests/" + name
        out[rel] = classes
    return out


def _file_classes(rel, mapping):
    if rel in mapping:
        return mapping[rel]
    base = os.path.basename(rel)
    for k, v in mapping.items():
        if os.path.basename(k) == base:
            return v
    return []


def impact(files, mapping=None):
    mapping = classes_by_file() if mapping is None else mapping
    selected = set()
    for raw in files:
        f = (raw or "").strip().replace("\\", "/")
        if not f or f.startswith("#"):
            continue
        if f == FORCE:
            return ALL
        if f.startswith("./"):
            f = f[2:]
        if not f.startswith("ios-v3/"):
            continue
        if f.startswith("ios-v3/UITests/"):
            classes = _file_classes(f, mapping)
            if classes:
                selected.update(classes)
            else:
                return ALL  # helper 文件：不知道影响谁，保守全跑
            continue
        m = re.match(r"^ios-v3/Packages/JZMusicUI/Sources/JZFeatures/([^/]+)/", f)
        if m:
            area = m.group(1)
            if area in AREA_TESTS:
                selected.update(AREA_TESTS[area])
            else:
                return ALL  # Shell / Cover 等共享区
            continue
        if f.startswith("ios-v3/Widget/"):
            selected.add("SystemSurfaceUITests")
            continue
        # JZCoreKit / JZMusicAdapters / JZUI / App / xcodeproj / 其它 ios-v3 文件 → 保守 ALL
        return ALL
    if not selected:
        return NONE
    return " ".join(sorted(selected))


def selftest():
    mapping = {
        "ios-v3/UITests/DiscoverUITests.swift": ["DiscoverUITests"],
        "ios-v3/UITests/DownloadsUITests.swift": ["DownloadsUITests"],
        "ios-v3/UITests/FavoritesUITests.swift": ["FavoritesUITests", "FavoritesScrollMemoryUITests"],
        "ios-v3/UITests/Support.swift": [],
    }
    cases = [
        (["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/DiscoverHome.swift"], "DiscoverUITests"),
        (["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift"],
         "DownloadsUITests ImportMetadataUITests"),
        (["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
          "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/SearchScreen.swift"],
         "DownloadsUITests ImportMetadataUITests SearchFocusUITests"),
        (["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/PlaybackEngine.swift"], "ALL"),
        (["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"], "ALL"),
        (["ios-v3/App/JZMusicApp.swift"], "ALL"),
        (["ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"], "ALL"),
        (["ios-v3/Widget/JZWidgets.swift"], "SystemSurfaceUITests"),
        (["ios-v3/UITests/DiscoverUITests.swift"], "DiscoverUITests"),
        (["ios-v3/UITests/Support.swift"], "ALL"),
        (["ios-v3/NewArea/Foo.swift"], "ALL"),
        (["docs/dev/WORKFLOW.md", "README.md"], "NONE"),
        ([FORCE], "ALL"),
        ([], "NONE"),
    ]
    for files, want in cases:
        got = impact(files, mapping)
        assert got == want, (files, got, want)
    # 真实仓库映射可解析
    real = classes_by_file()
    assert "ios-v3/UITests/DiscoverUITests.swift" in real
    assert "DiscoverUITests" in real["ios-v3/UITests/DiscoverUITests.swift"]
    print("ui_impact selftest: PASS (%d cases, %d test files)" % (len(cases), len(real)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--files", nargs="*", default=None)
    ap.add_argument("--from-stdin", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        selftest()
        return 0
    files = []
    if args.from_stdin:
        files.extend(sys.stdin.read().splitlines())
    if args.files:
        files.extend(args.files)
    print(impact(files))
    return 0


if __name__ == "__main__":
    sys.exit(main())
