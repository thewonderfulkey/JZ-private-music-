#!/usr/bin/env python3
"""G30 出包资源门（P14 六道 UI 门之「图标/开屏门」+「出包资源门」；U01–U04）。

抓什么：App 图标 / 启动屏 / 启动纸底 / Info.plist / pbxproj 的「空壳/回退」：
  ① AppIcon.appiconset：Contents.json 指向的 PNG 存在、1024×1024、**无 alpha**（RGB）；
  ② LaunchScreen.storyboard：存在、`launchScreen="YES"`、引用 `LaunchPaper`、**纯纸底无 imageView**
     （三拍开屏第一帧是空白纸；先出整只耳机再消失会跳）；
  ③ Info.plist：`UILaunchStoryboardName(+~ipad)=LaunchScreen`；**无**空 `UILaunchScreen` 字典；
  ④ LaunchPaper：固定浅色 = 米纸 `#F4EFE5`（0.957/0.937/0.898，M8-10 浅色纸底），不得带 dark 变体；
  ⑤ pbxproj：`LaunchScreen.storyboard` 在 Resources 阶段（否则包内没有 storyboardc）。

为什么：v3 曾经图标只有 Contents.json、LaunchScreen 是空 `UILaunchScreen`；空壳构建不会红，
只有真机才看到「空图标 / 0.47s 纯黑」。把「出包资源」变成静态闸，缺一个就红。

用法：python tools/gates/g30_ui_assets.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import json
import plistlib
import struct
import sys
from pathlib import Path

from gate_util import ScanResult, Violation, main_gate, read_text

GATE_ID = "G30"
TITLE = "UI 资源门（图标/启动屏/Info）"

INFO = "ios-v3/App/Resources/Info.plist"
STORYBOARD = "ios-v3/App/Resources/LaunchScreen.storyboard"
ASSETS = "ios-v3/App/Resources/Assets.xcassets"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
PAPER = (0.957, 0.937, 0.898)
TOL = 0.002


def _bad(v: list[Violation], path: str, message: str, line: int = 1) -> None:
    v.append(Violation(path=path, line=line, rule=GATE_ID, message=message))


def _png_ihdr(data: bytes) -> tuple[int, int, int] | None:
    """返回 (宽, 高, color_type)；不是 PNG 返回 None。color_type 2=RGB（无 alpha），6=RGBA。"""
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    width, height = struct.unpack(">II", data[16:24])
    return width, height, data[25]


def _close(a: float, b: float) -> bool:
    return abs(a - b) <= TOL


def _check_icon(root: Path, v: list[Violation]) -> None:
    contents_rel = f"{ASSETS}/AppIcon.appiconset/Contents.json"
    contents_path = root / contents_rel
    if not contents_path.is_file():
        _bad(v, contents_rel, "缺少 AppIcon Contents.json（空图标会导致桌面白图标）")
        return
    try:
        data = json.loads(contents_path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        _bad(v, contents_rel, f"AppIcon Contents.json 不是合法 JSON：{exc}")
        return
    images = data.get("images") or []
    files = [img.get("filename") for img in images if isinstance(img, dict) and img.get("filename")]
    if not files:
        _bad(v, contents_rel, "AppIcon Contents.json 没有任何 filename（空图标）")
        return
    png_rel = f"{ASSETS}/AppIcon.appiconset/{files[0]}"
    png_path = root / png_rel
    if not png_path.is_file():
        _bad(v, png_rel, f"Contents.json 指向的图标文件不存在：{files[0]}")
        return
    ihdr = _png_ihdr(png_path.read_bytes())
    if ihdr is None:
        _bad(v, png_rel, "AppIcon 不是合法 PNG")
        return
    width, height, color_type = ihdr
    if (width, height) != (1024, 1024):
        _bad(v, png_rel, f"AppIcon 应为 1024×1024，实际 {width}×{height}")
    if color_type != 2:
        _bad(v, png_rel, f"AppIcon 必须无 alpha（RGB/color_type=2），实际 color_type={color_type}")


def _check_launch(root: Path, v: list[Violation]) -> None:
    sb_path = root / STORYBOARD
    if not sb_path.is_file():
        _bad(v, STORYBOARD, "缺少 LaunchScreen.storyboard（空 UILaunchScreen 会先黑/白屏）")
    else:
        text = read_text(sb_path) or ""
        if 'launchScreen="YES"' not in text:
            _bad(v, STORYBOARD, 'storyboard 缺 launchScreen="YES"（不是启动屏故事板）')
        if 'name="LaunchPaper"' not in text:
            _bad(v, STORYBOARD, "启动屏背景必须用固定纸底色 LaunchPaper")
        if "<imageView" in text:
            _bad(v, STORYBOARD, "启动屏必须纯纸底（三拍开屏第一帧是空白纸；imageView 会先出整只耳机再消失）")

    paper_rel = f"{ASSETS}/LaunchPaper.colorset/Contents.json"
    paper_path = root / paper_rel
    if not paper_path.is_file():
        _bad(v, paper_rel, "缺少 LaunchPaper.colorset（启动屏/开屏纸底）")
    else:
        try:
            data = json.loads(paper_path.read_text(encoding="utf-8"))
            colors = data.get("colors") or []
            light = [c for c in colors if isinstance(c, dict) and not c.get("appearances")]
            if not light:
                _bad(v, paper_rel, "LaunchPaper 缺浅色条目")
            else:
                comp = (light[0].get("color") or {}).get("components") or {}
                rgb = (float(comp.get("red", -1)), float(comp.get("green", -1)),
                       float(comp.get("blue", -1)))
                if not all(_close(a, b) for a, b in zip(rgb, PAPER)):
                    _bad(v, paper_rel, f"LaunchPaper 浅色应为米纸 #F4EFE5 {PAPER}，实际 {rgb}")
            if any(isinstance(c, dict) and c.get("appearances") for c in colors):
                _bad(v, paper_rel, "LaunchPaper 必须固定浅色（不得带 dark 变体；旧版同款）")
        except Exception as exc:  # noqa: BLE001
            _bad(v, paper_rel, f"LaunchPaper Contents.json 解析失败：{exc}")

    pbx_path = root / PBXPROJ
    pbx = read_text(pbx_path) or ""
    if "LaunchScreen.storyboard in Resources" not in pbx:
        _bad(v, PBXPROJ, "pbxproj 未把 LaunchScreen.storyboard 放进 Resources（包内不会有 storyboardc）")


def _check_info(root: Path, v: list[Violation]) -> None:
    info_path = root / INFO
    if not info_path.is_file():
        _bad(v, INFO, "缺少 Info.plist")
        return
    try:
        info = plistlib.loads(info_path.read_bytes())
    except Exception as exc:  # noqa: BLE001
        _bad(v, INFO, f"Info.plist 解析失败：{exc}")
        return
    if info.get("UILaunchStoryboardName") != "LaunchScreen":
        _bad(v, INFO, f"UILaunchStoryboardName 应为 LaunchScreen，实际 {info.get('UILaunchStoryboardName')!r}")
    if info.get("UILaunchStoryboardName~ipad") != "LaunchScreen":
        _bad(v, INFO, "缺少 UILaunchStoryboardName~ipad=LaunchScreen（iPad 走同一纸底）")
    if "UILaunchScreen" in info:
        _bad(v, INFO, "不应再保留空的 UILaunchScreen 字典（与 storyboard 二选一，空字典会先黑/白屏）")


def scan(root: Path, _opts) -> ScanResult:
    violations: list[Violation] = []
    _check_icon(root, violations)
    _check_launch(root, violations)
    _check_info(root, violations)
    return ScanResult(violations, "检查 AppIcon / LaunchScreen / LaunchPaper / Info / pbxproj")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
