#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""导出模拟器 UI 测试的关键截图（从 xcresult 附件里按 attachScreen 名挑）。

从 ios-v3.yml 的「导出关键截图」步骤原样搬出（行为不变）：
  - 找 build/DerivedData/Logs/Test/*.xcresult 里第一个；没有就跳过
  - xcrun xcresulttool export attachments → <out>/xc
  - 按名字映射复制关键截图（sips 压长边 1400）；最后删掉整份 xc 附件
用法：python3 tools/dev/export_ui_evidence.py [--out evidence-v3-shots] [--xcresult <path>]
"""
import argparse
import glob
import json
import pathlib
import shutil
import subprocess
import sys

ap = argparse.ArgumentParser()
ap.add_argument("--out", default="evidence-v3-shots")
ap.add_argument("--xcresult", default="")
args = ap.parse_args()
args_out = args.out

if args.xcresult:
    result = args.xcresult
else:
    found = sorted(glob.glob("build/DerivedData/Logs/Test/*.xcresult"))
    result = found[0] if found else ""
if not result:
    print("没有 xcresult，跳过截图导出")
    raise SystemExit(0)
shutil.rmtree(pathlib.Path(args_out) / "xc", ignore_errors=True)
pathlib.Path(args_out).mkdir(parents=True, exist_ok=True)
subprocess.run(["xcrun", "xcresulttool", "export", "attachments",
                "--path", result, "--output-path", str(pathlib.Path(args_out) / "xc")],
               check=False)

import json
import pathlib
import shutil
import subprocess

root = pathlib.Path(args_out) / "xc"
out = pathlib.Path(args_out)
manifest = root / "manifest.json"
if not manifest.is_file():
    print("没有 manifest.json，跳过截图导出")
    raise SystemExit(0)
discover = out / "discover"
discover.mkdir(parents=True, exist_ok=True)
recognize = out / "recognize"
recognize.mkdir(parents=True, exist_ok=True)
heartbeat = out / "heartbeat"
heartbeat.mkdir(parents=True, exist_ok=True)
sleep = out / "sleep"
sleep.mkdir(parents=True, exist_ok=True)
system = out / "system"
system.mkdir(parents=True, exist_ok=True)
launch = out / "launch"
launch.mkdir(parents=True, exist_ok=True)
tuning = out / "tuning"
tuning.mkdir(parents=True, exist_ok=True)
player_wanted = ("player-cover", "player-lyrics")
# M7-S1 识曲：结果卡/其它版本/无匹配/无权限/历史/聆听（attachScreen 名→英文 slug）。
recognize_wanted = {
    "识曲-聆听": "listening",
    "识曲-结果卡": "result",
    "识曲-其他版本": "versions",
    "识曲-无匹配": "no-match",
    "识曲-无权限": "no-permission",
    "识曲-历史": "history",
}
# S2：选关键发现页截图（attachScreen 名→英文 slug）；xcresult/录屏（run #59 实测 549MB）不随 artifact/仓库提交。
discover_wanted = {
    "发现-Banner轮播": "banner-rotation",
    "发现-Banner-网易歌单详情": "banner-netease-detail",
    "发现-网易热歌整页-搜索005": "netease-hot-search",
    "发现-网易热歌-重试恢复": "netease-hot-retry",
    "发现-网易歌单-详情动作与搜索": "netease-playlist-detail",
    "发现-网易子行-重试恢复": "netease-subrow-retry",
    "发现-广场网易来源": "square-netease-source",
    "发现-B站热歌-展示身份-队列20": "bilibili-identity-queue",
    "发现-B站-解析失败保留行": "bilibili-unresolved-seed",
    "发现-B站整页-二创榜": "bilibili-creation",
    "发现-B站整页-往期185": "bilibili-period-185",
    "发现-stale旧内容与提示": "stale-content",
    "发现-离线失败行": "offline-failure-rows",
    "发现-深色-S2模块": "dark-s2",
    "发现-模块顺序": "modules-order",
    "发现-缓存首帧": "cached-first-frame",
}
# M7-S2 心动：理由条/队列即将播放/不感兴趣/设置心动组/冷启动热榜/降级提示（attachScreen 名→英文 slug）。
heartbeat_wanted = {
    "心动-切入模式": "mode-switch",
    "心动-首推荐理由": "reason-first",
    "心动-第二首理由": "reason-second",
    "心动-队列即将播放": "queue-upcoming",
    "心动-队列upcoming-移出前": "upcoming-before-remove",
    "心动-队列upcoming-移出后": "upcoming-after-remove",
    "心动-更多菜单不感兴趣": "more-menu-dislike",
    "心动-冷启动热榜理由": "cold-start-reason",
    "心动-规划失败提示": "plan-failure-notice",
    "心动-队尾停住": "tail-stop",
    "心动-两次不感兴趣": "dislike-twice",
    "设置-心动-重启后2首": "settings-count-2",
    "设置-心动-恢复后0首": "settings-count-0",
    "设置-心动-全是新歌": "settings-familiarity-new",
    "设置-心动-约2首里1首旧": "settings-familiarity-old",
    "设置-心动-计数与恢复": "settings-count-restore",
}
# M7-S3 助眠：入口/侧栏/三层/组合/定时/下载/离线/失败提示/保留/迷你条/互斥（attachScreen 名→英文 slug）。
sleep_wanted = {
    "助眠-侧栏": "sidebar",
    "助眠-入口": "entry",
    "助眠-三层": "three-layers",
    "助眠-组合": "presets",
    "助眠-组合-重启保留": "presets-relaunch",
    "助眠-定时": "timer",
    "助眠-下载": "downloads",
    "助眠-下载-sheet": "download-sheet",
    "助眠-离线": "offline",
    "助眠-源失败": "source-failure",
    "助眠-下载失败": "download-failure",
    "助眠-保留": "retained",
    "助眠-迷你条隐藏": "mini-hidden",
    "助眠-迷你条恢复": "mini-restored",
    "助眠-互斥": "mutex",
}
# UI 对齐片阶段 1：开屏（三拍停住时）与调参面板（封面/歌词/全局）。
launch_wanted = {
    "开屏": "splash",
}
tuning_wanted = {
    "UI调参-封面": "cover",
    "UI调参-歌词": "lyrics",
    "UI调参-全局": "chrome",
}
# M8-S1 系统面：Widget 不能由 XCUITest 添加；这里导出 Intent/深链/关于/导出/分享入口关键截图。
# 注意：子串匹配（M7 sleep 用 `name == want` 精确匹配导致 12 张截图一张没导出，已统一改 `want in name`）。
system_wanted = {
    "关于页": "about",
    "关于-导出诊断": "about-export",
    "系统面-搜索Intent": "intent-search",
    "系统面-识曲Intent": "intent-recognize",
    "系统面-收藏Intent": "intent-favorites",
    "系统面-下载Intent": "intent-downloads",
    "系统面-深链发现": "deeplink-discover",
    "系统面-深链未知": "deeplink-unknown",
    "系统面-分享入口": "share-entry",
    "系统面-歌手搜索": "artist-search",
}
data = json.loads(manifest.read_text())
exported = 0
for test in data:
    for item in test.get("attachments", []):
        name = (item.get("suggestedHumanReadableName") or item.get("name") or "").strip()
        source = item.get("exportedFileName") or item.get("fileName") or ""
        if not source:
            continue
        src = root / source
        if not src.is_file():
            continue
        for want in player_wanted:
            if want in name:
                dst = out / f"{want}.png"
                shutil.copyfile(src, dst)
                print(f"shot {dst}")
                exported += 1
        for want, slug in discover_wanted.items():
            if want in name:
                dst = discover / f"{slug}.png"
                shutil.copyfile(src, dst)
                # 长边压到 1400px（证据可读即可，控 artifact/仓库体积）；sips 失败不致命。
                try:
                    subprocess.run(["sips", "-Z", "1400", str(dst)], capture_output=True)
                except Exception as exc:  # noqa: BLE001
                    print(f"sips skip {dst}: {exc}")
                print(f"shot {dst}")
                exported += 1
        for want, slug in recognize_wanted.items():
            if want in name:
                dst = recognize / f"{slug}.png"
                shutil.copyfile(src, dst)
                try:
                    subprocess.run(["sips", "-Z", "1400", str(dst)], capture_output=True)
                except Exception as exc:  # noqa: BLE001
                    print(f"sips skip {dst}: {exc}")
                print(f"shot {dst}")
                exported += 1
        for want, slug in heartbeat_wanted.items():
            if want in name:
                dst = heartbeat / f"{slug}.png"
                shutil.copyfile(src, dst)
                try:
                    subprocess.run(["sips", "-Z", "1400", str(dst)], capture_output=True)
                except Exception as exc:  # noqa: BLE001
                    print(f"sips skip {dst}: {exc}")
                print(f"shot {dst}")
                exported += 1
        for want, slug in sleep_wanted.items():
            if want in name:
                dst = sleep / f"{slug}.png"
                shutil.copyfile(src, dst)
                try:
                    subprocess.run(["sips", "-Z", "1400", str(dst)], capture_output=True)
                except Exception as exc:  # noqa: BLE001
                    print(f"sips skip {dst}: {exc}")
                print(f"shot {dst}")
                exported += 1
        for want, slug in system_wanted.items():
            if want in name:
                dst = system / f"{slug}.png"
                shutil.copyfile(src, dst)
                try:
                    subprocess.run(["sips", "-Z", "1400", str(dst)], capture_output=True)
                except Exception as exc:  # noqa: BLE001
                    print(f"sips skip {dst}: {exc}")
                print(f"shot {dst}")
                exported += 1
        for want, slug in launch_wanted.items():
            if want in name:
                dst = launch / f"{slug}.png"
                shutil.copyfile(src, dst)
                print(f"shot {dst}")
                exported += 1
        for want, slug in tuning_wanted.items():
            if want in name:
                dst = tuning / f"{slug}.png"
                shutil.copyfile(src, dst)
                print(f"shot {dst}")
                exported += 1
print(f"exported={exported}")
# 录屏/整份 xcresult 附件删掉：只留选中的关键截图；失败用例的录屏不再随 artifact 上传。
shutil.rmtree(root, ignore_errors=True)
