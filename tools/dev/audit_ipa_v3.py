#!/usr/bin/env python3
"""离线审计 v3 未签名 IPA（M8-S1 出包闸的本地复核；不联网、不签名、不跑设备）。

CI `ipa` job 的「出包闸」已校验：版本/构建号单一源、Widget 嵌入/构建号/bundle id、URL scheme、
无 App Group / entitlements；Live Activity 开 NSSupportsLiveActivities、不做 CarPlay。本脚本对下载回来的 IPA 字节再独立核一遍并落 JSON（证据包用），
避免裁判只能看 job conclusion。

核什么：
  ① IPA zip 可读、sha256/bytes；
  ② `Payload/JZMusicHelper.app/Info.plist` 可解析：
     - CFBundleIdentifier == com.jz.musichelper
     - CFBundleShortVersionString / CFBundleVersion == Version.xcconfig（版本单一源）
     - CFBundleURLTypes 的 CFBundleURLSchemes == ["jzmusic"]
     - UIBackgroundModes 含 audio；iPad 四方向、iPhone 仅竖屏（保持既有）
  ③ `Payload/JZMusicHelper.app/PlugIns/JZWidgets.appex/`：
     - Info.plist 可解析；CFBundleIdentifier == com.jz.musichelper.widgets（需求 C7）
     - 版本/构建号 == xcconfig；NSExtensionPointIdentifier == com.apple.widgetkit-extension
     - 可执行文件存在且非空
  ④ 无 `*.entitlements`；App/Widget Info.plist 原始字节无 application-groups / group.com.jz
  ⑤ Widget 依赖只 JZCore（由离线 `check_pbxproj_v3.py` 守；这里只记录 pbxproj 事实不重复判）。

用法：
  python tools/dev/audit_ipa_v3.py --ipa evidence/v3-M8/ipa/JZ-Music-v2.5.0-xxx.ipa \
      --out evidence/v3-M8/ipa-audit.json
退出码：0 = 全过；1 = 有红；2 = 参数/文件不存在。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
import sys
import zipfile
from pathlib import Path

APP_PREFIX = "Payload/JZMusicHelper.app/"
WIDGET_PREFIX = APP_PREFIX + "PlugIns/JZWidgets.appex/"
EXPECTED_APP_ID = "com.jz.musichelper"
EXPECTED_WIDGET_ID = "com.jz.musichelper.widgets"
EXPECTED_SCHEME = "jzmusic"
EXPECTED_EXTENSION_POINT = "com.apple.widgetkit-extension"
APP_GROUP_TOKENS = (b"application-groups", b"com.apple.security.application-groups", b"group.com.jz")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def read_xcconfig(root: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    path = root / "ios-v3/App/Version.xcconfig"
    if not path.is_file():
        return out
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^\s*(MARKETING_VERSION|CURRENT_PROJECT_VERSION)\s*=\s*(\S+)\s*$", line)
        if m:
            out[m.group(1)] = m.group(2)
    return out


def load_plist(data: bytes) -> dict:
    return plistlib.loads(data)


def url_schemes(plist: dict) -> list[str]:
    schemes: list[str] = []
    for entry in plist.get("CFBundleURLTypes", []) or []:
        if isinstance(entry, dict):
            for s in entry.get("CFBundleURLSchemes", []) or []:
                if isinstance(s, str):
                    schemes.append(s)
    return schemes


def audit(ipa: Path, root: Path) -> dict:
    checks: list[dict] = []

    def check(cid: str, ok: bool, detail: str) -> None:
        checks.append({"id": cid, "ok": bool(ok), "detail": detail})

    xc = read_xcconfig(root)
    exp_version = xc.get("MARKETING_VERSION", "")
    exp_build = xc.get("CURRENT_PROJECT_VERSION", "")
    check("xcconfig", bool(exp_version and exp_build),
          f"Version.xcconfig MARKETING_VERSION={exp_version!r} CURRENT_PROJECT_VERSION={exp_build!r}")

    result: dict = {
        "kind": "v3-ipa-audit",
        "ipa": {"path": ipa.as_posix(), "bytes": ipa.stat().st_size, "sha256": sha256_file(ipa)},
        "xcconfig": {"MARKETING_VERSION": exp_version, "CURRENT_PROJECT_VERSION": exp_build},
        "checks": checks,
        "ok": False,
    }

    try:
        zf = zipfile.ZipFile(ipa)
    except Exception as exc:  # noqa: BLE001
        check("zip.readable", False, f"IPA 不是可读 zip：{exc}")
        result["issues"] = [f"zip 不可读：{exc}"]
        return result

    with zf:
        names = zf.namelist()
        check("zip.readable", True, f"{len(names)} 个条目")

        app_plist_bytes = None
        widget_plist_bytes = None
        try:
            app_plist_bytes = zf.read(APP_PREFIX + "Info.plist")
        except KeyError:
            check("app.info_plist", False, f"缺 {APP_PREFIX}Info.plist")
        try:
            widget_plist_bytes = zf.read(WIDGET_PREFIX + "Info.plist")
        except KeyError:
            check("widget.info_plist", False, f"缺 {WIDGET_PREFIX}Info.plist")

        app: dict = {}
        widget: dict = {}
        if app_plist_bytes is not None:
            try:
                app = load_plist(app_plist_bytes)
                check("app.info_plist", True, f"可解析，bundle id={app.get('CFBundleIdentifier')!r}")
            except Exception as exc:  # noqa: BLE001
                check("app.info_plist", False, f"解析失败：{exc}")
        if widget_plist_bytes is not None:
            try:
                widget = load_plist(widget_plist_bytes)
                check("widget.info_plist", True, f"可解析，bundle id={widget.get('CFBundleIdentifier')!r}")
            except Exception as exc:  # noqa: BLE001
                check("widget.info_plist", False, f"解析失败：{exc}")

        # ② App
        if app:
            check("app.bundle_id", app.get("CFBundleIdentifier") == EXPECTED_APP_ID,
                  f"CFBundleIdentifier={app.get('CFBundleIdentifier')!r} 期望 {EXPECTED_APP_ID!r}")
            check("app.version_matches_xcconfig",
                  app.get("CFBundleShortVersionString") == exp_version and app.get("CFBundleVersion") == exp_build,
                  f"App={app.get('CFBundleShortVersionString')!r} ({app.get('CFBundleVersion')!r})；"
                  f"xcconfig={exp_version!r} ({exp_build!r})")
            schemes = url_schemes(app)
            check("app.url_scheme", schemes == [EXPECTED_SCHEME],
                  f"CFBundleURLSchemes={schemes!r} 期望 [{EXPECTED_SCHEME!r}]")
            check("app.background_audio", "audio" in (app.get("UIBackgroundModes") or []),
                  f"UIBackgroundModes={app.get('UIBackgroundModes')!r}")
            # 识曲后台小卡（T107）：系统实时活动（灵动岛/锁屏）需要此开关；无 App Group。
            check("app.live_activities", app.get("NSSupportsLiveActivities") is True,
                  f"NSSupportsLiveActivities={app.get('NSSupportsLiveActivities')!r}")
            ipad = app.get("UISupportedInterfaceOrientations~ipad") or []
            phone = app.get("UISupportedInterfaceOrientations") or []
            check("app.orientations",
                  len(ipad) == 4 and phone == ["UIInterfaceOrientationPortrait"],
                  f"iPad={len(ipad)} 方向（期望 4）；iPhone={phone!r}（期望仅竖屏）")

        # ③ Widget
        if widget:
            check("widget.bundle_id", widget.get("CFBundleIdentifier") == EXPECTED_WIDGET_ID,
                  f"CFBundleIdentifier={widget.get('CFBundleIdentifier')!r} 期望 {EXPECTED_WIDGET_ID!r}")
            check("widget.version_matches_xcconfig",
                  widget.get("CFBundleShortVersionString") == exp_version
                  and widget.get("CFBundleVersion") == exp_build,
                  f"Widget={widget.get('CFBundleShortVersionString')!r} ({widget.get('CFBundleVersion')!r})；"
                  f"xcconfig={exp_version!r} ({exp_build!r})")
            ext = (widget.get("NSExtension") or {}).get("NSExtensionPointIdentifier")
            check("widget.extension_point", ext == EXPECTED_EXTENSION_POINT,
                  f"NSExtensionPointIdentifier={ext!r} 期望 {EXPECTED_EXTENSION_POINT!r}")

        widget_bin = WIDGET_PREFIX + "JZWidgets"
        try:
            info = zf.getinfo(widget_bin)
            check("widget.executable", info.file_size > 0, f"{widget_bin} {info.file_size} bytes")
        except KeyError:
            check("widget.executable", False, f"缺 {widget_bin}")

        # ④ 无 App Group / entitlements
        entitlements = [n for n in names if n.endswith(".entitlements")]
        check("no.entitlements", not entitlements, f"entitlements={entitlements[:5]!r}")
        group_hits = []
        for label, raw in (("app", app_plist_bytes), ("widget", widget_plist_bytes)):
            if raw is None:
                continue
            for token in APP_GROUP_TOKENS:
                if token in raw:
                    group_hits.append(f"{label}:{token.decode('ascii', 'replace')}")
        check("no.app_group", not group_hits, f"App Group 字样={group_hits!r}")
        # 包内不应有 CarPlay（无 entitlements 已覆盖；再扫 Info.plist 关键字）。
        # Live Activity 自 T107 起已批准：只认 NSSupportsLiveActivities + 无 App Group，不要求 entitlements。
        forbidden_info = [b"CarPlay", b"com.apple.developer.carplay"]
        leaks = []
        for label, raw in (("app", app_plist_bytes), ("widget", widget_plist_bytes)):
            if raw is None:
                continue
            for token in forbidden_info:
                if token in raw:
                    leaks.append(f"{label}:{token.decode('ascii', 'replace')}")
        check("no.carplay", not leaks, f"CarPlay 字样={leaks!r}")

    issues = [f"{c['id']}: {c['detail']}" for c in checks if not c["ok"]]
    result["issues"] = issues
    result["ok"] = not issues
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", required=True)
    parser.add_argument("--out", default="")
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    args = parser.parse_args()
    root = Path(args.root).resolve()
    ipa = Path(args.ipa)
    if not ipa.is_absolute():
        ipa = root / ipa
    if not ipa.is_file():
        print(f"✘ IPA 不存在：{ipa}")
        return 2
    result = audit(ipa, root)
    text = json.dumps(result, ensure_ascii=False, indent=2) + "\n"
    if args.out:
        out = Path(args.out)
        if not out.is_absolute():
            out = root / out
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text, encoding="utf-8")
        print(f"written {out}")
    for c in result["checks"]:
        print(("✅" if c["ok"] else "❌"), c["id"], "-", c["detail"])
    print("✅ IPA 审计通过" if result["ok"] else f"❌ IPA 审计未通过：{len(result['issues'])} 项")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
