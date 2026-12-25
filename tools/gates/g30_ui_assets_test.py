#!/usr/bin/env python3
"""G30 的考试：图标/启动屏/Info/pbxproj 缺一项必须红；齐全且正确必须绿。

用法：python tools/gates/g30_ui_assets_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import json
import plistlib
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g30_ui_assets.py")
ASSETS = "ios-v3/App/Resources/Assets.xcassets"
INFO = "ios-v3/App/Resources/Info.plist"
STORYBOARD = "ios-v3/App/Resources/LaunchScreen.storyboard"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"

PAPER = (0.957, 0.937, 0.898)


def _png(width: int = 1024, height: int = 1024, color_type: int = 2) -> bytes:
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr_data = struct.pack(">II", width, height) + bytes([8, color_type, 0, 0, 0])
    return sig + struct.pack(">I", 13) + b"IHDR" + ihdr_data + b"\x00\x00\x00\x00"


def _paper_json(light=PAPER, with_dark=False) -> str:
    colors = [{
        "color": {"color-space": "srgb", "components": {
            "alpha": "1.000", "red": f"{light[0]:.3f}", "green": f"{light[1]:.3f}", "blue": f"{light[2]:.3f}"}},
        "idiom": "universal",
    }]
    if with_dark:
        colors.append({
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "color": {"color-space": "srgb", "components": {"alpha": "1.000", "red": "0.055", "green": "0.051", "blue": "0.043"}},
            "idiom": "universal",
        })
    return json.dumps({"colors": colors, "info": {"author": "xcode", "version": 1}})


def _storyboard(extra: str = "") -> str:
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" launchScreen="YES">\n'
            '<scenes><scene sceneID="s"><objects><viewController id="v"><view key="view">\n'
            f'{extra}\n'
            '<color key="backgroundColor" name="LaunchPaper"/>\n'
            '</view></viewController></objects></scene></scenes>\n'
            '<resources><namedColor name="LaunchPaper"><color red="0.957" green="0.937" blue="0.898" alpha="1"/></namedColor></resources>\n'
            '</document>\n')


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _write_bytes(root: Path, rel: str, data: bytes) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def _fixture(root: Path) -> None:
    _write(root, f"{ASSETS}/AppIcon.appiconset/Contents.json", json.dumps({
        "images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }))
    _write_bytes(root, f"{ASSETS}/AppIcon.appiconset/AppIcon.png", _png())
    _write(root, f"{ASSETS}/LaunchPaper.colorset/Contents.json", _paper_json())
    _write(root, STORYBOARD, _storyboard())
    info = {
        "CFBundleShortVersionString": "2.5.1",
        "UILaunchStoryboardName": "LaunchScreen",
        "UILaunchStoryboardName~ipad": "LaunchScreen",
    }
    _write_bytes(root, INFO, plistlib.dumps(info))
    _write(root, PBXPROJ, "\t\tAA0001 /* LaunchScreen.storyboard in Resources */,\n")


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
    _case("齐全", lambda r: None, False)
    _case("图标带 alpha", lambda r: _write_bytes(r, f"{ASSETS}/AppIcon.appiconset/AppIcon.png", _png(color_type=6)), True)
    _case("图标尺寸不对", lambda r: _write_bytes(r, f"{ASSETS}/AppIcon.appiconset/AppIcon.png", _png(512, 512)), True)
    _case("图标文件缺失", lambda r: (r / f"{ASSETS}/AppIcon.appiconset/AppIcon.png").unlink(), True)
    _case("Contents 没 filename", lambda r: _write(r, f"{ASSETS}/AppIcon.appiconset/Contents.json", '{"images": []}'), True)
    _case("启动屏带 imageView", lambda r: _write(r, STORYBOARD, _storyboard('<imageView image="LaunchMark"/>')), True)
    _case("启动屏缺 storyboard", lambda r: (r / STORYBOARD).unlink(), True)
    _case("缺 LaunchPaper", lambda r: (r / f"{ASSETS}/LaunchPaper.colorset/Contents.json").unlink(), True)
    _case("LaunchPaper 带 dark", lambda r: _write(r, f"{ASSETS}/LaunchPaper.colorset/Contents.json", _paper_json(with_dark=True)), True)
    _case("LaunchPaper 非纸色", lambda r: _write(r, f"{ASSETS}/LaunchPaper.colorset/Contents.json", _paper_json((0.2, 0.5, 0.4))), True)
    _case("pbxproj 没挂 storyboard", lambda r: _write(r, PBXPROJ, "/* nothing */\n"), True)

    def drop_ipad(r: Path) -> None:
        info = plistlib.loads((r / INFO).read_bytes())
        info.pop("UILaunchStoryboardName~ipad", None)
        _write_bytes(r, INFO, plistlib.dumps(info))

    _case("Info 缺 ipad key", drop_ipad, True)

    def add_empty(r: Path) -> None:
        info = plistlib.loads((r / INFO).read_bytes())
        info["UILaunchScreen"] = {}
        _write_bytes(r, INFO, plistlib.dumps(info))

    _case("Info 留空 UILaunchScreen", add_empty, True)
    print("✅ G30 考试通过：图标/启动屏/Info/pbxproj 缺一项红、齐全绿")
    return 0


if __name__ == "__main__":
    sys.exit(main())
