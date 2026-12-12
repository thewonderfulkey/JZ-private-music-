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

# R19/R20 的合规片段：两个结构都得在同一个文件里，闸的锚点才都在。
HEADER_SEARCH_OK = (
    "struct SongHeaderSearch: View {\n"
    "    var body: some View {\n"
    "        Text(metaText ?? \" \")\n"
    "            .opacity(metaText == nil ? 0 : 1)\n"
    "    }\n"
    "}\n"
)

LIST_SEARCH_OK = (
    "import SwiftUI\n"
    "struct ListSearchField: View {\n"
    "    var body: some View {\n"
    "        Button(\"x\") { state.clear() }\n"
    "            .opacity(state.typed.isEmpty ? 0 : 1)\n"
    "            .disabled(state.typed.isEmpty)\n"
    "    }\n"
    "}\n"
)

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

    # 12) 默认参数值在两个文件各写一遍 → 必须红（2026-12-11 加：`timeout: TimeInterval = 15`
    #     这种写法以前完全逃过 R4，APIClient 自己就抄了 6 份 15）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "func a(timeout: TimeInterval = 5) async {}\n")
        write(root, "Services/B.swift", "func b(timeout: TimeInterval = 5) async {}\n")
        code, out = run_gate(root)
        if code != 1 or "R4" not in out:
            failures.append(f"R4 默认参数样本没红：exit={code}\n{out[:500]}")

    # 13) 非 static 的实例常量在两个文件各写一遍 → 必须红
    #     （`private let timeout: TimeInterval = 5`，CoverResolver 抄了 5 份）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "final class A { let timeout: TimeInterval = 5 }\n")
        write(root, "Services/B.swift", "final class B { let timeout: TimeInterval = 5 }\n")
        code, out = run_gate(root)
        if code != 1 or "R4" not in out:
            failures.append(f"R4 实例常量样本没红：exit={code}\n{out[:500]}")

    # 14) 定义文件自己写死同一个值 → 必须红（以前 APIClient.swift 被整个跳过，
    #     于是"唯一入口"自己可以有 6 个第二真值源）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/APIClient.swift",
              CONST_DEF + "func fetch(timeout: TimeInterval = 8) async {}\n")
        write(root, "Services/A.swift", "func a(timeout: TimeInterval = 8) async {}\n")
        code, out = run_gate(root)
        if code != 1 or "R4" not in out:
            failures.append(f"R4 定义文件自己重复没红：exit={code}\n{out[:500]}")

    # 15) 全部引用 NetTimeouts → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/A.swift", "func a(timeout: TimeInterval = NetTimeouts.standard) async {}\n")
        write(root, "Services/B.swift", "final class B { let timeout: TimeInterval = NetTimeouts.standard }\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R4 统一引用样本没绿：exit={code}\n{out[:500]}")

    # 16) 诊断读数参与产品判断（`hadLongGap`）→ 必须红
    #     （2026-12-11：DownloadsTabView 曾拿"刚才卡过没有"决定要不要继续铺行）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/DownloadsTabView.swift",
              "func fillStep() {\n    guard visibleLimit < target, !PerfProbe.hadLongGap else { return }\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R10" not in out:
            failures.append(f"R10 没拦住：exit={code}\n{out[:500]}")

    # 17) 启动入口用固定延时排序 → 必须红（R11：收藏回填曾经 sleep 3s + 服务里再 5s，
    #     每次启动只补 3 首，300 首没指纹的收藏要 100 次启动才补齐）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "JZMusicHelperApp.swift",
              "import SwiftUI\nstruct JZMusicHelperApp {\n    init() {\n"
              "        Task { try? await Task.sleep(nanoseconds: 3_000_000_000) }\n"
              "    }\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R11" not in out:
            failures.append(f"R11 没拦住：exit={code}\n{out[:500]}")

    # 18) 启动等 LaunchGate 的真信号 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "JZMusicHelperApp.swift",
              "import SwiftUI\nstruct JZMusicHelperApp {\n    init() {\n"
              "        Task { await LaunchGate.shared.waitForSplash() }\n"
              "    }\n}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R11 合规样本没绿：exit={code}\n{out[:500]}")

    # 19) 页面里直接调 QueueScope.pair → 必须红（R1c：pair 会安静退成单曲队列，
    #     闸以前只认 playSingle( 这个名字）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SomeView.swift",
              "func go() {\n    let scope = QueueScope.pair(songs, tapped: song)\n"
              "    play(queue: scope.songs, startAt: scope.index)\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R1c" not in out:
            failures.append(f"R1c 没拦住：exit={code}\n{out[:500]}")

    # 20) 页面里自己拼播放队列 → 必须红（R1d：16 个列表页各写一遍，口径各不相同）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SomeView.swift",
              "func go() {\n    player.play(queue: songs, startAt: 0)\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R1d" not in out:
            failures.append(f"R1d 没拦住：exit={code}\n{out[:500]}")

    # 21) 页面只调 SongListPlay、pair 只在入口里出现 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/SongListPlay.swift",
              "enum SongListPlay {\n"
              "    static func play(_ list: [Song], tapped: Song) -> Bool {\n"
              "        guard let scope = QueueScope.pair(list, tapped: tapped) else { return false }\n"
              "        play(queue: scope.songs, startAt: scope.index)\n"
              "        return true\n    }\n}\n")
        write(root, "Views/SomeView.swift",
              "func go() {\n    _ = SongListPlay.play(songs, tapped: song)\n}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R1c/R1d 合规样本没绿：exit={code}\n{out[:500]}")

    # 22) 两条起播入口各抄一遍状态重置 → 必须红（R12：车载续播走带进度那条，
    #     下次加一个必须重置的状态，改一处忘一处就带脏状态起播）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/AudioPlayer.swift",
              "final class PlayerEngine {\n"
              "    func play(queue songs: [Song], startAt start: Int) {\n"
              "        heartbeat.trackEnded(listened: preciseTime, completed: false)\n"
              "        queue = songs\n    }\n"
              "    func play(queue songs: [Song], startAt start: Int, positionSeconds: Double) {\n"
              "        heartbeat.trackEnded(listened: preciseTime, completed: false)\n"
              "        queue = songs\n    }\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R12" not in out:
            failures.append(f"R12 没拦住：exit={code}\n{out[:500]}")

    # 23) 两个入口只转调、共用唯一实现 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/AudioPlayer.swift",
              "final class PlayerEngine {\n"
              "    func play(queue songs: [Song], startAt start: Int) {\n"
              "        play(queue: songs, startAt: start, resumeAt: nil)\n    }\n"
              "    func play(queue songs: [Song], startAt start: Int, positionSeconds: Double) {\n"
              "        play(queue: songs, startAt: start, resumeAt: positionSeconds)\n    }\n"
              "    private func play(queue songs: [Song], startAt start: Int, resumeAt: Double?) {\n"
              "        queue = songs\n    }\n}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R12 合规样本没绿：exit={code}\n{out[:500]}")

    # 24) 页面里自己改 UIKit 滚动策略 → 必须红（R13：以前每个 SongRow 挂一个 1×1 view
    #     去改 delaysContentTouches，长列表里每行一次父链遍历）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SomeView.swift",
              "func fix(_ scroll: UIScrollView) {\n"
              "    scroll.delaysContentTouches = false\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R13" not in out:
            failures.append(f"R13 没拦住：exit={code}\n{out[:500]}")

    # 25) 策略只在唯一入口设置、页面用原生键盘收起 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/ScrollTouchPolicy.swift",
              "enum ScrollTouchPolicy {\n"
              "    static func apply(_ scroll: UIScrollView) {\n"
              "        if scroll.delaysContentTouches { scroll.delaysContentTouches = false }\n"
              "    }\n}\n")
        write(root, "Views/SomeView.swift",
              "func list() -> some View {\n"
              "    List {}.scrollDismissesKeyboard(.interactively)\n}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R13 合规样本没绿：exit={code}\n{out[:500]}")

    # 26) Tab 预热用睡眠串 → 必须红（R14：2.5 秒后把 5 个页面的 .task 一起点火）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/RootTabView.swift",
              "struct RootTabView: View {\n    var body: some View {\n"
              "        tabPages.task {\n"
              "            try? await Task.sleep(nanoseconds: 2_500_000_000)\n"
              "            visited.insert(.favorites)\n        }\n    }\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R14" not in out:
            failures.append(f"R14 没拦住（睡眠预热）：exit={code}\n{out[:500]}")

    # 27) 假造 visited（不动睡眠也逃不掉）→ 必须红
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/RootTabView.swift",
              "struct RootTabView: View {\n"
              "    func prewarm() {\n"
              "        visited.insert(.favorites)\n"
              "        visited.insert(.recognize)\n"
              "        visited.insert(.downloads)\n"
              "    }\n"
              "    func appear() { visited.insert(router.tab) }\n}\n")
        code, out = run_gate(root)
        if code != 1 or "R14" not in out:
            failures.append(f"R14 没拦住（假 visited）：exit={code}\n{out[:500]}")

    # 28) 只有「首次挂载 + 切页」两处插入 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/RootTabView.swift",
              "struct RootTabView: View {\n"
              "    func appear() { visited.insert(router.tab) }\n"
              "    func reveal(_ tab: Tab) { visited.insert(tab) }\n}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R14 合规样本没绿：exit={code}\n{out[:500]}")

    # 29) DownloadManager 缓存裸访问 → 必须红（R15：并发写坏 Swift Dictionary 的崩溃根因）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/DownloadManager.swift",
              "final class DownloadManager {\n"
              "    private var localFileCache: [String: String] = [:]\n"
              "    func a() { localFileCache[\"a\"] = \"b\" }\n"
              "    func b() { localFileCache[\"c\"] = \"d\" }\n"
              "    func c() { localFileCache[\"e\"] = \"f\" }\n"
              "    func d() { localFileCache[\"g\"] = \"h\" }\n"
              "    func e() { localFileCache[\"i\"] = \"j\"] }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 1 or "R15" not in out:
            failures.append(f"R15 没拦住（缓存裸访问）：exit={code}\n{out[:500]}")

    # 30) 缓存访问全在访问器里、且访问器成对加锁 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/DownloadManager.swift",
              "final class DownloadManager {\n"
              "    private var localFileCache: [String: String] = [:]\n"
              "    private var localCoverCache: [String: String] = [:]\n"
              "    private let localCacheLock = NSLock()\n"
              "    private func cachedLocalFile(_ id: String) -> String? { localCacheLock.lock(); defer { localCacheLock.unlock() }; return localFileCache[id] }\n"
              "    private func setLocalFile(_ id: String, _ v: String) { localCacheLock.lock(); defer { localCacheLock.unlock() }; localFileCache[id] = v }\n"
              "    private func removeLocalFile(_ id: String) { localCacheLock.lock(); defer { localCacheLock.unlock() }; localFileCache.removeValue(forKey: id) }\n"
              "    private func cachedLocalCover(_ id: String) -> String? { localCacheLock.lock(); defer { localCacheLock.unlock() }; return localCoverCache[id] }\n"
              "    private func setLocalCover(_ id: String, _ v: String) { localCacheLock.lock(); defer { localCacheLock.unlock() }; localCoverCache[id] = v }\n"
              "    private func removeLocalCover(_ id: String) { localCacheLock.lock(); defer { localCacheLock.unlock() }; localCoverCache.removeValue(forKey: id) }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R15 合规样本没绿：exit={code}\n{out[:500]}")

    # 31) 访问器在、但没有锁 → 必须红（只有方法没有锁，等于裸访问）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/DownloadManager.swift",
              "final class DownloadManager {\n"
              "    private var localFileCache: [String: String] = [:]\n"
              "    private func cachedLocalFile(_ id: String) -> String? { localFileCache[id] }\n"
              "    private func setLocalFile(_ id: String, _ v: String) { localFileCache[id] = v }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 1 or "R15" not in out:
            failures.append(f"R15 没拦住（访问器无锁）：exit={code}\n{out[:500]}")

    # 32) 联想面板用 .immediately 收键盘 → 必须红（R16：刚敲一个字母键盘就没了）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift",
              "struct SearchView { func f() { panel.scrollDismissesKeyboard(.immediately) } }\n")
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 1 or "R16" not in out:
            failures.append(f"R16 没拦住（联想面板立即收键盘）：exit={code}\n{out[:500]}")

    # 33) B 站播放没把展示字段覆盖成榜单行 → 必须红（R17：播放页封面和行不一致）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "Services/BiliChart.swift",
              "enum BiliSongResolver { static func song() { BiliChartResolveCache.shared.store(resolved, for: id) } }\n")
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 1 or "R17" not in out:
            failures.append(f"R17 没拦住（B 站展示身份不同源）：exit={code}\n{out[:500]}")

    # 34) 无源处理没走唯一策略 → 必须红（R18：用户点的歌被自动跳过）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "Services/AudioPlayer.swift",
              "func handleNoSource() { advanceAfterFailure() }\n")
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 1 or "R18" not in out:
            failures.append(f"R18 没拦住（无源直接跳歌）：exit={code}\n{out[:500]}")

    # 35) 三条都合规 → 必须绿
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/Tokens.swift", TOKENS_DEF)
        write(root, "Views/SplashView.swift", SPLASH_DEF)
        write(root, "Views/SearchTabView.swift", SUGGEST_OK)
        write(root, "Views/BiliChartView.swift", BILI_PLAIN)
        write(root, "Services/BiliChart.swift",
              "enum BiliSongResolver { static func displayIdentity() {} }\n")
        write(root, "Services/AudioPlayer.swift",
              "func play(queue songs: [Song], startAt start: Int) { "
              "play(queue: songs, startAt: start, resumeAt: nil) }\n"
              "func play(queue songs: [Song], startAt start: Int, positionSeconds: Double) { "
              "play(queue: songs, startAt: start, resumeAt: positionSeconds) }\n"
              "private func play(queue songs: [Song], startAt start: Int, resumeAt: Double?) { }\n"
              "func handleNoSource() { _ = PlaybackRules.shouldAdvanceAfterFailure(); "
              "_ = PlaybackSourceSanity.isPlausible() }\n")
        write(root, "LaunchScreen.storyboard", LAUNCH_SB_IMAGE)
        write(root, "Assets.xcassets/LaunchPaper.colorset/Contents.json", COLORSET_FIXED)
        write(root, "Assets.xcassets/LaunchMarkSolid.imageset/Contents.json", MARK_SINGLE)
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R16/R17/R18 合规样本没绿：exit={code}\n{out[:500]}")

    # 36) 清除按钮条件插入（首个字符时重建 TextField）→ 必须红（R19）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SongListHeader.swift",
              "import SwiftUI\n"
              "struct ListSearchField: View {\n"
              "    var body: some View {\n"
              "        HStack {\n"
              "            TextField(\"q\", text: $state.typed)\n"
              "            if !state.typed.isEmpty {\n"
              "                Button(\"x\") { state.clear() }\n"
              "                    .transition(.scale(scale: 0.6).combined(with: .opacity))\n"
              "            }\n"
              "        }\n"
              "    }\n"
              "}\n"
              + HEADER_SEARCH_OK)
        code, out = run_gate(root)
        if code != 1 or "R19" not in out:
            failures.append(f"R19 没拦住（清除按钮条件插入）：exit={code}\n{out[:500]}")

    # 37) 清除按钮常驻、只用透明度 → 必须绿（R19）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SongListHeader.swift",
              "import SwiftUI\n"
              "struct ListSearchField: View {\n"
              "    var body: some View {\n"
              "        HStack {\n"
              "            TextField(\"q\", text: $state.typed)\n"
              "            Button(\"x\") { state.clear() }\n"
              "                .opacity(state.typed.isEmpty ? 0 : 1)\n"
              "                .disabled(state.typed.isEmpty)\n"
              "        }\n"
              "    }\n"
              "}\n"
              + HEADER_SEARCH_OK)
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R19 合规样本没绿：exit={code}\n{out[:500]}")

    # 38) 段头搜索区的计数行条件插入 → 必须红（R20：首字符时 List 段头重建，焦点丢）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SongListHeader.swift",
              LIST_SEARCH_OK
              + "struct SongHeaderSearch: View {\n"
              "    var body: some View {\n"
              "        VStack {\n"
              "            ListSearchField(state: $search)\n"
              "            if let text = metaText {\n"
              "                Text(text)\n"
              "            }\n"
              "        }\n"
              "    }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 1 or "R20" not in out:
            failures.append(f"R20 没拦住（计数行条件插入）：exit={code}\n{out[:500]}")

    # 39) 计数行常驻、只用透明度 → 必须绿（R20）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SongListHeader.swift",
              LIST_SEARCH_OK
              + "struct SongHeaderSearch: View {\n"
              "    var body: some View {\n"
              "        VStack {\n"
              "            ListSearchField(state: $search)\n"
              "            Text(metaText ?? \" \")\n"
              "                .opacity(metaText == nil ? 0 : 1)\n"
              "        }\n"
              "    }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R20 合规样本没绿：exit={code}\n{out[:500]}")

    # 40) 计数行用条件高度 → 必须红（R20：段头高度一变，List 重配段头，焦点照样丢）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Views/SongListHeader.swift",
              LIST_SEARCH_OK
              + "struct SongHeaderSearch: View {\n"
              "    var body: some View {\n"
              "        VStack {\n"
              "            ListSearchField(state: $search)\n"
              "            Text(metaText ?? \" \")\n"
              "                .opacity(metaText == nil ? 0 : 1)\n"
              "                .frame(height: metaText == nil ? 0 : nil)\n"
              "        }\n"
              "    }\n"
              "}\n")
        code, out = run_gate(root)
        if code != 1 or "R20" not in out:
            failures.append(f"R20 没拦住（计数行条件高度）：exit={code}\n{out[:500]}")

    # 41) 白名单外的文件写内联超时 → 必须红（R22：R4 看不见的那种写法）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/NewSource.swift",
              "func f() { _ = APIClient.shared.getJSON(u, timeout: 9) }\n")
        code, out = run_gate(root)
        if code != 1 or "R22" not in out:
            failures.append(f"R22 没拦住（白名单外写内联超时）：exit={code}\n{out[:500]}")

    # 42) 白名单适配器里的内联超时 → 必须绿（R22：每个源自己的等待预算）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        write(root, "Services/SourceAdapters.swift",
              "func f() { _ = APIClient.shared.getJSON(u, timeout: 12) }\n")
        code, out = run_gate(root)
        if code != 0:
            failures.append(f"R22 合规样本没绿：exit={code}\n{out[:500]}")

    # 43) 内联超时总数超过上限 → 必须红（R22：只许降不许涨）
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        write(root, "Services/APIClient.swift", CONST_DEF)
        lines = "func f() {\n"
        for i in range(40):
            lines += f"    _ = APIClient.shared.getJSON(u, timeout: {i + 1})\n"
        lines += "}\n"
        write(root, "Services/SourceAdapters.swift", lines)
        code, out = run_gate(root)
        if code != 1 or "R22" not in out:
            failures.append(f"R22 没拦住（内联超时总数上涨）：exit={code}\n{out[:500]}")

    if failures:
        print("❌ 闸的考试没过：")
        for f in failures:
            print("   · " + f.splitlines()[0])
            for line in f.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ 闸的考试全过（R4 违规红 / R4 合规绿 / 逃逸口放行 / R1 拦截 / "
          "R5 变色红·固定绿 / R6 拦 / R7 双变体红·单套绿 / R8 拦 / R9 拦 / "
          "R4 默认参数红·实例常量红·定义文件自身重复红·统一引用绿 / "
          "R10 诊断参与判断红 / R11 启动固定延时红·等真信号绿 / "
          "R1c 页面直调 pair 红 / R1d 页面自拼队列红·走 SongListPlay 绿 / "
          "R12 起播重置抄两份红·只转调唯一实现绿 / "
          "R13 页面改滚动策略红·只在唯一入口设置绿 / "
          "R14 睡眠预热红·假 visited 红·按需构建绿 / "
          "R15 缓存裸访问红·走加锁访问器绿 / "
          "R16 联想面板立即收键盘红 / R17 B 站展示不同源红 / "
          "R18 无源直接跳歌红·三合一合规绿 / "
          "R19 清除按钮条件插入红·常驻绿 / "
          "R20 段头计数行条件插入红·常驻绿 / "
          "R22 白名单外内联超标红·适配器内绿·总数上涨红）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
