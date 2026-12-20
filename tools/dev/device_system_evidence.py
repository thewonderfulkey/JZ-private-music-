#!/usr/bin/env python3
"""M8-S1 系统面（Widget / 快捷指令 / 车载 / 通知 / 导出诊断 / 关于 / 分享 / G-12）真机走查的
只读取证 + 证据汇总工具（不写设备、不联网、不自动删设备文件）。

职责（与 `evidence_m8.py` 的接口：**只通过约定文件/JSON 形状对接，不互相 import**）：

- `--selftest`：纯函数 + 端到端自测（合成夹具；不连手机、不联网、不写仓库）。
- `--snapshot-json <out>`（HouseArrest 只读）：pre/post 基线快照。复用
  `device_sleep_evidence.snapshot` 的只读读取（设置/收藏/下载/搜索/最近/识曲/心跳/播放快照/
  旧版/缓存），并追加 M8 的导出目录摘要（`Documents/诊断` 下的 `diagnostics-*.json` 与
  `favorites-*.json`：文件名/字节/sha256/前缀）。**不复制 M7 解析逻辑**。
- `--pull-exports <dest>`（HouseArrest 只读）：把 `Documents/诊断` 下的 `diagnostics-*.json` 与
  `favorites-*.json` 原样拉到本机目录（供 `--export-scan-json` 逐字节扫描）；不删/不改设备文件。
- `--export-scan-json <out> --export-paths <a,b,...>`（本机、纯文件）：扫描给定目录/文件里的
  `diagnostics-*.json`，逐份校验：JSON 可打开、`format == "jz-diagnostics"`、`schemaVersion == 1`、
  必填字段（K9：format/schemaVersion/generatedAt/app/device/lastLaunch?/settings/logs/
  downloadFailures/favorites/recentPlays/counts）与类型、上限（日志 ≤200、失败 ≤200、收藏 ≤2000、
  最近播放 ≤50、event ≤2000 字符、counts 自洽）、`bytes < 5,000,000`；同时列出
  `favorites-*.json` 作为「不混」对照，并检测错名/串型。输出 `files[]`、`favorites_files[]`、
  `issues[]`、`checks{sys.export.fields|size_ok|no_mix_favorites}`。
- `--manual-report <md> [--manual-report-json <out>]`（本机、纯文本）：解析人工报告 markdown
  （表格行 `| sys.x.y | pass|fail|unverified | detail |` 或行式 `sys.x.y: pass — detail`），
  按内置 36 项人工 check id 校验缺项/未知/非法状态/延后项冒充 pass/条件项 unverified；
  输出 `checks[]`、`issues[]`、`missing[]`、`unknown[]`、`unverified_ids[]`、`counts`。
- `--compare-json <out> --pre <pre.json> --post <post.json>`（本机、纯文件）：pre 基线校验 +
  pre/post 对比（`sys.post.restored`）：收藏/下载/设置/导出目录/旧版/缓存/播放断点静默/
  最近·搜索·识曲清零/心跳事件不倒退且不感兴趣 0。
- `--assemble --evidence-root evidence/v3-M8/device/system [--manual-report <md>]
  [--export-scan-json <json>] [--out <checks.json>]`（本机）：汇总成 `checks.json`
  （`{"checks":[{id,ok,note}], "runs":[{id,case,status,verdict,passed,total,captured_at,manifest}],
  "issues":[], "unverified":[24 条标题], "unverified_ids":[...], "check_ids":[50 项]}`）。
  真机前该文件不存在（`evidence_m8.py --device` 模式要求存在且 checks 全 true、issues 空）。
- 只读保证：设备侧只调用 HouseArrest `listdir`/`pull`；本机侧只读文件；不联网、不写仓库
  （`--selftest` 仅写临时目录）。
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import re
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import device_recognize_evidence as rec_ev  # noqa: E402
import device_sleep_evidence as sleep_ev  # noqa: E402

BUNDLE = "com.jz.musichelper"
EXPORT_DIR_NAME = "诊断"
EXPORT_DIR_REMOTE = "/Documents/诊断"
DIAGNOSTICS_PREFIX = "diagnostics-"
FAVORITES_PREFIX = "favorites-"
DEFAULT_MAX_EXPORT_BYTES = 5_000_000
DEFAULT_EVIDENCE_ROOT = "evidence/v3-M8/device/system"

# K9 上限（与 ExportPolicies / LibraryLimits 同值；证据侧常量，不参与产品判断）
MAX_LOG_ENTRIES = 200
MAX_FAILURES = 200
MAX_FAVORITES = 2_000
MAX_RECENT = 50
MAX_EVENT_CHARS = 2_000

DIAGNOSTICS_FORMAT = "jz-diagnostics"
DIAGNOSTICS_SCHEMA_VERSION = 1

REQUIRED_TOP_FIELDS = (
    "format", "schemaVersion", "generatedAt", "app", "device", "settings",
    "logs", "downloadFailures", "favorites", "recentPlays", "counts",
)
SETTINGS_FIELDS = (
    "appearance", "lyricFont", "recognizeSeconds", "wifiOnlyDownload",
    "backgroundDownload", "iCloudBackup", "lyricsCacheLimit", "playbackCacheLimit",
    "carAutoPlay", "heartbeatOldShare", "playMode",
)
COUNTS_FIELDS = (
    "logsTotal", "logsIncluded", "downloadFailuresTotal", "downloadFailuresIncluded",
    "favoritesTotal", "favoritesIncluded", "recentPlaysTotal", "recentPlaysIncluded",
    "truncated",
)
LOG_FIELDS = ("level", "at", "event")
FAILURE_FIELDS = ("title", "artist", "kind", "failureCode", "reason")
TRACK_FIELDS = ("title", "artist", "album", "platform", "trackID")
FAILURE_KINDS = ("failed", "fileMissing")

# ── check id 清单（与 docs/dev/v3-M8-S1-device-checklist.md §5 一一对应） ────────────────

AUTO_CHECK_IDS = [
    "sys.pre.launch",
    "sys.pre.baseline",
    "sys.about.four_items",
    "sys.about.retention",
    "sys.about.export_cta",
    "sys.about.copyright",
    "sys.export.fields",
    "sys.export.size_ok",
    "sys.export.no_mix_favorites",
    "sys.export.ui_result",
    "sys.share.entry",
    "sys.deeplink.unknown_notice",
    "sys.cleanup.actions",
    "sys.post.restored",
]

MANUAL_CHECK_IDS = [
    # W（Widget）
    "sys.widget.add",
    "sys.widget.three_songs",
    "sys.widget.next_day",
    "sys.widget.tap_discover",
    "sys.widget.no_app_group",
    # I（快捷指令）
    "sys.intent.visible",
    "sys.intent.fav",
    "sys.intent.fav_empty",
    "sys.intent.recognize",
    "sys.intent.search",
    "sys.intent.cold_start",
    "sys.intent.foreground",
    "sys.intent.playing",
    # C（车载）
    "sys.car.bt_resume",
    "sys.car.bt_hot",
    "sys.car.no_trigger",
    "sys.car.playing_untouched",
    "sys.car.switch_off",
    "sys.car.resume_gate",
    "sys.car.disconnect_pause",
    # N（通知；r2：默认关不弹窗；只有设置页打开开关才请求）
    "sys.notify.default_off",
    "sys.notify.allow_fg",
    "sys.notify.allow_bg",
    "sys.notify.deny_download",
    "sys.notify.tap",
    # E（人工部分：Files / 分享）
    "sys.export.files_visible",
    "sys.export.openable",
    "sys.share.panel",
    "sys.share.no_link",
    # D（深链人工触发）
    "sys.deeplink.discover",
    "sys.deeplink.routes",
    "sys.deeplink.unknown",
    # M（G-12）
    "sys.multi.devices",
    "sys.multi.overwrite_keep",
    "sys.multi.legacy_device",
    # cleanup（人工收尾）
    "sys.cleanup.files_restored",
]

ALL_CHECK_IDS = AUTO_CHECK_IDS + MANUAL_CHECK_IDS

# 条件项：允许 manual-report 写 unverified（附原因，不判 issue、不入 checks.json 的 checks，
# 只记入 unverified_ids）；写 pass 才入 checks。
CONDITIONAL_CHECK_IDS = {
    "sys.multi.devices",
    "sys.multi.overwrite_keep",
    "sys.car.bt_hot",
    "sys.intent.fav_empty",
}
# 延后项：S1 恒 unverified（M9/FR-MULTI-003）；写 pass 判 issue，永不计入 checks。
DEFERRED_CHECK_IDS = {"sys.multi.legacy_device"}

# 自动 check → 场景 manifest 的 step id 映射（assemble 用；与 6 个 M8_SYS_*.json 一致）
MANIFEST_CHECKS = {
    "sys.pre.launch": [("pre", ["pre-discover", "pre-discover-search"])],
    "sys.about.four_items": [("d_e/about", [
        "m8-about-version", "m8-about-data", "m8-about-data-local",
        "m8-about-renewal", "m8-about-renewal-expiry", "m8-about-renewal-update",
        "m8-about-feedback", "m8-about-feedback-copy",
    ])],
    "sys.about.retention": [("d_e/about", [
        "m8-about-retention", "m8-about-retention-install",
        "m8-about-retention-uninstall", "m8-about-retention-local",
    ])],
    "sys.about.export_cta": [
        ("d_e/about", ["m8-about-export-cta"]),
        ("d_e/export", ["m8-export-result"]),
    ],
    "sys.about.copyright": [("d_e/about", ["m8-about-copyright", "m8-about-copyright-2"])],
    "sys.export.ui_result": [("d_e/export", [
        "m8-export-tap", "m8-export-result", "m8-export-filename", "m8-export-no-fail",
    ])],
    "sys.share.entry": [("d_e/share", ["m8-share-entry", "m8-share-tap"])],
    "sys.deeplink.unknown_notice": [("d_e/deeplink", [
        "m8-deeplink-discover", "m8-deeplink-unknown-notice", "m8-deeplink-not-player",
    ])],
    "sys.cleanup.actions": [("cleanup", [
        "m8-cleanup-playback-cache", "m8-cleanup-playback-cache-confirm",
        "m8-cleanup-recognize-cleared", "m8-cleanup-recent-cleared",
        "m8-cleanup-search-cleared", "m8-cleanup-zero-search",
        "m8-cleanup-zero-tracks", "m8-cleanup-discover",
    ])],
}

# run_id → (case, 相对 manifest 路径)
EXPECTED_RUNS = [
    ("pre", "M8_SYS_PRE", "pre/manifest.json"),
    ("d_e/about", "M8_SYS_ABOUT", "d_e/about/manifest.json"),
    ("d_e/export", "M8_SYS_EXPORT", "d_e/export/manifest.json"),
    ("d_e/share", "M8_SYS_SHARE", "d_e/share/manifest.json"),
    ("d_e/deeplink", "M8_SYS_DEEPLINK", "d_e/deeplink/manifest.json"),
    ("cleanup", "M8_SYS_CLEANUP", "cleanup/manifest.json"),
]

# unverified：与 checklist §9 / S1-EVIDENCE-INDEX §4 / judge-s1-request §4 同序同标题
# （真机后 manifest.unverified 直接透传本清单；不得改写顺序/标题）。
UNVERIFIED_TITLES = [
    "Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group",
    "Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）",
    "快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点",
    "冷启动 Intent 同进程信箱",
    "车载/记忆真机：任意进度记忆重开暂停+蓝牙续播、断开暂停、正在播不动、反向不触发、开关关；无历史热门（条件）",
    "车载 K7/路由观察：重开暂停后连蓝牙可收事件（启动混音观察）；App 完全未运行/未打开、启动时已连接不主动触发",
    "车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）",
    "通知真机：默认关不弹窗、打开开关才请求允许/拒绝、允许前台/后台、拒绝回关+仍完成、点击落下载页",
    "通知权限已确定无法重置为未询问、勿扰/低电量/通知摘要、重启与系统撤权对账",
    "导出诊断真机：Files 可见/可打开/字段/<5MB/不混收藏；强制空日志环不可构造（L 覆盖）",
    "关于页四项/留存/导出 CTA 真机截图与版本号联动（本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)）",
    "分享系统面板：无链接/签名文案与接收方；M8_SYS_SHARE 只保证入口与截图",
    "G-12 两设备独立（sys.multi.devices）需第二台设备；不可得则登记未验",
    "G-12 覆盖升级保留（sys.multi.overwrite_keep）需同签名覆盖安装",
    "G-12 第二台旧数据升级（FR-MULTI-003，sys.multi.legacy_device）→ M9/未验",
    "深链全目标真机（favorites/recognize/downloads/settings/search/player/未知/坏 URL）",
    "通知点击以外的深链",
    "诊断目录与 iCloud 备份（不在 BackupPolicies.excludedDirectories，本片不改）",
    "播放收藏不自动弹播放页（K5 口径）与空收藏只落空态",
    "FR-SRCH-014 点未收录歌手 → 搜索已填词出结果（真机抽验；模拟器/L 覆盖）",
    "错误文案 20 条评审抽看与真机展示（FR-MULTI-007）",
    "iPad（片 2）与 G-11：FR-IPAD-001~009、PadShell/G-11 未开始",
    "模拟器/Demo 接缝非真机（JZ_DEMO_INTENT/JZ_DEMO_DEEPLINK 仅 DEBUG；模拟器只证同一 Inbox/路由）",
    "真机成品/独立裁判：真机前只有预设备 manifest；device/system checks/runs、judge-s1.md 下一段",
]


# ── 通用工具 ────────────────────────────────────────────────────────────────────────

def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _sha256_bytes(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def _is_str(value) -> bool:
    return isinstance(value, str)


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_bool(value) -> bool:
    return isinstance(value, bool)


def _prefix_of(name: str) -> str:
    if name.startswith(DIAGNOSTICS_PREFIX):
        return "diagnostics"
    if name.startswith(FAVORITES_PREFIX):
        return "favorites"
    return "other"


def _write_json(path: str | Path, payload) -> None:
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}")


def _write_json_quiet(path: str | Path, payload) -> None:
    """selftest 夹具写盘：不打印，保持 --selftest 输出只看 PASS/FAIL。"""
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


# ── 导出诊断文件校验（K9；纯函数） ─────────────────────────────────────────────────────

def validate_diagnostics_report(doc) -> dict:
    """校验一份 `diagnostics-*.json` 的字段/类型/上限/counts 自洽。

    返回 {"field_problems": [...], "limit_problems": [...], "counts_problems": [...]}；
    空列表 = 通过。**只读取文件内容**，不判断产品行为。
    """
    field_problems: list[str] = []
    limit_problems: list[str] = []
    counts_problems: list[str] = []

    def bad_field(code: str) -> None:
        if code not in field_problems:
            field_problems.append(code)

    if not isinstance(doc, dict):
        return {"field_problems": ["root-not-object"], "limit_problems": [], "counts_problems": []}

    for key in REQUIRED_TOP_FIELDS:
        if key not in doc:
            bad_field(f"missing:{key}")

    if "format" in doc and doc.get("format") != DIAGNOSTICS_FORMAT:
        bad_field("bad:format")
    if "schemaVersion" in doc and doc.get("schemaVersion") != DIAGNOSTICS_SCHEMA_VERSION:
        bad_field("bad:schemaVersion")
    if "generatedAt" in doc:
        value = doc.get("generatedAt")
        if not _is_str(value) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z", value or ""):
            bad_field("bad:generatedAt")

    app = doc.get("app")
    if "app" in doc:
        if not isinstance(app, dict):
            bad_field("bad:app")
        else:
            for key in ("version", "build"):
                if not _is_str(app.get(key)) or not app.get(key):
                    bad_field(f"bad:app.{key}")

    device = doc.get("device")
    if "device" in doc:
        if not isinstance(device, dict):
            bad_field("bad:device")
        else:
            for key in ("modelIdentifier", "modelName", "systemName", "systemVersion"):
                if not _is_str(device.get(key)) or not device.get(key):
                    bad_field(f"bad:device.{key}")

    if "lastLaunch" in doc and doc.get("lastLaunch") is not None:
        launch = doc.get("lastLaunch")
        if not isinstance(launch, dict):
            bad_field("bad:lastLaunch")
        else:
            if not _is_str(launch.get("stage")) or not launch.get("stage"):
                bad_field("bad:lastLaunch.stage")
            if not _is_bool(launch.get("cleanExit")):
                bad_field("bad:lastLaunch.cleanExit")

    settings = doc.get("settings")
    if "settings" in doc:
        if not isinstance(settings, dict):
            bad_field("bad:settings")
        else:
            for key in SETTINGS_FIELDS:
                if key not in settings:
                    bad_field(f"missing:settings.{key}")
                    continue
                value = settings.get(key)
                if key in ("appearance", "lyricFont", "playMode"):
                    if not _is_str(value):
                        bad_field(f"bad:settings.{key}")
                elif key in ("recognizeSeconds", "lyricsCacheLimit", "playbackCacheLimit"):
                    if not _is_int(value):
                        bad_field(f"bad:settings.{key}")
                elif key in ("wifiOnlyDownload", "backgroundDownload", "iCloudBackup", "carAutoPlay"):
                    if not _is_bool(value):
                        bad_field(f"bad:settings.{key}")
                elif key == "heartbeatOldShare":
                    if not _is_number(value):
                        bad_field(f"bad:settings.{key}")

    logs = doc.get("logs")
    if "logs" in doc:
        if not isinstance(logs, list):
            bad_field("bad:logs")
            logs = []
        elif len(logs) > MAX_LOG_ENTRIES:
            limit_problems.append(f"logs-over-limit:{len(logs)}>{MAX_LOG_ENTRIES}")
        for index, entry in enumerate(logs):
            if not isinstance(entry, dict):
                bad_field(f"bad:logs[{index}]")
                continue
            for key in LOG_FIELDS:
                if key not in entry or not _is_str(entry.get(key)):
                    bad_field(f"bad:logs[{index}].{key}")
            event = entry.get("event")
            if _is_str(event) and len(event) > MAX_EVENT_CHARS:
                limit_problems.append(f"log-event-over-limit:logs[{index}]")

    failures = doc.get("downloadFailures")
    if "downloadFailures" in doc:
        if not isinstance(failures, list):
            bad_field("bad:downloadFailures")
            failures = []
        elif len(failures) > MAX_FAILURES:
            limit_problems.append(f"failures-over-limit:{len(failures)}>{MAX_FAILURES}")
        for index, entry in enumerate(failures):
            if not isinstance(entry, dict):
                bad_field(f"bad:downloadFailures[{index}]")
                continue
            for key in FAILURE_FIELDS:
                if key not in entry or not _is_str(entry.get(key)):
                    bad_field(f"bad:downloadFailures[{index}].{key}")
            if entry.get("kind") not in FAILURE_KINDS:
                bad_field(f"bad:downloadFailures[{index}].kind")

    favorites = doc.get("favorites")
    if "favorites" in doc:
        if not isinstance(favorites, list):
            bad_field("bad:favorites")
            favorites = []
        elif len(favorites) > MAX_FAVORITES:
            limit_problems.append(f"favorites-over-limit:{len(favorites)}>{MAX_FAVORITES}")
        for index, entry in enumerate(favorites):
            if not isinstance(entry, dict):
                bad_field(f"bad:favorites[{index}]")
                continue
            for key in TRACK_FIELDS:
                if key not in entry or not _is_str(entry.get(key)):
                    bad_field(f"bad:favorites[{index}].{key}")

    recent = doc.get("recentPlays")
    if "recentPlays" in doc:
        if not isinstance(recent, list):
            bad_field("bad:recentPlays")
            recent = []
        elif len(recent) > MAX_RECENT:
            limit_problems.append(f"recent-over-limit:{len(recent)}>{MAX_RECENT}")
        for index, entry in enumerate(recent):
            if not isinstance(entry, dict):
                bad_field(f"bad:recentPlays[{index}]")
                continue
            for key in TRACK_FIELDS:
                if key not in entry or not _is_str(entry.get(key)):
                    bad_field(f"bad:recentPlays[{index}].{key}")

    counts = doc.get("counts")
    if "counts" in doc:
        if not isinstance(counts, dict):
            bad_field("bad:counts")
            counts = {}
        else:
            for key in COUNTS_FIELDS:
                if key not in counts:
                    counts_problems.append(f"missing:counts.{key}")
                    continue
                if key == "truncated":
                    if not _is_bool(counts.get(key)):
                        counts_problems.append("bad:counts.truncated")
                elif not _is_int(counts.get(key)):
                    counts_problems.append(f"bad:counts.{key}")
            if not counts_problems:
                pairs = (
                    ("logsTotal", "logsIncluded", logs if isinstance(logs, list) else None),
                    ("downloadFailuresTotal", "downloadFailuresIncluded",
                     failures if isinstance(failures, list) else None),
                    ("favoritesTotal", "favoritesIncluded",
                     favorites if isinstance(favorites, list) else None),
                    ("recentPlaysTotal", "recentPlaysIncluded",
                     recent if isinstance(recent, list) else None),
                )
                truncated_expected = False
                for total_key, included_key, items in pairs:
                    total = counts.get(total_key)
                    included = counts.get(included_key)
                    if not _is_int(total) or not _is_int(included):
                        continue
                    if total < included:
                        counts_problems.append(f"counts:{total_key}<{included_key}")
                    if items is not None and included != len(items):
                        counts_problems.append(f"counts:{included_key}!={len(items)}")
                    if total > included:
                        truncated_expected = True
                if _is_bool(counts.get("truncated")) and counts.get("truncated") != truncated_expected:
                    counts_problems.append("counts:truncated-mismatch")

    return {"field_problems": field_problems,
            "limit_problems": limit_problems,
            "counts_problems": counts_problems}


def _scan_inputs(paths) -> dict:
    """把目录/文件路径列表展开成 diagnostics / favorites / ignored / missing 四类。"""
    diagnostics: list[Path] = []
    favorites: list[Path] = []
    ignored: list[str] = []
    missing: list[str] = []
    seen: set[str] = set()

    def add(target: Path, kind: str) -> None:
        key = str(target.resolve())
        if key in seen:
            return
        seen.add(key)
        (diagnostics if kind == "diagnostics" else favorites).append(target)

    for raw in paths or []:
        path = Path(str(raw))
        if not path.exists():
            missing.append(str(raw))
            continue
        if path.is_dir():
            for child in sorted(path.iterdir(), key=lambda p: p.name):
                if not child.is_file():
                    continue
                name = child.name
                if name.startswith(DIAGNOSTICS_PREFIX) and name.endswith(".json"):
                    add(child, "diagnostics")
                elif name.startswith(FAVORITES_PREFIX) and name.endswith(".json"):
                    add(child, "favorites")
                else:
                    ignored.append(name)
        elif path.is_file():
            name = path.name
            if name.startswith(DIAGNOSTICS_PREFIX) and name.endswith(".json"):
                add(path, "diagnostics")
            elif name.startswith(FAVORITES_PREFIX) and name.endswith(".json"):
                add(path, "favorites")
            else:
                ignored.append(name)
        else:
            missing.append(str(raw))
    diagnostics.sort(key=lambda p: p.name)
    favorites.sort(key=lambda p: p.name)
    return {"diagnostics": diagnostics, "favorites": favorites,
            "ignored": ignored, "missing": missing}


def scan_export_files(paths, max_bytes: int = DEFAULT_MAX_EXPORT_BYTES,
                      require_diagnostics: bool = True,
                      require_favorites: bool = True,
                      captured_at: str | None = None) -> dict:
    """扫描给定目录/文件里的 `diagnostics-*.json`（纯函数，只读本机文件）。

    - `paths`：目录或文件路径列表（目录只取直接子文件，不递归；目录中 `diagnostics-*.json` /
      `favorites-*.json` 进入扫描，其它文件记 `ignored_files`）。
    - 校验项：可打开（JSON/UTF-8）、format/schemaVersion、K9 必填字段与类型、上限、counts 自洽、
      `bytes < max_bytes`；`favorites-*.json` 仅列名/字节/sha 作为「不混」对照，并检测错名。
    """
    expanded = _scan_inputs(paths)
    issues: list[str] = []
    files: list[dict] = []
    favorites_files: list[dict] = []
    checks: dict[str, dict] = {}

    for raw in expanded["missing"]:
        issues.append(f"path-missing:{raw}")

    diagnostics_docs: list[tuple[str, object]] = []
    for path in expanded["diagnostics"]:
        name = path.name
        entry = {
            "name": name, "path": str(path), "bytes": None, "sha256": None,
            "format": None, "schemaVersion": None, "has_required_fields": False,
            "limits_ok": False, "counts_ok": False, "logs_count": None,
            "failures_count": None, "favorites_count": None, "recent_count": None,
            "size_ok": False, "openable": False, "problems": [],
        }
        try:
            raw = path.read_bytes()
        except OSError as exc:  # noqa: BLE001
            entry["problems"] = [f"unreadable:{type(exc).__name__}"]
            issues.append(f"unreadable:{name}")
            files.append(entry)
            continue
        entry["bytes"] = len(raw)
        entry["sha256"] = _sha256_bytes(raw)
        entry["size_ok"] = len(raw) < max_bytes
        if not entry["size_ok"]:
            issues.append(f"size:{name}:{len(raw)}>={max_bytes}")
        try:
            doc = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            entry["problems"] = [f"openable:{type(exc).__name__}"]
            issues.append(f"openable:{name}")
            files.append(entry)
            continue
        entry["openable"] = True
        diagnostics_docs.append((name, doc))
        if isinstance(doc, dict):
            entry["format"] = doc.get("format")
            entry["schemaVersion"] = doc.get("schemaVersion")
            logs = doc.get("logs")
            failures = doc.get("downloadFailures")
            favorites = doc.get("favorites")
            recent = doc.get("recentPlays")
            entry["logs_count"] = len(logs) if isinstance(logs, list) else None
            entry["failures_count"] = len(failures) if isinstance(failures, list) else None
            entry["favorites_count"] = len(favorites) if isinstance(favorites, list) else None
            entry["recent_count"] = len(recent) if isinstance(recent, list) else None
        validation = validate_diagnostics_report(doc)
        entry["has_required_fields"] = not validation["field_problems"]
        entry["limits_ok"] = not (validation["limit_problems"] or validation["counts_problems"])
        entry["counts_ok"] = not validation["counts_problems"]
        entry["problems"] = (validation["field_problems"] + validation["limit_problems"]
                             + validation["counts_problems"])
        if entry["format"] != DIAGNOSTICS_FORMAT:
            entry["problems"].append(f"format:{(entry['format'])}")
            issues.append(f"format:{name}:{entry['format']!r}")
        if entry["schemaVersion"] != DIAGNOSTICS_SCHEMA_VERSION:
            entry["problems"].append(f"schemaVersion:{(entry['schemaVersion'])}")
            issues.append(f"schema:{name}:{entry['schemaVersion']!r}")
        for problem in validation["field_problems"]:
            issues.append(f"fields:{name}:{problem}")
        for problem in validation["limit_problems"]:
            issues.append(f"limit:{name}:{problem}")
        for problem in validation["counts_problems"]:
            issues.append(f"counts:{name}:{problem}")
        files.append(entry)

    for path in expanded["favorites"]:
        name = path.name
        entry = {"name": name, "path": str(path), "bytes": None, "sha256": None,
                 "looks_like_diagnostics": False}
        try:
            raw = path.read_bytes()
        except OSError as exc:  # noqa: BLE001
            issues.append(f"unreadable:{name}")
            favorites_files.append(entry)
            continue
        entry["bytes"] = len(raw)
        entry["sha256"] = _sha256_bytes(raw)
        try:
            doc = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            doc = None
        if isinstance(doc, dict) and doc.get("format") == DIAGNOSTICS_FORMAT:
            entry["looks_like_diagnostics"] = True
            issues.append(f"favorites-misnamed-diagnostics:{name}")
        favorites_files.append(entry)

    if require_diagnostics and not files:
        issues.append("no-diagnostics-file")
    if require_favorites and not favorites_files:
        issues.append("no-favorites-file")

    fields_ok = bool(files) and all(
        f["openable"] and f["has_required_fields"] and f["limits_ok"]
        and f["format"] == DIAGNOSTICS_FORMAT
        and f["schemaVersion"] == DIAGNOSTICS_SCHEMA_VERSION
        for f in files)
    size_ok = bool(files) and all(f["size_ok"] for f in files)
    no_mix = (bool(files) and bool(favorites_files)
              and all(f["openable"] and f["has_required_fields"] for f in files)
              and not any(x.startswith("favorites-misnamed-diagnostics:") for x in issues)
              and not any(x.startswith("no-favorites-file") for x in issues))
    checks["sys.export.fields"] = {
        "ok": fields_ok,
        "note": f"{sum(1 for f in files if f['openable'] and f['has_required_fields'] and f['limits_ok'])}/{len(files)} 份字段/格式/schema/上限通过",
    }
    checks["sys.export.size_ok"] = {
        "ok": size_ok,
        "note": f"{sum(1 for f in files if f['size_ok'])}/{len(files)} 份 < {max_bytes} 字节；最大 {max((f['bytes'] or 0) for f in files) if files else 0}",
    }
    checks["sys.export.no_mix_favorites"] = {
        "ok": no_mix,
        "note": f"diagnostics-* {len(files)} 份 / favorites-* {len(favorites_files)} 份；前缀分离、互不冒充",
    }

    return {
        "kind": "export-scan",
        "schema": 1,
        "tool": "device_system_evidence.py",
        "captured_at": captured_at,
        "scanned": [str(p) for p in (paths or [])],
        "max_bytes": max_bytes,
        "files": files,
        "favorites_files": favorites_files,
        "ignored_files": expanded["ignored"],
        "issues": issues,
        "checks": checks,
        "ok": not issues,
    }


# ── 人工报告解析（markdown：表格行或行式；纯函数） ──────────────────────────────────────

CHECK_ID_RE = re.compile(r"sys\.[a-z0-9_]+(?:\.[a-z0-9_]+)+")
TABLE_ROW_RE = re.compile(
    r"^\s*\|\s*(?P<id>sys\.[a-z0-9_]+(?:\.[a-z0-9_]+)+)\s*\|\s*"
    r"(?P<status>pass|fail|unverified)\b\s*\|\s*(?P<detail>.*?)\s*\|\s*$",
    re.IGNORECASE,
)
LINE_ROW_RE = re.compile(
    r"^\s*(?:[-*]\s*)?(?P<id>sys\.[a-z0-9_]+(?:\.[a-z0-9_]+)+)\s*[:：]\s*"
    r"(?P<status>pass|fail|unverified)\b\s*(?:[—–\-|:：]\s*)?(?P<detail>.*)$",
    re.IGNORECASE,
)
META_RE = re.compile(
    r"^\s*(?:[-*]\s*)?(?P<key>captured_at|operator|device|app_build|round|notes)\s*[:：]\s*(?P<value>.*)$",
    re.IGNORECASE,
)
ISO_RE = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:[+-]\d{2}:\d{2}|Z)$")


def _clean_detail(raw: str) -> str:
    detail = (raw or "").strip()
    detail = detail.strip("|").strip()
    return detail


def parse_manual_report(text: str, expected_ids=None) -> dict:
    """解析人工报告 markdown；返回 checks/issues/missing/unknown/counts。

    规则（与 checklist §4.4 一致）：
    - 表格：`| sys.x.y | pass|fail|unverified | detail |`；行式：`sys.x.y: pass — detail`；
    - 元信息：`- captured_at: <ISO8601 带时区>`、`- operator: ...`（必填）；`device`/`app_build` 可选；
    - 36 项人工 check 全部要出现（缺 → `missing:<id>`）；未知 id → `unknown:<id>`；重复 → `duplicate:<id>`；
    - 必需项：非 pass（fail/unverified）→ issue；`fail`/`unverified` 缺 detail → issue；
    - 条件项（CONDITIONAL_CHECK_IDS）可写 `unverified`（附原因）；延后项（DEFERRED_CHECK_IDS）必须
      `unverified`（写 pass → issue）；
    - 状态不是 pass/fail/unverified 的 `sys.` 行 → `malformed:<id>`；
    - 顶层 `ok = not issues`。`checks[].ok` 仅在 `status == "pass"` 时为 true。
    """
    expected = list(MANUAL_CHECK_IDS if expected_ids is None else expected_ids)
    issues: list[str] = []
    rows: dict[str, dict] = {}
    order: list[str] = []
    unknown: list[str] = []
    duplicates: list[str] = []
    meta: dict[str, str] = {}
    malformed: list[str] = []
    seen_sys_line = False

    for lineno, raw_line in enumerate(text.replace("\r\n", "\n").replace("\r", "\n").split("\n"), 1):
        line = raw_line.strip()
        if not line:
            continue
        if line.startswith("#") or line.startswith("<!--") or line.startswith(">"):
            continue
        meta_match = META_RE.match(line)
        if meta_match and not CHECK_ID_RE.search(line.split(":", 1)[0]):
            key = meta_match.group("key").lower()
            value = meta_match.group("value").strip()
            if key not in meta:
                meta[key] = value
            continue
        row_match = TABLE_ROW_RE.match(line) or LINE_ROW_RE.match(line)
        if row_match:
            cid = row_match.group("id")
            status = row_match.group("status").lower()
            detail = _clean_detail(row_match.group("detail"))
            seen_sys_line = True
            if cid in rows:
                duplicates.append(cid)
                issues.append(f"duplicate:{cid}")
                continue
            rows[cid] = {"id": cid, "status": status, "note": detail,
                         "required": cid in expected,
                         "conditional": cid in CONDITIONAL_CHECK_IDS,
                         "deferred": cid in DEFERRED_CHECK_IDS}
            order.append(cid)
            if cid not in expected:
                unknown.append(cid)
            continue
        if CHECK_ID_RE.search(line):
            seen_sys_line = True
            token = CHECK_ID_RE.search(line).group(0)
            malformed.append(f"line{lineno}:{token}")
            issues.append(f"malformed:{token}:line{lineno}")

    capture = meta.get("captured_at", "")
    if not capture:
        issues.append("missing-meta:captured_at")
    elif not ISO_RE.match(capture):
        issues.append(f"bad-meta:captured_at:{capture}")
    if not meta.get("operator", "").strip():
        issues.append("missing-meta:operator")

    checks: list[dict] = []
    missing: list[str] = []
    unverified_ids: list[str] = []
    for cid in expected:
        row = rows.get(cid)
        if row is None:
            missing.append(cid)
            issues.append(f"missing:{cid}")
            checks.append({"id": cid, "ok": False, "status": "missing", "note": "未在人工报告出现",
                           "required": True,
                           "conditional": cid in CONDITIONAL_CHECK_IDS,
                           "deferred": cid in DEFERRED_CHECK_IDS})
            continue
        status = row["status"]
        note = row["note"]
        if status == "pass":
            if cid in DEFERRED_CHECK_IDS:
                issues.append(f"deferred-cannot-pass:{cid}")
        elif status == "fail":
            issues.append(f"fail:{cid}")
        else:  # unverified
            if cid in CONDITIONAL_CHECK_IDS or cid in DEFERRED_CHECK_IDS:
                unverified_ids.append(cid)
            else:
                issues.append(f"unverified-not-accepted:{cid}")
        if status in ("fail", "unverified") and not note:
            issues.append(f"missing-detail:{cid}")
        checks.append({"id": cid, "ok": status == "pass", "status": status, "note": note,
                       "required": True,
                       "conditional": cid in CONDITIONAL_CHECK_IDS,
                       "deferred": cid in DEFERRED_CHECK_IDS})
    for cid in order:
        if cid in expected:
            continue
        row = rows[cid]
        issues.append(f"unknown:{cid}")
        checks.append({"id": cid, "ok": row["status"] == "pass", "status": row["status"],
                       "note": row["note"], "required": False,
                       "conditional": False, "deferred": False})

    counts = {
        "expected": len(expected),
        "present": sum(1 for cid in expected if cid in rows),
        "pass": sum(1 for row in rows.values() if row["status"] == "pass" and row["required"]),
        "fail": sum(1 for row in rows.values() if row["status"] == "fail" and row["required"]),
        "unverified": sum(1 for row in rows.values()
                          if row["status"] == "unverified" and row["required"]),
        "missing": len(missing),
        "unknown": len(unknown),
        "malformed": len(malformed),
    }
    return {
        "kind": "manual-report",
        "schema": 1,
        "present": True,
        "captured_at": capture or None,
        "operator": meta.get("operator", "") or None,
        "device": meta.get("device", "") or None,
        "app_build": meta.get("app_build", "") or None,
        "round": meta.get("round", "") or None,
        "checks": checks,
        "issues": issues,
        "missing": missing,
        "unknown": unknown,
        "duplicate": duplicates,
        "malformed": malformed,
        "unverified_ids": unverified_ids,
        "counts": counts,
        "ok": not issues,
    }


# ── 导出目录 / 快照（HouseArrest 只读） ────────────────────────────────────────────────

def _export_entry(name: str, raw: bytes | None) -> dict:
    entry = {"name": name, "bytes": None, "sha256": None, "prefix": _prefix_of(name),
             "read_ok": raw is not None}
    if raw is not None:
        entry["bytes"] = len(raw)
        entry["sha256"] = _sha256_bytes(raw)
    return entry


def _empty_exports(present: bool, readable: bool, parse_error: str | None) -> dict:
    return {"directory": EXPORT_DIR_NAME, "remote": EXPORT_DIR_REMOTE,
            "present": present, "readable": readable, "files": [],
            "diagnostics": [], "favorites": [], "other": [], "parse_error": parse_error}


async def collect_exports(svc) -> dict:
    """只读列 `/Documents/诊断`：文件级 name/bytes/sha256 + 前缀分类；不删不改。"""
    docs = await rec_ev.listdir(svc, "/Documents")
    if docs is None:
        return _empty_exports(False, False, "documents-listdir-failed")
    if EXPORT_DIR_NAME not in docs:
        return _empty_exports(False, True, None)
    names = await rec_ev.listdir(svc, EXPORT_DIR_REMOTE)
    if names is None:
        return _empty_exports(True, False, "listdir-failed")
    files: list[dict] = []
    diagnostics: list[dict] = []
    favorites: list[dict] = []
    other: list[dict] = []
    errors: list[str] = []
    for name in names:
        raw = await rec_ev.pull_bytes(svc, f"{EXPORT_DIR_REMOTE}/{name}")
        entry = _export_entry(name, raw)
        files.append(entry)
        if entry["prefix"] == "diagnostics":
            diagnostics.append(entry)
        elif entry["prefix"] == "favorites":
            favorites.append(entry)
        else:
            other.append(entry)
        if raw is None:
            errors.append(f"pull-failed:{name}")
    return {"directory": EXPORT_DIR_NAME, "remote": EXPORT_DIR_REMOTE,
            "present": True, "readable": True, "files": files,
            "diagnostics": diagnostics, "favorites": favorites, "other": other,
            "parse_error": ";".join(errors) if errors else None}


async def snapshot_system(svc) -> dict:
    """M8 pre/post 基线快照：复用 `device_sleep_evidence.snapshot` + 导出目录摘要。"""
    base = await sleep_ev.snapshot(svc)
    exports = await collect_exports(svc)
    out = {
        "captured_at": base.get("captured_at") or _iso_now(),
        "tool": "device_system_evidence.py",
        "mode": "m8-system-pre-post",
        "bundle": BUNDLE,
        "app": {"bundle": BUNDLE, "container_readable": True},
    }
    for key, value in base.items():
        if key in ("captured_at", "tool", "bundle"):
            continue
        out[key] = value
    out["exports"] = exports
    return out


def playback_quiet(snap: dict, limit: float = 3.0) -> bool:
    """收尾静默口径：无断点/位置 < 3s/自然播完。

    r2（2026-12-20）起重开一律恢复为暂停态、不自动播；本口径仅用于 pre/post 的
    「不推进/不污染 recent」基线，不再表示「不记住当前曲」（位置 0 的暂停记忆仍算静默）。
    """
    playback = snap.get("playback_snapshot") if isinstance(snap, dict) else None
    if not isinstance(playback, dict):
        return False
    if playback.get("parse_error"):
        return False
    position = playback.get("position")
    if position is None:
        return True
    if not _is_number(position):
        return False
    if playback.get("completed_naturally") is True:
        return True
    return float(position) < limit


def snapshot_baseline_issues(snap) -> list[str]:
    """pre 基线校验（M7 收尾状态；见 checklist §2.2）。空列表 = 通过。"""
    issues: list[str] = []
    if not isinstance(snap, dict):
        return ["snapshot:not-object"]
    for key in ("captured_at", "settings", "favorites", "downloads", "search_history",
                "recent_plays", "recognize_history", "heartbeat", "playback_snapshot",
                "legacy", "caches", "exports"):
        if key not in snap:
            issues.append(f"missing-section:{key}")
    if not snap.get("captured_at"):
        issues.append("missing:captured_at")

    settings = snap.get("settings") or {}
    values = settings.get("values") if isinstance(settings, dict) else None
    if settings.get("parse_error"):
        issues.append(f"parse-error:settings:{settings.get('parse_error')}")
    if not isinstance(values, dict) or not values:
        issues.append("settings:values-empty")
    else:
        for key in ("appearance", "playMode", "recognizeSeconds"):
            if key not in values:
                issues.append(f"settings:missing:{key}")
    if isinstance(values, dict) and "carAutoPlay" in values:
        if values.get("carAutoPlay") is not True:
            issues.append("settings:carAutoPlay-not-on")
    # r2：预基线可以还没有新键（旧 Settings.json 无此键），若已有则必须默认关。
    if isinstance(values, dict) and "downloadNotifications" in values:
        if values.get("downloadNotifications") is not False:
            issues.append("settings:downloadNotifications-not-off")

    favorites = snap.get("favorites") or {}
    if isinstance(favorites, dict):
        if favorites.get("parse_error"):
            issues.append(f"parse-error:favorites:{favorites.get('parse_error')}")
        if favorites.get("count") != 1:
            issues.append(f"favorites:count!=1:{favorites.get('count')!r}")
        if not favorites.get("titles"):
            issues.append("favorites:titles-empty")
    else:
        issues.append("favorites:not-object")

    downloads = snap.get("downloads") or {}
    if isinstance(downloads, dict):
        if downloads.get("parse_error"):
            issues.append(f"parse-error:downloads:{downloads.get('parse_error')}")
        if downloads.get("completed_count") != 0:
            issues.append(f"downloads:completed_count!=0:{downloads.get('completed_count')!r}")
    else:
        issues.append("downloads:not-object")

    for key, expected_field in (("search_history", "count"), ("recent_plays", "count"),
                                ("recognize_history", "count")):
        section = snap.get(key) or {}
        if isinstance(section, dict):
            if section.get("parse_error"):
                issues.append(f"parse-error:{key}:{section.get('parse_error')}")
            if section.get(expected_field) != 0:
                issues.append(f"{key}:count!=0:{section.get(expected_field)!r}")
        else:
            issues.append(f"{key}:not-object")

    heartbeat = snap.get("heartbeat") or {}
    if isinstance(heartbeat, dict):
        if heartbeat.get("parse_error"):
            issues.append(f"parse-error:heartbeat:{heartbeat.get('parse_error')}")
        if heartbeat.get("disliked_songs_count") != 0:
            issues.append(f"heartbeat:disliked_songs!=0:{heartbeat.get('disliked_songs_count')!r}")
        if heartbeat.get("disliked_artists_count") != 0:
            issues.append(f"heartbeat:disliked_artists!=0:{heartbeat.get('disliked_artists_count')!r}")
        if not _is_int(heartbeat.get("events_count")):
            issues.append("heartbeat:events_count-missing")
    else:
        issues.append("heartbeat:not-object")

    if not playback_quiet(snap):
        playback = snap.get("playback_snapshot") or {}
        issues.append(f"playback-not-quiet:position={playback.get('position')!r}")

    legacy = snap.get("legacy") or {}
    if isinstance(legacy, dict):
        if legacy.get("parse_error"):
            issues.append(f"parse-error:legacy:{legacy.get('parse_error')}")
        sha = legacy.get("downloads_sha256")
        if not (_is_str(sha) and re.fullmatch(r"[0-9a-f]{64}", sha or "")):
            issues.append("legacy:downloads_sha256-not-64hex")
        record_count = legacy.get("legacy_record_count")
        if not _is_int(record_count) or record_count <= 0:
            issues.append(f"legacy:record-count-not-positive:{record_count!r}")
        music = (legacy.get("file_counts") or {}).get("Download/Music")
        if not _is_int(music) or music <= 0:
            issues.append(f"legacy:Download/Music-not-positive:{music!r}")
    else:
        issues.append("legacy:not-object")

    caches = snap.get("caches") or {}
    if isinstance(caches, dict):
        for key in ("discover", "images", "media"):
            section = caches.get(key) or {}
            if section.get("file_count") != 0:
                issues.append(f"caches:{key}-not-empty:{section.get('file_count')!r}")
        url_cache = caches.get("url_cache") or {}
        if url_cache.get("present") is not False:
            issues.append("caches:url-cache-present")
    else:
        issues.append("caches:not-object")

    exports = snap.get("exports") or {}
    if isinstance(exports, dict):
        if exports.get("parse_error"):
            issues.append(f"parse-error:exports:{exports.get('parse_error')}")
        if exports.get("readable") is not True:
            issues.append("exports:not-readable")
        if not isinstance(exports.get("files"), list):
            issues.append("exports:files-missing")
        else:
            for entry in exports.get("files", []):
                if not isinstance(entry, dict) or not entry.get("read_ok", True):
                    issues.append(f"exports:file-read-failed:{(entry or {}).get('name')}")
    else:
        issues.append("exports:not-object")

    return issues


def _norm_exports_files(snap: dict) -> list[dict]:
    exports = snap.get("exports") if isinstance(snap, dict) else None
    if not isinstance(exports, dict):
        return []
    out = []
    for entry in exports.get("files", []) or []:
        if isinstance(entry, dict):
            out.append({"name": entry.get("name"), "bytes": entry.get("bytes"),
                        "sha256": entry.get("sha256"), "prefix": entry.get("prefix")})
    out.sort(key=lambda item: (str(item.get("name")), item.get("prefix") or ""))
    return out


def compare_snapshots(pre: dict, post: dict) -> dict:
    """pre/post 对比：`sys.post.restored`（恢复初始状态）与 `sys.pre.baseline`。"""
    issues: list[str] = []

    def same(label: str, a, b) -> bool:
        if a != b:
            issues.append(f"{label}: {a!r} != {b!r}")
            return False
        return True

    pre_fav = pre.get("favorites") or {}
    post_fav = post.get("favorites") or {}
    same("favorites.count", pre_fav.get("count"), post_fav.get("count"))
    same("favorites.titles", pre_fav.get("titles"), post_fav.get("titles"))

    pre_dl = pre.get("downloads") or {}
    post_dl = post.get("downloads") or {}
    same("downloads.completed_count", pre_dl.get("completed_count"), post_dl.get("completed_count"))
    same("downloads.titles", pre_dl.get("titles"), post_dl.get("titles"))

    pre_settings = (pre.get("settings") or {}).get("values") or {}
    post_settings = (post.get("settings") or {}).get("values") or {}
    for key in sorted(set(pre_settings) | set(post_settings)):
        pre_value = pre_settings.get(key)
        post_value = post_settings.get(key)
        # r2：旧 Settings.json 没有 downloadNotifications 键；缺省等价于默认 false（关），
        # 便于 pre 无键、post 写完 false 时仍算恢复初始状态。
        if key == "downloadNotifications":
            pre_value = False if pre_value is None else pre_value
            post_value = False if post_value is None else post_value
        if pre_value != post_value:
            issues.append(f"settings-changed:{key}: {pre_value!r} != {post_value!r}")
    if post_settings.get("downloadNotifications", False) is not False:
        issues.append(f"settings:downloadNotifications-not-off:{post_settings.get('downloadNotifications')!r}")

    pre_exports = _norm_exports_files(pre)
    post_exports = _norm_exports_files(post)
    same("exports.files", pre_exports, post_exports)

    pre_legacy = pre.get("legacy") or {}
    post_legacy = post.get("legacy") or {}
    for key in ("downloads_sha256", "legacy_record_count", "file_counts"):
        if pre_legacy.get(key) != post_legacy.get(key):
            issues.append(f"legacy-changed:{key}: {pre_legacy.get(key)!r} != {post_legacy.get(key)!r}")

    for key in ("search_history", "recent_plays", "recognize_history"):
        post_count = (post.get(key) or {}).get("count")
        if post_count != 0:
            issues.append(f"{key}:post-count!=0:{post_count!r}")

    pre_hb = pre.get("heartbeat") or {}
    post_hb = post.get("heartbeat") or {}
    pre_events = pre_hb.get("events_count")
    post_events = post_hb.get("events_count")
    if not _is_int(pre_events) or not _is_int(post_events) or post_events < pre_events:
        issues.append(f"heartbeat:events-decreased:{pre_events!r}->{post_events!r}")
    if post_hb.get("disliked_songs_count") != 0:
        issues.append(f"heartbeat:disliked_songs!=0:{post_hb.get('disliked_songs_count')!r}")
    if post_hb.get("disliked_artists_count") != 0:
        issues.append(f"heartbeat:disliked_artists!=0:{post_hb.get('disliked_artists_count')!r}")

    if not playback_quiet(post):
        playback = post.get("playback_snapshot") or {}
        issues.append(f"post-playback-not-quiet:position={playback.get('position')!r}")

    post_caches = post.get("caches") or {}
    for key in ("discover", "images", "media"):
        if (post_caches.get(key) or {}).get("file_count") != 0:
            issues.append(f"caches:post-{key}-not-empty:{(post_caches.get(key) or {}).get('file_count')!r}")
    if (post_caches.get("url_cache") or {}).get("present") is not False:
        issues.append("caches:post-url-cache-present")

    pre_issues = snapshot_baseline_issues(pre)
    post_restored_ok = not issues
    return {
        "kind": "snapshot-compare",
        "schema": 1,
        "tool": "device_system_evidence.py",
        "pre_captured_at": pre.get("captured_at") if isinstance(pre, dict) else None,
        "post_captured_at": post.get("captured_at") if isinstance(post, dict) else None,
        "checks": {
            "sys.pre.baseline": {"ok": not pre_issues, "note": "; ".join(pre_issues) or "pre 基线有效"},
            "sys.post.restored": {"ok": post_restored_ok, "note": "; ".join(issues) or "post 与 pre 基线一致"},
        },
        "issues": issues,
        "pre_issues": pre_issues,
        "ok": post_restored_ok and not pre_issues,
    }


# ── 汇总 checks.json（assemble） ───────────────────────────────────────────────────────

def _load_json_file(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8")), None
    except FileNotFoundError:
        return None, "missing"
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        return None, f"unreadable:{type(exc).__name__}"


def _run_manifest(root: Path, rel_path: str) -> tuple[dict | None, str | None]:
    return _load_json_file(root / rel_path)


def _manifest_steps(manifest: dict) -> dict[str, dict]:
    steps: dict[str, dict] = {}
    for row in manifest.get("results", []) or []:
        if isinstance(row, dict) and isinstance(row.get("id"), str):
            steps[row["id"]] = row
    return steps


def assemble_checks(evidence_root: str | Path = DEFAULT_EVIDENCE_ROOT,
                    manual_report_path: str | Path | None = None,
                    export_scan_path: str | Path | None = None,
                    captured_at: str | None = None) -> dict:
    """把 `device/system/` 下的证据汇总成 `checks.json`（纯文件读取；不连设备）。"""
    root = Path(evidence_root)
    issues: list[str] = []
    checks: list[dict] = []
    runs: list[dict] = []
    unverified_ids: list[str] = []

    # 1) 场景 manifest → runs + 自动 checks
    manifests: dict[str, dict | None] = {}
    steps_by_run: dict[str, dict[str, dict]] = {}
    for run_id, case, rel in EXPECTED_RUNS:
        manifest, error = _run_manifest(root, rel)
        manifests[run_id] = manifest
        if manifest is None:
            runs.append({"id": run_id, "case": case, "status": "MISSING", "verdict": "MISSING",
                         "passed": 0, "total": 0, "captured_at": None, "manifest": rel})
            issues.append(f"run:{run_id}:manifest-{error}")
            steps_by_run[run_id] = {}
            continue
        results = [row for row in (manifest.get("results") or []) if isinstance(row, dict)]
        passed = sum(1 for row in results if row.get("ok"))
        total = len(results)
        verdict = manifest.get("verdict") or ("PASS" if total and passed == total else "FAIL")
        status = "PASS" if verdict == "PASS" and total and passed == total else "FAIL"
        runs.append({"id": run_id, "case": manifest.get("case", case), "status": status,
                     "verdict": verdict, "passed": passed, "total": total,
                     "captured_at": manifest.get("captured_at"), "manifest": rel})
        if status != "PASS":
            issues.append(f"run:{run_id}:{status}:{passed}/{total}")
        steps_by_run[run_id] = _manifest_steps(manifest)

    for cid in AUTO_CHECK_IDS:
        if cid in ("sys.pre.baseline", "sys.post.restored", "sys.export.fields",
                   "sys.export.size_ok", "sys.export.no_mix_favorites"):
            continue  # 由 snapshot / export-scan 判定（下方按 AUTO_CHECK_IDS 顺序补齐）
        reqs = MANIFEST_CHECKS.get(cid)
        if reqs is None:
            continue
        ok = True
        notes: list[str] = []
        for run_id, step_ids in reqs:
            steps = steps_by_run.get(run_id, {})
            for step_id in step_ids:
                row = steps.get(step_id)
                if row is None:
                    ok = False
                    notes.append(f"{run_id}:{step_id}:missing")
                elif not row.get("ok"):
                    ok = False
                    notes.append(f"{run_id}:{step_id}:FAIL")
        if ok:
            notes = ["scenario steps ok"]
        checks.append({"id": cid, "ok": ok, "note": "; ".join(notes)})

    # 2) export-scan → 3 个 export 自动 check
    scan_path = Path(export_scan_path) if export_scan_path else root / "d_e" / "export-scan.json"
    scan, scan_error = _load_json_file(scan_path)
    if scan is None:
        issues.append(f"export-scan:{scan_error}")
        scan = {}
    scan_checks = scan.get("checks") if isinstance(scan, dict) else None
    if isinstance(scan, dict) and scan.get("issues"):
        for item in scan.get("issues", []):
            issues.append(f"export-scan:{item}")
    for cid in ("sys.export.fields", "sys.export.size_ok", "sys.export.no_mix_favorites"):
        entry = scan_checks.get(cid) if isinstance(scan_checks, dict) else None
        ok = bool(isinstance(entry, dict) and entry.get("ok"))
        note = entry.get("note") if isinstance(entry, dict) else "export-scan 缺失"
        if scan is None or not isinstance(entry, dict):
            ok = False
            note = note or "export-scan 缺失"
        checks.append({"id": cid, "ok": ok, "note": note or ""})

    # 3) snapshots → pre.baseline / post.restored
    pre_path = root / "pre" / "snapshot.json"
    post_path = root / "post" / "snapshot.json"
    pre, pre_error = _load_json_file(pre_path)
    post, post_error = _load_json_file(post_path)
    if pre is None:
        issues.append(f"snapshot:pre:{pre_error}")
    if post is None:
        issues.append(f"snapshot:post:{post_error}")
    if pre is None or post is None:
        pre_issues = ["snapshot:pre:missing"] if pre is None else snapshot_baseline_issues(pre)
        post_issues = ["snapshot:post:missing"] if post is None else ["snapshot:pre:missing"]
    else:
        compare = compare_snapshots(pre, post)
        pre_issues = compare["pre_issues"]
        post_issues = compare["issues"]
    for item in pre_issues:
        issues.append(f"pre:{item}")
    for item in post_issues:
        issues.append(f"post:{item}")
    checks.append({"id": "sys.pre.baseline", "ok": not pre_issues,
                   "note": "; ".join(pre_issues) or "pre 基线有效"})
    checks.append({"id": "sys.post.restored", "ok": not post_issues,
                   "note": "; ".join(post_issues) or "post 与 pre 基线一致"})

    # 4) 人工报告 → 人工 36 项
    md_path = Path(manual_report_path) if manual_report_path else root / "manual-report.md"
    manual: dict | None = None
    if md_path.exists():
        try:
            manual = parse_manual_report(md_path.read_text(encoding="utf-8"))
        except OSError as exc:  # noqa: BLE001
            issues.append(f"manual-report:unreadable:{type(exc).__name__}")
        if manual is not None:
            for item in manual["issues"]:
                issues.append(f"manual:{item}")
    else:
        issues.append("manual-report:missing")
    manual_by_id = {row["id"]: row for row in (manual or {}).get("checks", [])}
    for cid in MANUAL_CHECK_IDS:
        row = manual_by_id.get(cid)
        if row is None:
            if cid in DEFERRED_CHECK_IDS:
                continue
            checks.append({"id": cid, "ok": False, "note": "manual-report 缺失/缺项"})
            continue
        if cid in DEFERRED_CHECK_IDS:
            if row["status"] == "unverified":
                unverified_ids.append(cid)
            continue
        if cid in CONDITIONAL_CHECK_IDS and row["status"] == "unverified":
            unverified_ids.append(cid)
            continue
        checks.append({"id": cid, "ok": row["status"] == "pass",
                       "note": (row.get("note") or row["status"])[:500]})

    # 5) 按 AUTO → MANUAL 顺序稳定排序，并补全缺失（防扫描顺序变化）
    order = {cid: index for index, cid in enumerate(ALL_CHECK_IDS)}
    checks.sort(key=lambda row: order.get(row["id"], len(order)))
    present = {row["id"] for row in checks}
    skipped = set(unverified_ids) | DEFERRED_CHECK_IDS
    for cid in ALL_CHECK_IDS:
        if cid in skipped or cid in present:
            continue
        checks.append({"id": cid, "ok": False, "note": "assemble:check-missing"})
        issues.append(f"assemble:check-missing:{cid}")
    checks.sort(key=lambda row: order.get(row["id"], len(order)))

    # 去重保序
    deduped_issues: list[str] = []
    for item in issues:
        if item not in deduped_issues:
            deduped_issues.append(item)

    all_ok = bool(checks) and all(row.get("ok") for row in checks)
    return {
        "kind": "m8-system-checks",
        "schema": 1,
        "tool": "device_system_evidence.py",
        "generated_at": captured_at or _iso_now(),
        "evidence_root": str(root),
        "check_ids": list(ALL_CHECK_IDS),
        "checks": checks,
        "runs": runs,
        "issues": deduped_issues,
        "unverified": list(UNVERIFIED_TITLES),
        "unverified_ids": unverified_ids,
        "ok": all_ok and not deduped_issues,
    }


# ── 设备侧：拉取导出目录（只读） ───────────────────────────────────────────────────────

async def pull_exports(svc, dest: str | Path) -> dict:
    """把 `/Documents/诊断` 的 diagnostics-*/favorites-* 原样拉到本机（只读设备）。"""
    out_dir = Path(dest)
    names = await rec_ev.listdir(svc, EXPORT_DIR_REMOTE)
    result = {"kind": "exports-pull", "schema": 1, "tool": "device_system_evidence.py",
              "captured_at": _iso_now(), "from": EXPORT_DIR_REMOTE, "dest": str(out_dir),
              "files": [], "skipped": [], "issues": [], "ok": False}
    if names is None:
        result["issues"].append("exports-dir-unreadable")
        return result
    out_dir.mkdir(parents=True, exist_ok=True)
    for name in names:
        prefix = _prefix_of(name)
        if prefix not in ("diagnostics", "favorites") or not name.endswith(".json"):
            result["skipped"].append(name)
            continue
        raw = await rec_ev.pull_bytes(svc, f"{EXPORT_DIR_REMOTE}/{name}")
        if raw is None:
            result["issues"].append(f"pull-failed:{name}")
            continue
        target = out_dir / name
        target.write_bytes(raw)
        result["files"].append({"name": name, "bytes": len(raw), "sha256": _sha256_bytes(raw),
                                "prefix": prefix, "path": str(target)})
    result["ok"] = not result["issues"]
    return result


# ── 自测（合成夹具；不连手机、不联网、不写仓库） ────────────────────────────────────────

def _good_report() -> dict:
    return {
        "format": DIAGNOSTICS_FORMAT,
        "schemaVersion": DIAGNOSTICS_SCHEMA_VERSION,
        "generatedAt": "2026-12-20T02:00:00Z",
        "app": {"version": "2.5.2", "build": "4"},
        "device": {"modelIdentifier": "iPhone15,2", "modelName": "iPhone 15 Pro",
                   "systemName": "iOS", "systemVersion": "27.2.1"},
        "lastLaunch": {"stage": "ready", "cleanExit": True},
        "settings": {
            "appearance": "system", "lyricFont": "system", "recognizeSeconds": 12,
            "wifiOnlyDownload": True, "backgroundDownload": True, "iCloudBackup": False,
            "lyricsCacheLimit": 200, "playbackCacheLimit": 50, "carAutoPlay": True,
            "heartbeatOldShare": 0.35, "playMode": "listLoop",
        },
        "logs": [
            {"level": "info", "at": "2026-12-20T01:59:58Z", "event": "intent.route:search"},
            {"level": "info", "at": "2026-12-20T01:59:59Z", "event": "diagnostics.export:ok:1234"},
        ],
        "downloadFailures": [
            {"title": "晴天", "artist": "周杰伦", "kind": "failed",
             "failureCode": "network", "reason": "现在没有网络，稍后再试"},
        ],
        "favorites": [
            {"title": "你比从前快乐", "artist": "程小实", "album": "专辑",
             "platform": "netease", "trackID": "netease_157588"},
        ],
        "recentPlays": [
            {"title": "你比从前快乐", "artist": "程小实", "album": "专辑",
             "platform": "netease", "trackID": "netease_157588"},
        ],
        "counts": {
            "logsTotal": 2, "logsIncluded": 2,
            "downloadFailuresTotal": 1, "downloadFailuresIncluded": 1,
            "favoritesTotal": 1, "favoritesIncluded": 1,
            "recentPlaysTotal": 1, "recentPlaysIncluded": 1,
            "truncated": False,
        },
    }


def _good_report_bytes() -> bytes:
    return json.dumps(_good_report(), ensure_ascii=False, indent=2).encode("utf-8")


def _make_snapshot(captured_at: str, *, favorites=None, downloads=0, search=0,
                   recent=0, recognize=0, events=100, disliked_songs=0,
                   disliked_artists=0, exports_files=None, position=0.4,
                   legacy_music=688, car_auto_play=True, play_mode="listLoop",
                   appearance="system", media_cache=0, legacy_sha=None,
                   legacy_record_count=688) -> dict:
    files = exports_files or []
    return {
        "captured_at": captured_at,
        "tool": "device_system_evidence.py",
        "mode": "m8-system-pre-post",
        "bundle": BUNDLE,
        "app": {"bundle": BUNDLE, "container_readable": True},
        "settings": {
            "present": True, "parse_error": None,
            "values": {
                "appearance": appearance, "backgroundDownload": True, "carAutoPlay": car_auto_play,
                "downloadFolderBookmark": {"kind": "data", "base64_bytes_len": 0},
                "downloadFolderName": "", "heartbeatOldShare": 0.35, "iCloudBackup": False,
                "lyricFont": "system", "lyricOffsetBySong": {}, "lyricOffsetMs": 0,
                "lyricsCacheLimit": 200, "playMode": play_mode, "playbackCacheLimit": 50,
                "quality": "lossless", "recognizeSeconds": 12, "wifiOnlyDownload": True,
            },
        },
        "favorites": {"present": True, "count": len(favorites or ["你比从前快乐"]),
                      "titles": list(favorites or ["你比从前快乐"]), "parse_error": None},
        "downloads": {"present": True, "count": downloads, "completed_count": downloads,
                      "titles": [f"下载{i}" for i in range(downloads)], "parse_error": None},
        "search_history": {"present": True, "count": search, "keywords": [], "parse_error": None},
        "recent_plays": {"present": True, "count": recent,
                         "titles": [f"近期{i}" for i in range(recent)], "parse_error": None},
        "recognize_history": {"present": True, "count": recognize,
                              "titles": [f"识曲{i}" for i in range(recognize)], "parse_error": None},
        "heartbeat": {"present": True, "parse_error": None, "events_count": events,
                      "disliked_songs_count": disliked_songs,
                      "disliked_artists_count": disliked_artists},
        "playback_snapshot": {"present": True, "parse_error": None, "mode": "repeatAll",
                              "origin": "favorites", "index": 0, "item_count": 1,
                              "titles": ["你比从前快乐"], "position": position,
                              "duration": 205.48, "completed_naturally": False},
        "legacy": {"downloads_present": True, "downloads_bytes": 1005858,
                   "downloads_sha256": legacy_sha or ("a" * 64),
                   "legacy_record_count": legacy_record_count,
                   "file_counts": {"Download/Music": legacy_music,
                                   "Download/Cover": legacy_music, "Download/Lyrics": legacy_music},
                   "parse_error": None},
        "caches": {"discover": {"present": False, "file_count": 0},
                   "images": {"present": False, "file_count": 0},
                   "media": {"present": media_cache, "file_count": media_cache},
                   "url_cache": {"present": False, "db_files": [], "data_file_count": 0}},
        "exports": {
            "directory": EXPORT_DIR_NAME, "remote": EXPORT_DIR_REMOTE,
            "present": True, "readable": True, "files": files,
            "diagnostics": [f for f in files if f.get("prefix") == "diagnostics"],
            "favorites": [f for f in files if f.get("prefix") == "favorites"],
            "other": [], "parse_error": None,
        },
    }


def _export_file(name: str, raw: bytes) -> dict:
    return {"name": name, "bytes": len(raw), "sha256": _sha256_bytes(raw),
            "prefix": _prefix_of(name), "read_ok": True}


def _manifest(results: list[tuple[str, bool]], case: str, captured_at: str) -> dict:
    rows = [{"id": sid, "ok": ok, "detail": "selftest"} for sid, ok in results]
    return {"case": case, "captured_at": captured_at,
            "verdict": "PASS" if all(ok for _, ok in results) else "FAIL",
            "results": rows, "files": []}


def _good_manual_text(captured_at: str = "2026-12-20T02:10:00+08:00") -> str:
    lines = [
        "# M8-S1 真机人工报告（selftest）",
        "",
        f"- captured_at: {captured_at}",
        "- operator: 机主（口述）+ Agent 代记",
        "- device: iPhone 15（iOS 27.2.1）",
        "- app_build: JZ-Music-v2.5.2-<sha>-r<N>-ios-unsigned",
        "",
        "| check_id | status | detail |",
        "|---|---|---|",
    ]
    for cid in MANUAL_CHECK_IDS:
        if cid in DEFERRED_CHECK_IDS:
            lines.append(f"| {cid} | unverified | M9/FR-MULTI-003，第二台旧数据升级留 M9 |")
        else:
            lines.append(f"| {cid} | pass | selftest 已核 |")
    return "\n".join(lines) + "\n"


def _build_good_evidence(root: Path) -> None:
    """在临时目录合成完整 evidence/v3-M8/device/system 夹具。"""
    ts = "2026-12-20T02:00:00+08:00"
    pre_exports = [_export_file("favorites-2026-12-19T00-00-00Z.json", b"[{\"title\":\"old\"}]")]
    post_exports = list(pre_exports)
    pre = _make_snapshot(ts, exports_files=pre_exports)
    post = _make_snapshot("2026-12-20T02:20:00+08:00", exports_files=post_exports, events=105)
    _write_json_quiet(root / "pre" / "snapshot.json", pre)
    _write_json_quiet(root / "post" / "snapshot.json", post)
    _write_json_quiet(root / "pre" / "manifest.json", _manifest(
        [("pre-discover", True), ("pre-discover-search", True)], "M8_SYS_PRE", ts))

    about_steps = [
        "m8-about-version", "m8-about-data", "m8-about-data-local", "m8-about-renewal",
        "m8-about-renewal-expiry", "m8-about-renewal-update", "m8-about-retention",
        "m8-about-retention-install", "m8-about-retention-uninstall", "m8-about-retention-local",
        "m8-about-feedback", "m8-about-feedback-copy", "m8-about-export-cta",
        "m8-about-copyright", "m8-about-copyright-2",
    ]
    _write_json_quiet(root / "d_e" / "about" / "manifest.json", _manifest(
        [(sid, True) for sid in about_steps], "M8_SYS_ABOUT", ts))
    export_steps = ["m8-export-tap", "m8-export-result", "m8-export-filename", "m8-export-no-fail"]
    _write_json_quiet(root / "d_e" / "export" / "manifest.json", _manifest(
        [(sid, True) for sid in export_steps], "M8_SYS_EXPORT", ts))
    _write_json_quiet(root / "d_e" / "share" / "manifest.json", _manifest(
        [("m8-share-entry", True), ("m8-share-tap", True)], "M8_SYS_SHARE", ts))
    _write_json_quiet(root / "d_e" / "deeplink" / "manifest.json", _manifest(
        [("m8-deeplink-discover", True), ("m8-deeplink-unknown-notice", True),
         ("m8-deeplink-not-player", True)], "M8_SYS_DEEPLINK", ts))
    cleanup_steps = ["m8-cleanup-playback-cache", "m8-cleanup-playback-cache-confirm",
                     "m8-cleanup-recognize-cleared", "m8-cleanup-recent-cleared",
                     "m8-cleanup-search-cleared", "m8-cleanup-zero-search",
                     "m8-cleanup-zero-tracks", "m8-cleanup-discover"]
    _write_json_quiet(root / "cleanup" / "manifest.json", _manifest(
        [(sid, True) for sid in cleanup_steps], "M8_SYS_CLEANUP", ts))

    pull = root / "d_e" / "export-pull"
    pull.mkdir(parents=True, exist_ok=True)
    diag_name = "diagnostics-2026-12-20T02-00-00Z.json"
    (pull / diag_name).write_bytes(_good_report_bytes())
    (pull / "favorites-2026-12-19T00-00-00Z.json").write_bytes(b"[{\"title\":\"old\"}]")
    scan = scan_export_files([pull], captured_at=ts)
    _write_json_quiet(root / "d_e" / "export-scan.json", scan)
    (root / "manual-report.md").write_text(_good_manual_text(), encoding="utf-8")


class _FakeSvc:
    """假 HouseArrest 服务：listdir/pull（只用于 selftest；不连手机）。"""

    def __init__(self, files: dict[str, bytes], dirs: list[str]):
        self.files = files
        self.dirs = set(dirs)

    async def listdir(self, path: str):
        if path not in self.dirs:
            raise FileNotFoundError(path)
        prefix = path.rstrip("/") + "/"
        names = {name[len(prefix):] for name in self.files
                 if name.startswith(prefix) and "/" not in name[len(prefix):]}
        for directory in self.dirs:
            if directory.startswith(prefix):
                remainder = directory[len(prefix):]
                if remainder and "/" not in remainder:
                    names.add(remainder)
        return sorted(names)

    async def pull(self, remote: str, dst: str):
        Path(dst).write_bytes(self.files[remote])


def _selftest() -> int:
    failures: list[str] = []
    passed = 0

    def check(name: str, cond: bool, detail: str = "") -> None:
        nonlocal passed
        print(f"  {'PASS' if cond else 'FAIL'} {name}{(' — ' + detail) if detail else ''}")
        if cond:
            passed += 1
        else:
            failures.append(name)

    print("device_system_evidence --selftest")

    with tempfile.TemporaryDirectory(prefix="m8_sys_ev_") as tmp_raw:
        tmp = Path(tmp_raw)

        # 1) export scan：好文件 / favorites 对照 / 空日志 / 目录与文件路径
        good = tmp / "good"
        good.mkdir()
        good_diag = good / "diagnostics-2026-12-20T02-00-00Z.json"
        good_diag.write_bytes(_good_report_bytes())
        good_fav = good / "favorites-2026-12-19T00-00-00Z.json"
        good_fav.write_bytes(b"[{\"title\":\"old\"}]")
        scan = scan_export_files([good], captured_at="2026-12-20T02:00:00+08:00")
        entry = scan["files"][0]
        check("scan-good",
              scan["ok"] and not scan["issues"]
              and entry["bytes"] < 5_000_000 and entry["size_ok"] and entry["openable"]
              and entry["has_required_fields"] and entry["limits_ok"] and entry["counts_ok"]
              and entry["format"] == "jz-diagnostics" and entry["schemaVersion"] == 1
              and entry["logs_count"] == 2 and entry["failures_count"] == 1
              and entry["favorites_count"] == 1 and entry["recent_count"] == 1
              and len(scan["favorites_files"]) == 1
              and all(scan["checks"][k]["ok"] for k in (
                  "sys.export.fields", "sys.export.size_ok", "sys.export.no_mix_favorites")),
              f"bytes={entry['bytes']} logs={entry['logs_count']}")
        check("scan-favorites-listed",
              scan["favorites_files"][0]["name"].startswith("favorites-")
              and scan["favorites_files"][0]["bytes"] == len(b"[{\"title\":\"old\"}]")
              and not scan["favorites_files"][0]["looks_like_diagnostics"])

        # 空日志合法（logs=[]，counts 全 0）
        empty_logs_dir = tmp / "empty_logs"
        empty_logs_dir.mkdir()
        doc_empty = _good_report()
        doc_empty["logs"] = []
        doc_empty["downloadFailures"] = []
        doc_empty["favorites"] = []
        doc_empty["recentPlays"] = []
        doc_empty["counts"] = {
            "logsTotal": 0, "logsIncluded": 0,
            "downloadFailuresTotal": 0, "downloadFailuresIncluded": 0,
            "favoritesTotal": 0, "favoritesIncluded": 0,
            "recentPlaysTotal": 0, "recentPlaysIncluded": 0,
            "truncated": False,
        }
        (empty_logs_dir / "diagnostics-empty.json").write_bytes(
            json.dumps(doc_empty, ensure_ascii=False).encode("utf-8"))
        (empty_logs_dir / "favorites-empty.json").write_bytes(b"[]")
        scan_empty = scan_export_files([empty_logs_dir])
        check("scan-empty-logs-legal",
              scan_empty["ok"] and scan_empty["files"][0]["logs_count"] == 0
              and scan_empty["checks"]["sys.export.fields"]["ok"],
              f"issues={scan_empty['issues']}")

        # 坏 JSON
        bad_json_dir = tmp / "bad_json"
        bad_json_dir.mkdir()
        (bad_json_dir / "diagnostics-bad.json").write_bytes(b"{oops")
        (bad_json_dir / "favorites-x.json").write_bytes(b"[]")
        scan_bad = scan_export_files([bad_json_dir])
        check("scan-bad-json",
              not scan_bad["ok"] and not scan_bad["files"][0]["openable"]
              and any(x.startswith("openable:") for x in scan_bad["issues"])
              and not scan_bad["checks"]["sys.export.fields"]["ok"],
              f"issues={scan_bad['issues']}")

        # 缺字段（删掉 device/ counts 字段）
        missing_dir = tmp / "missing_fields"
        missing_dir.mkdir()
        doc_missing = _good_report()
        del doc_missing["device"]
        del doc_missing["counts"]
        (missing_dir / "diagnostics-missing.json").write_bytes(
            json.dumps(doc_missing).encode("utf-8"))
        (missing_dir / "favorites-x.json").write_bytes(b"[]")
        scan_missing = scan_export_files([missing_dir])
        check("scan-missing-fields",
              not scan_missing["ok"] and not scan_missing["files"][0]["has_required_fields"]
              and any("missing:device" in x for x in scan_missing["issues"])
              and any("missing:counts" in x for x in scan_missing["issues"])
              and not scan_missing["checks"]["sys.export.fields"]["ok"],
              f"issues={scan_missing['issues'][:3]}")

        # 字段类型错（settings.recognizeSeconds 为字符串 / counts 不自洽）
        bad_type_dir = tmp / "bad_type"
        bad_type_dir.mkdir()
        doc_type = _good_report()
        doc_type["settings"]["recognizeSeconds"] = "12"
        doc_type["counts"]["logsIncluded"] = 1
        (bad_type_dir / "diagnostics-type.json").write_bytes(
            json.dumps(doc_type).encode("utf-8"))
        (bad_type_dir / "favorites-x.json").write_bytes(b"[]")
        scan_type = scan_export_files([bad_type_dir])
        check("scan-bad-types-counts",
              not scan_type["ok"]
              and any("bad:settings.recognizeSeconds" in x for x in scan_type["issues"])
              and any(x.startswith("counts:") for x in scan_type["issues"])
              and not scan_type["files"][0]["limits_ok"],
              f"issues={scan_type['issues'][:4]}")

        # 上限（logs 201 条 / event 2001 字符）
        limit_dir = tmp / "limits"
        limit_dir.mkdir()
        doc_limit = _good_report()
        doc_limit["logs"] = [{"level": "info", "at": "2026-12-20T01:00:00Z", "event": "x"} for _ in range(201)]
        doc_limit["counts"]["logsTotal"] = 201
        doc_limit["counts"]["logsIncluded"] = 201
        (limit_dir / "diagnostics-limit.json").write_bytes(
            json.dumps(doc_limit).encode("utf-8"))
        (limit_dir / "favorites-x.json").write_bytes(b"[]")
        scan_limit = scan_export_files([limit_dir])
        check("scan-over-limit",
              any("logs-over-limit" in x for x in scan_limit["issues"])
              and not scan_limit["files"][0]["limits_ok"]
              and not scan_limit["checks"]["sys.export.fields"]["ok"],
              f"issues={scan_limit['issues'][:2]}")

        # >5MB（用较小的 max_bytes 做边界测试 + 真实 5,000,000 边界）
        size_dir = tmp / "size"
        size_dir.mkdir()
        big = _good_report_bytes()
        big = big + b" " * (5_000_000 - len(big))  # 恰好 5,000,000 字节 → 不满足 <
        (size_dir / "diagnostics-big.json").write_bytes(big)
        (size_dir / "favorites-x.json").write_bytes(b"[]")
        scan_size = scan_export_files([size_dir])
        check("scan-size-exact-boundary",
              not scan_size["files"][0]["size_ok"]
              and any(x.startswith("size:") for x in scan_size["issues"])
              and not scan_size["checks"]["sys.export.size_ok"]["ok"],
              f"bytes={scan_size['files'][0]['bytes']} issues={scan_size['issues'][:2]}")
        small_scan = scan_export_files([size_dir], max_bytes=100)
        check("scan-size-param", not small_scan["files"][0]["size_ok"])

        # 与 favorites 混：把 favorites 内容命名成 diagnostics-*.json → 字段校验必红；favorites 型名不变
        mix_dir = tmp / "mix"
        mix_dir.mkdir()
        (mix_dir / "diagnostics-2026-12-20.json").write_bytes(b"[{\"title\":\"favorite-only\"}]")
        (mix_dir / "favorites-2026-12-20.json").write_bytes(_good_report_bytes())  # 错名成 favorites
        scan_mix = scan_export_files([mix_dir])
        check("scan-mixed-prefixes",
              not scan_mix["ok"]
              and not scan_mix["checks"]["sys.export.fields"]["ok"]
              and not scan_mix["checks"]["sys.export.no_mix_favorites"]["ok"]
              and any(x.startswith("favorites-misnamed-diagnostics:") for x in scan_mix["issues"])
              and any(x.startswith("fields:diagnostics-") for x in scan_mix["issues"]),
              f"issues={scan_mix['issues'][:4]}")

        # 无 diagnostics / 无 favorites 对照 / 路径缺失
        empty_dir = tmp / "empty_dir"
        empty_dir.mkdir()
        scan_none = scan_export_files([empty_dir])
        check("scan-no-files",
              not scan_none["ok"]
              and "no-diagnostics-file" in scan_none["issues"]
              and "no-favorites-file" in scan_none["issues"]
              and not scan_none["checks"]["sys.export.fields"]["ok"])
        only_diag = tmp / "only_diag"
        only_diag.mkdir()
        (only_diag / "diagnostics-a.json").write_bytes(_good_report_bytes())
        scan_only = scan_export_files([only_diag])
        check("scan-no-favorites-comparator",
              not scan_only["checks"]["sys.export.no_mix_favorites"]["ok"]
              and "no-favorites-file" in scan_only["issues"])
        scan_missing_path = scan_export_files([tmp / "nope"])
        check("scan-missing-path",
              any(x.startswith("path-missing:") for x in scan_missing_path["issues"])
              and not scan_missing_path["ok"])
        # 显式文件（非目录）+ 忽略其它文件 + 去重
        relist = scan_export_files([good_diag, good, good_diag])
        check("scan-file-and-dedupe",
              len(relist["files"]) == 1 and len(relist["favorites_files"]) == 1
              and relist["ok"], f"files={len(relist['files'])}")
        (good / "notes.txt").write_text("x", encoding="utf-8")
        relist2 = scan_export_files([good])
        check("scan-ignored-other", "notes.txt" in relist2["ignored_files"] and relist2["ok"])

        # validate_diagnostics_report 直接调用：顶层非对象
        check("validate-root-not-object",
              "root-not-object" in validate_diagnostics_report([])["field_problems"])

        # 2) 人工报告解析
        good_manual = parse_manual_report(_good_manual_text())
        check("manual-good",
              good_manual["ok"] and not good_manual["issues"]
              and good_manual["counts"]["expected"] == len(MANUAL_CHECK_IDS)
              and good_manual["counts"]["missing"] == 0
              and good_manual["unverified_ids"] == ["sys.multi.legacy_device"]
              and len(good_manual["checks"]) == len(MANUAL_CHECK_IDS),
              f"checks={len(good_manual['checks'])} unverified_ids={good_manual['unverified_ids']}")

        # 行式 + 条件项 unverified（允许，不入 issues）
        line_manifest = [
            "# 人工报告",
            "- captured_at: 2026-12-20T02:10:00+08:00",
            "- operator: 机主",
        ]
        for cid in MANUAL_CHECK_IDS:
            if cid == "sys.multi.legacy_device":
                line_manifest.append(f"{cid}: unverified — M9")
            elif cid in ("sys.multi.devices", "sys.multi.overwrite_keep"):
                line_manifest.append(f"{cid}: unverified — 第二台设备不可得")
            elif cid == "sys.car.bt_hot":
                line_manifest.append(f"{cid}: unverified — 本机已有历史，无法构造无历史（L 测试覆盖）")
            elif cid == "sys.intent.fav_empty":
                line_manifest.append(f"{cid}: unverified — 不破坏基线")
            else:
                line_manifest.append(f"{cid}: pass — selftest")
        line_parsed = parse_manual_report("\n".join(line_manifest))
        check("manual-line-form-conditional",
              line_parsed["ok"] and not line_parsed["issues"]
              and set(line_parsed["unverified_ids"]) == {
                  "sys.multi.legacy_device", "sys.multi.devices", "sys.multi.overwrite_keep",
                  "sys.car.bt_hot", "sys.intent.fav_empty"},
              f"issues={line_parsed['issues']} unverified={line_parsed['unverified_ids']}")

        # 表格行（默认 good 是表格）+ CRLF
        crlf = parse_manual_report(_good_manual_text().replace("\n", "\r\n"))
        check("manual-crlf", crlf["ok"] and not crlf["issues"])

        def mutate_manual(mutator) -> dict:
            lines = _good_manual_text().split("\n")
            for index, line in enumerate(lines):
                if line.startswith("| sys.widget.add |"):
                    lines[index] = mutator(line)
                    break
            return parse_manual_report("\n".join(lines))

        fail_parsed = mutate_manual(lambda line: "| sys.widget.add | fail | 没看到 |")
        check("manual-fail-status",
              not fail_parsed["ok"] and "fail:sys.widget.add" in fail_parsed["issues"]
              and not [c for c in fail_parsed["checks"] if c["id"] == "sys.widget.add"][0]["ok"])

        # 必需项 unverified → issue
        unv = mutate_manual(lambda line: "| sys.widget.add | unverified | 没验 |")
        check("manual-required-unverified",
              not unv["ok"] and "unverified-not-accepted:sys.widget.add" in unv["issues"])

        # 缺项
        missing_lines = [line for line in _good_manual_text().split("\n")
                         if not line.startswith("| sys.widget.add |")]
        missing_parsed = parse_manual_report("\n".join(missing_lines))
        check("manual-missing-check",
              not missing_parsed["ok"] and "missing:sys.widget.add" in missing_parsed["issues"]
              and missing_parsed["counts"]["missing"] == 1)

        # 延后项冒充 pass
        deferred_pass = parse_manual_report(
            _good_manual_text().replace(
                "| sys.multi.legacy_device | unverified |", "| sys.multi.legacy_device | pass |"))
        check("manual-deferred-cannot-pass",
              not deferred_pass["ok"]
              and "deferred-cannot-pass:sys.multi.legacy_device" in deferred_pass["issues"])

        # 非法状态 → malformed
        bad_status = parse_manual_report(
            _good_manual_text().replace("| sys.widget.add | pass |", "| sys.widget.add | ok |"))
        check("manual-invalid-status",
              not bad_status["ok"] and any(x.startswith("malformed:sys.widget.add") for x in bad_status["issues"]))

        # 未知 id
        unknown_parsed = parse_manual_report(_good_manual_text() + "| sys.widget.extra | pass | x |\n")
        check("manual-unknown-id",
              not unknown_parsed["ok"] and "unknown:sys.widget.extra" in unknown_parsed["issues"])

        # 重复 id
        dup_parsed = parse_manual_report(
            _good_manual_text() + "| sys.widget.add | pass | 重复 |\n")
        check("manual-duplicate",
              not dup_parsed["ok"] and "duplicate:sys.widget.add" in dup_parsed["issues"])

        # 缺 captured_at / operator
        no_meta = parse_manual_report(
            "\n".join(line for line in _good_manual_text().split("\n")
                      if not line.startswith("- captured_at:") and not line.startswith("- operator:")))
        check("manual-missing-meta",
              not no_meta["ok"] and "missing-meta:captured_at" in no_meta["issues"]
              and "missing-meta:operator" in no_meta["issues"])

        # 失败项缺 detail
        no_detail = mutate_manual(lambda line: "| sys.widget.add | fail |  |")
        check("manual-fail-empty-detail",
              "missing-detail:sys.widget.add" in no_detail["issues"])

        # 3) 快照基线 / pre-post 对比
        ts = "2026-12-20T02:00:00+08:00"
        pre_exports = [_export_file("favorites-a.json", b"[]")]
        pre = _make_snapshot(ts, exports_files=pre_exports)
        check("snapshot-baseline-ok", not snapshot_baseline_issues(pre),
              f"issues={snapshot_baseline_issues(pre)}")
        bad_pre = _make_snapshot(ts, favorites=["a", "b"], downloads=1, recent=2, search=1,
                                 recognize=1, legacy_music=0, position=12.0,
                                 disliked_songs=1, media_cache=2, exports_files=pre_exports)
        bad_pre["caches"]["url_cache"]["present"] = True
        bad_pre["favorites"]["parse_error"] = "boom"
        bad_issues = snapshot_baseline_issues(bad_pre)
        check("snapshot-baseline-bad",
              any("favorites:count!=1" in x for x in bad_issues)
              and any("downloads:completed_count!=0" in x for x in bad_issues)
              and any("recent_plays:count!=0" in x for x in bad_issues)
              and any("search_history:count!=0" in x for x in bad_issues)
              and any("legacy:Download/Music-not-positive" in x for x in bad_issues)
              and any("playback-not-quiet" in x for x in bad_issues)
              and any("heartbeat:disliked_songs!=0" in x for x in bad_issues)
              and any("caches:media-not-empty" in x for x in bad_issues)
              and any("caches:url-cache-present" in x for x in bad_issues)
              and any("parse-error:favorites" in x for x in bad_issues),
              f"n={len(bad_issues)}")

        post = _make_snapshot("2026-12-20T02:20:00+08:00", exports_files=pre_exports, events=110)
        cmp_ok = compare_snapshots(pre, post)
        check("compare-ok",
              cmp_ok["ok"] and cmp_ok["checks"]["sys.post.restored"]["ok"]
              and cmp_ok["checks"]["sys.pre.baseline"]["ok"] and not cmp_ok["issues"])

        # r2：旧 Settings.json 无 downloadNotifications 键；post 写完默认 false 仍算恢复初始态。
        post_default_off = _make_snapshot("2026-12-20T02:20:00+08:00", exports_files=pre_exports,
                                          events=110)
        post_default_off["settings"]["values"]["downloadNotifications"] = False
        cmp_default = compare_snapshots(pre, post_default_off)
        pre_on = _make_snapshot(ts, exports_files=pre_exports)
        pre_on["settings"]["values"]["downloadNotifications"] = True
        post_on = _make_snapshot("2026-12-20T02:20:00+08:00", exports_files=pre_exports,
                                 events=110)
        post_on["settings"]["values"]["downloadNotifications"] = True
        cmp_not_off = compare_snapshots(pre, post_on)
        check("compare-r2-notification-default-off",
              cmp_default["ok"] and not cmp_default["issues"]
              and any("settings:downloadNotifications-not-off" in x
                      for x in snapshot_baseline_issues(pre_on))
              and any("settings:downloadNotifications-not-off" in x
                      for x in compare_snapshots(pre, post_on)["issues"])
              and not cmp_not_off["ok"],
              f"default_issues={cmp_default['issues']} not_off={cmp_not_off['issues'][:3]}")

        bad_post = _make_snapshot(
            "2026-12-20T02:20:00+08:00", favorites=["另一首"], downloads=1, recent=1,
            search=1, recognize=1, events=90, disliked_songs=1,
            exports_files=pre_exports + [_export_file("diagnostics-new.json", b"{}")],
            position=15.0, legacy_music=691, car_auto_play=False, play_mode="shuffle")
        bad_post["caches"]["media"]["file_count"] = 3
        cmp_bad = compare_snapshots(pre, bad_post)
        check("compare-bad",
              not cmp_bad["ok"] and not cmp_bad["checks"]["sys.post.restored"]["ok"]
              and any("favorites.titles" in x for x in cmp_bad["issues"])
              and any("downloads.completed_count" in x for x in cmp_bad["issues"])
              and any("settings-changed:carAutoPlay" in x for x in cmp_bad["issues"])
              and any("settings-changed:playMode" in x for x in cmp_bad["issues"])
              and any("exports.files" in x for x in cmp_bad["issues"])
              and any("legacy-changed:file_counts" in x for x in cmp_bad["issues"])
              and any("recent_plays:post-count!=0" in x for x in cmp_bad["issues"])
              and any("heartbeat:events-decreased" in x for x in cmp_bad["issues"])
              and any("heartbeat:disliked_songs!=0" in x for x in cmp_bad["issues"])
              and any("post-playback-not-quiet" in x for x in cmp_bad["issues"])
              and any("caches:post-media-not-empty" in x for x in cmp_bad["issues"]),
              f"n={len(cmp_bad['issues'])}")

        # 4) assemble 端到端（合成完整 evidence-root）
        root = tmp / "evidence_root"
        _build_good_evidence(root)
        assembled = assemble_checks(root, captured_at="2026-12-20T02:30:00+08:00")
        ids = [row["id"] for row in assembled["checks"]]
        check("assemble-good",
              assembled["ok"] and not assembled["issues"]
              and len(assembled["checks"]) == 49
              and all(row["ok"] for row in assembled["checks"])
              and len(assembled["runs"]) == 6
              and all(run["status"] == "PASS" and run["verdict"] == "PASS"
                      and run["passed"] == run["total"] > 0 for run in assembled["runs"])
              and assembled["unverified"] == UNVERIFIED_TITLES
              and assembled["unverified_ids"] == ["sys.multi.legacy_device"]
              and assembled["check_ids"] == ALL_CHECK_IDS
              and "sys.multi.legacy_device" not in ids
              and len(ALL_CHECK_IDS) == 50 and len(UNVERIFIED_TITLES) == 24,
              f"checks={len(assembled['checks'])} runs={len(assembled['runs'])} issues={assembled['issues'][:2]}")

        # 4a) 缺 manual-report → 必需人工 check false + issue
        root_nom = tmp / "root_nom"
        _build_good_evidence(root_nom)
        (root_nom / "manual-report.md").unlink()
        asm_nom = assemble_checks(root_nom)
        check("assemble-missing-manual",
              not asm_nom["ok"] and "manual-report:missing" in asm_nom["issues"]
              and any(row["id"] == "sys.widget.add" and not row["ok"] for row in asm_nom["checks"]),
              f"issues={asm_nom['issues'][:2]}")

        # 4b) 场景 step FAIL → 对应 check false + run FAIL + issue
        root_fail = tmp / "root_fail"
        _build_good_evidence(root_fail)
        _write_json_quiet(root_fail / "d_e" / "about" / "manifest.json", _manifest(
            [("m8-about-version", False), ("m8-about-data", True)], "M8_SYS_ABOUT", ts))
        asm_fail = assemble_checks(root_fail)
        about_check = [row for row in asm_fail["checks"] if row["id"] == "sys.about.four_items"][0]
        about_run = [run for run in asm_fail["runs"] if run["id"] == "d_e/about"][0]
        check("assemble-step-fail",
              not asm_fail["ok"] and not about_check["ok"]
              and about_run["status"] == "FAIL" and about_run["verdict"] == "FAIL"
              and any("run:d_e/about:FAIL" in x for x in asm_fail["issues"]),
              f"about={about_check['note']}")

        # 4c) 缺 run manifest → MISSING + issue + checks false
        root_miss = tmp / "root_miss"
        _build_good_evidence(root_miss)
        (root_miss / "d_e" / "share" / "manifest.json").unlink()
        asm_miss = assemble_checks(root_miss)
        share_run = [run for run in asm_miss["runs"] if run["id"] == "d_e/share"][0]
        check("assemble-missing-run",
              not asm_miss["ok"] and share_run["status"] == "MISSING"
              and any("run:d_e/share:manifest-missing" in x for x in asm_miss["issues"])
              and any(row["id"] == "sys.share.entry" and not row["ok"] for row in asm_miss["checks"]),
              f"run={share_run['status']}")

        # 4d) export-scan 有 issue → 对应 auto check false + issue
        root_exp = tmp / "root_exp"
        _build_good_evidence(root_exp)
        bad_scan = scan_export_files([only_diag])  # 无 favorites 对照 → no_mix false
        _write_json_quiet(root_exp / "d_e" / "export-scan.json", bad_scan)
        asm_exp = assemble_checks(root_exp)
        check("assemble-export-issue",
              not asm_exp["ok"]
              and any("export-scan:no-favorites-file" in x for x in asm_exp["issues"])
              and any(row["id"] == "sys.export.no_mix_favorites" and not row["ok"]
                      for row in asm_exp["checks"]),
              f"issues={[x for x in asm_exp['issues'] if 'export' in x][:2]}")

        # 4e) 条件项 unverified → 允许：不入 checks、入 unverified_ids，仍 ok
        root_cond = tmp / "root_cond"
        _build_good_evidence(root_cond)
        text = _good_manual_text().replace(
            "| sys.multi.devices | pass | selftest 已核 |",
            "| sys.multi.devices | unverified | 第二台设备不可得 |").replace(
            "| sys.multi.overwrite_keep | pass | selftest 已核 |",
            "| sys.multi.overwrite_keep | unverified | 第二台设备不可得 |")
        (root_cond / "manual-report.md").write_text(text, encoding="utf-8")
        asm_cond = assemble_checks(root_cond)
        check("assemble-conditional-unverified",
              asm_cond["ok"] and not asm_cond["issues"]
              and len(asm_cond["checks"]) == 47
              and "sys.multi.devices" not in [r["id"] for r in asm_cond["checks"]]
              and asm_cond["unverified_ids"] == ["sys.multi.devices", "sys.multi.overwrite_keep",
                                                  "sys.multi.legacy_device"],
              f"checks={len(asm_cond['checks'])} unverified_ids={asm_cond['unverified_ids']}")

        # 4f) 必需项 fail → check false + issue
        root_fail2 = tmp / "root_fail2"
        _build_good_evidence(root_fail2)
        text2 = _good_manual_text().replace(
            "| sys.notify.allow_bg | pass | selftest 已核 |",
            "| sys.notify.allow_bg | fail | 后台没收到 |")
        (root_fail2 / "manual-report.md").write_text(text2, encoding="utf-8")
        asm_fail2 = assemble_checks(root_fail2)
        check("assemble-manual-fail",
              not asm_fail2["ok"] and "manual:fail:sys.notify.allow_bg" in asm_fail2["issues"]
              and any(row["id"] == "sys.notify.allow_bg" and not row["ok"]
                      for row in asm_fail2["checks"]))

        # 4g) 重复运行确定性（同输入同结构）
        again = assemble_checks(root, captured_at="2026-12-20T02:30:00+08:00")
        check("assemble-deterministic",
              again["checks"] == assembled["checks"] and again["runs"] == assembled["runs"]
              and again["issues"] == assembled["issues"])

        # 5) 假 HouseArrest：snapshot_system（含导出目录摘要）+ pull_exports
        def envelope(payload) -> bytes:
            return json.dumps({"schema": 1, "savedAt": 1.0, "payload": payload}).encode("utf-8")

        diag_bytes = _good_report_bytes()
        fav_bytes = b"[{\"title\":\"old\"}]"
        fake_files = {
            "/Documents/Data/Settings.json": envelope({
                "appearance": "system", "playMode": "listLoop", "heartbeatOldShare": 0.35,
                "recognizeSeconds": 12, "carAutoPlay": True}),
            "/Documents/Data/Favorites.json": envelope([{"track": {
                "id": "netease_157588", "title": "你比从前快乐", "artists": ["程小实"]}}]),
            "/Documents/Data/Downloads.json": envelope([]),
            "/Documents/Data/SearchHistory.json": envelope([]),
            "/Documents/Data/RecentPlays.json": envelope([]),
            "/Documents/Data/RecognizeHistory.json": envelope([]),
            "/Documents/Data/HeartbeatState.json": envelope({
                "events": [], "dislikedSongs": [], "dislikedArtists": []}),
            "/Documents/Data/PlaybackSnapshot.json": envelope({
                "items": [], "index": 0, "mode": "repeatAll", "origin": "favorites",
                "position": 0.4, "duration": 205.48, "completedNaturally": False}),
            "/Documents/Data/SleepPresets.json": envelope([]),
            "/Documents/downloads.json": b"[{\"id\":\"legacy-1\"}]",
            f"{EXPORT_DIR_REMOTE}/diagnostics-2026-12-20T02-00-00Z.json": diag_bytes,
            f"{EXPORT_DIR_REMOTE}/favorites-2026-12-19T00-00-00Z.json": fav_bytes,
        }
        for index in range(3):
            fake_files[f"/Documents/Download/Music/a{index}.mp3"] = b"x"
        fake_dirs = ["/Documents", "/Documents/Data", "/Documents/Download",
                     "/Documents/Download/Music", "/Documents/Download/Cover",
                     "/Documents/Download/Lyrics", EXPORT_DIR_REMOTE,
                     "/Library", "/Library/Caches", "/Library/Application Support"]
        fake = _FakeSvc(fake_files, fake_dirs)
        snap = asyncio.run(snapshot_system(fake))
        snap_exports = snap.get("exports") or {}
        check("snapshot-system-exports",
              snap.get("mode") == "m8-system-pre-post"
              and snap.get("app", {}).get("container_readable") is True
              and snap_exports.get("present") is True and snap_exports.get("readable") is True
              and sorted(item["name"] for item in snap_exports.get("diagnostics", []))
              == ["diagnostics-2026-12-20T02-00-00Z.json"]
              and sorted(item["name"] for item in snap_exports.get("favorites", []))
              == ["favorites-2026-12-19T00-00-00Z.json"]
              and snap_exports.get("parse_error") is None,
              f"exports={[i['name'] for i in snap_exports.get('files', [])]}")
        snap_issues = snapshot_baseline_issues(snap)
        check("snapshot-system-baseline",
              not snap_issues and snap.get("favorites", {}).get("count") == 1
              and snap.get("legacy", {}).get("file_counts", {}).get("Download/Music") == 3
              and snap.get("legacy", {}).get("legacy_record_count") == 1,
              f"issues={snap_issues}")

        pull_dir = tmp / "pull_out"
        pulled = asyncio.run(pull_exports(fake, pull_dir))
        pulled_files = {item["name"]: item for item in pulled["files"]}
        scan_pull = scan_export_files([pull_dir])
        check("pull-exports-and-scan",
              pulled["ok"] and not pulled["issues"]
              and set(pulled_files) == {"diagnostics-2026-12-20T02-00-00Z.json",
                                        "favorites-2026-12-19T00-00-00Z.json"}
              and pulled_files["diagnostics-2026-12-20T02-00-00Z.json"]["sha256"]
              == _sha256_bytes(diag_bytes)
              and (pull_dir / "diagnostics-2026-12-20T02-00-00Z.json").read_bytes() == diag_bytes
              and scan_pull["ok"] and not scan_pull["issues"]
              and scan_pull["checks"]["sys.export.fields"]["ok"]
              and scan_pull["checks"]["sys.export.no_mix_favorites"]["ok"],
              f"pulled={sorted(pulled_files)} scan_issues={scan_pull['issues']}")

        # 导出目录缺失：可读且不是坏（pre 允许无诊断目录）
        empty_fake = _FakeSvc({
            "/Documents/Data/Settings.json": envelope({
                "appearance": "system", "playMode": "listLoop", "recognizeSeconds": 12}),
            "/Documents/Data/Favorites.json": envelope([{"track": {"id": "x", "title": "你比从前快乐"}}]),
            "/Documents/Data/Downloads.json": envelope([]),
            "/Documents/Data/SearchHistory.json": envelope([]),
            "/Documents/Data/RecentPlays.json": envelope([]),
            "/Documents/Data/RecognizeHistory.json": envelope([]),
            "/Documents/Data/HeartbeatState.json": envelope({"events": []}),
            "/Documents/Data/PlaybackSnapshot.json": envelope({"items": [], "index": 0, "position": 0}),
            "/Documents/downloads.json": b"[{\"id\":\"legacy-1\"}]",
            "/Documents/Download/Music/a0.mp3": b"x",
        }, ["/Documents", "/Documents/Data", "/Documents/Download", "/Documents/Download/Music"])
        empty_snap = asyncio.run(snapshot_system(empty_fake))
        check("snapshot-exports-dir-absent",
              empty_snap["exports"]["present"] is False
              and empty_snap["exports"]["readable"] is True
              and not snapshot_baseline_issues(empty_snap),
              f"issues={snapshot_baseline_issues(empty_snap)}")

    print(f"selftest: {'OK' if not failures else 'FAIL'}（{passed} PASS, {len(failures)} FAIL）")
    if failures:
        print("  FAILED: " + ", ".join(failures))
    return 0 if not failures else 1


# ── CLI ─────────────────────────────────────────────────────────────────────────────

async def _device_main(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.snapshot_json:
            _write_json(args.snapshot_json, await snapshot_system(svc))
        if args.pull_exports:
            pulled = await pull_exports(svc, args.pull_exports)
            if args.pull_json:
                _write_json(args.pull_json, pulled)
            else:
                print(json.dumps(pulled, ensure_ascii=False, indent=2))
            if not pulled.get("ok"):
                print("; ".join(pulled.get("issues", [])), file=sys.stderr)
                return 1
        return 0
    finally:
        await svc.close()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="M8-S1 系统面真机只读取证 + 人工报告/导出扫描/checks.json 汇总")
    parser.add_argument("--selftest", action="store_true", help="纯函数 + 合成夹具自测（不连手机/不联网）")
    parser.add_argument("--snapshot-json", help="HouseArrest 只读：pre/post 基线快照 JSON 输出路径")
    parser.add_argument("--pull-exports", help="HouseArrest 只读：把 Documents/诊断 的 diagnostics/favorites 拉到本机目录")
    parser.add_argument("--pull-json", help="与 --pull-exports 配套：拉取摘要写到此 JSON")
    parser.add_argument("--export-scan-json", help="输出导出诊断扫描 JSON（独立模式：配合 --export-paths；assemble 模式：输入）")
    parser.add_argument("--export-paths", default="",
                        help="扫描目标：目录/文件路径，逗号分隔（目录仅取直接子文件；不递归）")
    parser.add_argument("--manual-report", help="人工报告 markdown 路径（独立解析模式；assemble 模式为输入）")
    parser.add_argument("--manual-report-json", help="独立解析模式：人工报告解析结果写到此 JSON")
    parser.add_argument("--compare-json", help="pre/post 对比输出 JSON 路径")
    parser.add_argument("--pre", help="与 --compare-json 配套：pre 快照 JSON")
    parser.add_argument("--post", help="与 --compare-json 配套：post 快照 JSON")
    parser.add_argument("--assemble", action="store_true",
                        help="汇总 evidence-root 下的场景/扫描/快照/人工报告 → checks.json")
    parser.add_argument("--evidence-root", default=DEFAULT_EVIDENCE_ROOT,
                        help=f"真机证据根目录（默认 {DEFAULT_EVIDENCE_ROOT}）")
    parser.add_argument("--out", help="--assemble 输出路径（默认 <evidence-root>/checks.json）")
    args = parser.parse_args()

    if args.selftest:
        return _selftest()

    if args.assemble:
        out = args.out or str(Path(args.evidence_root) / "checks.json")
        payload = assemble_checks(args.evidence_root,
                                  manual_report_path=args.manual_report,
                                  export_scan_path=args.export_scan_json,
                                  captured_at=_iso_now())
        _write_json(out, payload)
        bad = [row["id"] for row in payload["checks"] if not row["ok"]]
        print(f"checks={len(payload['checks'])} ok={sum(1 for r in payload['checks'] if r['ok'])} "
              f"runs={len(payload['runs'])} issues={len(payload['issues'])} unverified={len(payload['unverified'])}")
        if bad:
            print("FAILED checks: " + ", ".join(bad), file=sys.stderr)
        for item in payload["issues"]:
            print(f"  issue: {item}", file=sys.stderr)
        return 0 if payload["ok"] else 1

    if args.compare_json:
        if not (args.pre and args.post):
            print("--compare-json 需要 --pre 与 --post", file=sys.stderr)
            return 2
        pre, err = _load_json_file(Path(args.pre))
        if pre is None:
            print(f"读取 pre 失败：{err}", file=sys.stderr)
            return 2
        post, err = _load_json_file(Path(args.post))
        if post is None:
            print(f"读取 post 失败：{err}", file=sys.stderr)
            return 2
        payload = compare_snapshots(pre, post)
        payload["pre"] = str(args.pre)
        payload["post"] = str(args.post)
        _write_json(args.compare_json, payload)
        for item in payload["pre_issues"] + payload["issues"]:
            print(f"  issue: {item}", file=sys.stderr)
        return 0 if payload["ok"] else 1

    if args.manual_report and not args.export_scan_json and not args.snapshot_json:
        path = Path(args.manual_report)
        if not path.exists():
            print(f"人工报告不存在：{path}", file=sys.stderr)
            return 2
        parsed = parse_manual_report(path.read_text(encoding="utf-8"))
        parsed["path"] = str(path)
        if args.manual_report_json:
            _write_json(args.manual_report_json, parsed)
        else:
            print(json.dumps(parsed, ensure_ascii=False, indent=2))
        for item in parsed["issues"]:
            print(f"  issue: {item}", file=sys.stderr)
        return 0 if parsed["ok"] else 1

    if args.export_scan_json:
        paths = [part.strip() for part in args.export_paths.split(",") if part.strip()]
        if not paths:
            print("--export-scan-json 需要 --export-paths <目录或文件>[,<...>]", file=sys.stderr)
            return 2
        payload = scan_export_files(paths, captured_at=_iso_now())
        _write_json(args.export_scan_json, payload)
        for item in payload["issues"]:
            print(f"  issue: {item}", file=sys.stderr)
        print(f"files={len(payload['files'])} favorites={len(payload['favorites_files'])} "
              f"issues={len(payload['issues'])}")
        return 0 if payload["ok"] else 1

    if args.snapshot_json or args.pull_exports:
        return asyncio.run(_device_main(args))

    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
