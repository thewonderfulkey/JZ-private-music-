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

LAUNCH_SB = """<?xml version="1.0" encoding="UTF-8"?>
<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" targetRuntime="iOS.CocoaTouch" launchScreen="YES" initialViewController="a">
    <scenes>
        <view key="view" id="v">
            <color key="backgroundColor" name="LaunchPaper"/>
        </view>
    </scenes>
</document>
"""

TOKENS_DEF = """import SwiftUI
enum Tokens {
    enum Palette {
        static let splashPaper = Color("LaunchPaper")
    }
}
"""

SPLASH_DEF = """import SwiftUI
struct SplashView: View {
    var body: some View { Tokens.Palette.splashPaper }
}
"""

SUGGEST_OK = """import SwiftUI
struct SearchView: View {
    var body: some View {
        panel.transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
    }
}
"""

COLORSET_FIXED = """{
  "colors": [
    {"color": {"color-space": "srgb", "components": {"alpha": "1.000", "blue": "0.953", "green": "0.973", "red": "0.980"}}, "idiom": "universal"}
  ],
  "info": {"author": "xcode", "version": 1}
}
"""

COLORSET_DYNAMIC = """{
  "colors": [
    {"color": {"color-space": "srgb", "components": {"alpha": "1.000", "blue": "0.953", "green": "0.973", "red": "0.980"}}, "idiom": "universal"},
    {"appearances": [{"appearance": "luminosity", "value": "dark"}],
     "color": {"color-space": "srgb", "components": {"alpha": "1.000", "blue": "0.043", "green": "0.051", "red": "0.055"}}, "idiom": "universal"}
  ],
  "info": {"author": "xcode", "version": 1}
}
"""

LAUNCH_SB_IMAGE = """<?xml version="1.0" encoding="UTF-8"?>
<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" targetRuntime="iOS.CocoaTouch" launchScreen="YES" initialViewController="a">
    <scenes>
        <view key="view" id="v">
            <color key="backgroundColor" name="LaunchPaper"/>
            <imageView image="LaunchMarkSolid" id="m"/>
        </view>
    </scenes>
</document>
"""

MARK_SINGLE = """{
  "images": [
    {"filename": "LaunchMarkSolid.png", "idiom": "universal", "scale": "1x"}
  ],
  "info": {"author": "xcode", "version": 1}
}
"""

MARK_DYNAMIC = """{
  "images": [
    {"filename": "LaunchMarkSolid.png", "idiom": "universal", "scale": "1x"},
    {"appearances": [{"appearance": "luminosity", "value": "dark"}],
     "filename": "LaunchMarkSolid-dark.png", "idiom": "universal", "scale": "1x"}
  ],
  "info": {"author": "xcode", "version": 1}
}
"""

BILI_ANIMATED = """import SwiftUI
struct BiliChartView: View {
    private func load(kind: Int) async {
        let items = try? await fetch(kind)
        withAnimation(.easeInOut) { self.items = items ?? [] }
    }
}
"""

BILI_PLAIN = """import SwiftUI
struct BiliChartView: View {
    private func load(kind: Int) async {
        let items = try? await fetch(kind)
        self.items = items ?? []
    }
}
"""

BILI_RESOLVED_DISPLAY = """import SwiftUI
struct BiliChartView: View {
    private func load(kind: Int) async {
        self.items = []
    }
    private func displayCover(_ item: Item) -> String {
        resolved[item.id]?.picURL ?? item.cover
    }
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

    # 5) 启动图用了带 appearance 变体的颜色 → 必须红（R5：浅色主题会先黑再白）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_DYNAMIC)
        code, out = run_gate(root)
        if code != 1 or "R5" not in out:
            failures.append(f"R5 没拦住：exit={code}\n{out[:500]}")

    # 6) 启动图/开屏同色且固定 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R5 合规样本没绿：exit={code}\n{out[:500]}")

    # 7) 联想面板从屏幕顶滑下来 → 必须红（R6）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift",
              "import SwiftUI\nstruct SearchView: View {\n    var body: some View {\n"
              "        panel.transition(.opacity.combined(with: .move(edge: .top)))\n"
              "    }\n}\n")
        write(root, "LaunchScreen.storyboard", LAUNCH_SB)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        code, out = run_gate(root)
        if code != 1 or "R6" not in out:
            failures.append(f"R6 没拦住：exit={code}\n{out[:500]}")

    # 8) 启动图的图带深/浅两套 → 必须红（R7：白 logo / 黑 logo 各走各的）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_DYNAMIC)
        code, out = run_gate(root)
        if code != 1 or "R7" not in out:
            failures.append(f"R7 没拦住：exit={code}\n{out[:500]}")

    # 9) 启动图的图只有一套 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R7 合规样本没绿：exit={code}\n{out[:500]}")

    # 10) 首屏数据套 withAnimation → 必须红（R8：会被看成"列表往下滑一下"）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_ANIMATED)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 1 or "R8" not in out:
            failures.append(f"R8 没拦住：exit={code}\n{out[:500]}")

    # 11) 榜单行用解析结果覆盖封面 → 必须红（R9：点一下封面就变了）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_RESOLVED_DISPLAY)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 1 or "R9" not in out:
            failures.append(f"R9 没拦住：exit={code}\n{out[:500]}")

    if failures:
        print("❌ 闸的考试没过：")
        for f in failures:
            print("   · " + f.splitlines()[0])
            for line in f.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ 闸的考试全过（R4 违规红 / R4 合规绿 / 逃逸口放行 / R1 拦截 / "
          "R5 变色红·固定绿 / R6 拦 / R7 双变体红·单套绿 / R8 拦 / R9 拦）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
