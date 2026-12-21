#!/usr/bin/env python3
"""M7-S3 `evidence_v3.device_sleep_entry` 自测（不碰设备/不联网/不写 evidence/v3-M7）。

用法（仓库根）：`py -3.14 tools/dev/m7_s3_evidence_selftest.py`

做法：
1. 在 `tempfile` 合成完整 `evidence/v3-M7/device/sleep/**` 夹具：
   - 轮次 manifest **直接由 `tools/dev/scenarios/mtc/M7_SLEEP_*.json` 的判据步骤生成** ——
     evidence 里引用的每个 result id 都必须真实存在于场景里（场景↔证据 一一对应，缺 id 就红）；
   - 快照按 `device_sleep_evidence.py --snapshot-json` 的真实形状（settings / 收藏 / 下载记录 /
     SleepPresets / SleepSounds 资产目录 / 心跳 / 播放快照 / 旧版 / 缓存）；
   - 诊断按 `device_sleep_evidence.parse_sleep_diag_texts` 的真实解析结果生成（同一份解析器，
     保证 `sleep.*` / `audio.owner:*` 计数口径与工具一致）；含 12 份诊断、9 份机主手动报告、
     3 个合成录屏 + 3 份 audio-scan、`cleanup/clean-cache.json`、g24/g25/g26-g27 演练日志、≥60 张截图。
2. 断言：checks 全 true、runs 全 PASS、optional_rounds / unverified / 时间链字段 / 录屏 sha。
3. 坏例必红：缺轮 / verdict FAIL / 结果 false / pre 基线脏 / pre 未静默 / 淡出趋势不达标 /
   暂停到点误置 retained / 锁屏定时未触发 / 下载文件缺 wav / 音乐下载被污染 / 清缓存未清 /
   互斥 owner 缺 yield / 锁屏 next 误拉音乐 / 重置后定时丢失 / 离线仍发远程请求 / 长播缓存缺 wav /
   录屏坏 sha / 回归缺项 / D9 设置页混入助眠 / post 未复原 / post 事件未涨 / 旧版被改 / 缓存残留 等。
4. 通过 `evidence_v3.py --root <tmp> --device-slices sleep` 真跑 `main()`：
   - 合成证据包生成 `manifest.json`，`device/sleep` ok=true 且 checks 全 true；`criteria[2]` 仍是 `swift-test.txt`；
   - g26-g27 演练位存在且 ok；缺日志 → 红占位（待生成）；
   - **S3 未跑**（无 device/sleep、无 g26-g27 日志）→ `--device-slices sleep` 仍给红占位（不假绿）；
   - captured_at 早于 commit → `device/sleep` 被时间链判红；
   - `--device-slices recognize` / `heartbeat` 不追加 g26-g27 / device/sleep（不污染 S1/S2）；
   - `--device-slices sleep` 不追加 device/recognize / device/heartbeat / device/discover。
5. 真实仓库：M6 `device/discover`、`device/discover-s2`、S1 `device/recognize`、S2 `device/heartbeat`
   仍 ok（不破坏既有 entry）；真实 `device/sleep` 尚未落盘则如实跳过。
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "dev"))
import evidence_v3 as ev  # noqa: E402
import device_sleep_evidence as dse  # noqa: E402

SCENARIOS = ROOT / "tools" / "dev" / "scenarios" / "mtc"
EVIDENCE_REL = "evidence/v3-M7"
RECORDING_TYPES = {
    "tap_text", "tap_text_optional", "scroll_to", "expect_text", "expect_no_text",
    "expect_var", "remember_var", "tap_row", "tap_var", "tap_longest", "scan_rows",
    "scan_issues", "mark_region", "expect_new_rows", "expect_keyboard", "tap_key",
}
ROUND_SCENARIOS = {
    "pre": "M7_SLEEP_PRE.json",
    "d_s01": "M7_SLEEP_DS01.json",
    "d_s02": "M7_SLEEP_DS02.json",
    "d_s03": "M7_SLEEP_DS03.json",
    "d_s03_relaunch": "M7_SLEEP_DS03_RELAUNCH.json",
    "d_s04": "M7_SLEEP_DS04.json",
    "d_s04_lock/setup": "M7_SLEEP_DS04_LOCK_SETUP.json",
    "d_s04_lock/diag": "M7_SLEEP_DS04_LOCK_DIAG.json",
    "d_s05": "M7_SLEEP_DS05.json",
    "d_s05_clean": "M7_SLEEP_DS05_CLEAN.json",
    "d_s06": "M7_SLEEP_DS06.json",
    "d_s06_lock/setup": "M7_SLEEP_DS06_LOCK_SETUP.json",
    "d_s06_lock/diag": "M7_SLEEP_DS06_LOCK_DIAG.json",
    "d_s07": "M7_SLEEP_DS07.json",
    "d_s07/lock_diag": "M7_SLEEP_DS07_LOCK_DIAG.json",
    "d_s08/setup": "M7_SLEEP_DS08_SETUP.json",
    "d_s08/diag": "M7_SLEEP_DS08_DIAG.json",
    "d_s10": "M7_SLEEP_DS10.json",
    "d_s11": "M7_SLEEP_DS11.json",
    "d_s11/lock_diag": "M7_SLEEP_DS11_LOCK_DIAG.json",
    "cleanup": "M7_SLEEP_CLEANUP.json",
}
# 固定时间戳：夹具 captured_at=GOOD_TS，合成 git commit=COMMIT_TS（分开两次 main() 验证时间链绿/红）
COMMIT_TS = "2026-12-18T00:00:00+00:00"
GOOD_TS = "2026-12-18T01:00:00+00:00"
BAD_TS = "2026-12-17T23:00:00+00:00"

LEGACY_SHA = "cd4827913fb89abe110549964288a064d0ed0a2f4f39502963e0cd4d6337af5b"
LEGACY = {
    "downloads_present": True, "downloads_bytes": 1005858,
    "downloads_sha256": LEGACY_SHA,
    "legacy_record_count": 688,
    "file_counts": {"Download/Music": 688, "Download/Cover": 688, "Download/Lyrics": 671},
    "parse_error": None,
}
FAV_TRACK = {"id": "netease_157588", "title": "你比从前快乐", "artists": ["程小实"],
             "album": "专辑", "duration": 184.9, "platform": "netease"}
SONG_TRACK = {"id": "qq_001OyHbk2MSIi4", "title": "十年", "artists": ["陈奕迅"],
              "album": "专辑", "duration": 205.48, "platform": "qq"}
SLEEP_RAIN_FILES = ["light-rain.mp3", "heavy-rain.mp3", "thunder.mp3", "rain-on-window.mp3",
                    "rain-on-car-roof.mp3", "rain-on-umbrella.mp3", "rain-on-tent.mp3",
                    "rain-on-leaves.mp3"]
SLEEP_WAV_FILES = ["white-noise.wav", "pink-noise.wav", "brown-noise.wav"]
MANUAL_REPORTS = {
    "d_s02": ("three_layers_audible", "per_layer_volume_audible",
              "close_one_others_continue", "no_pops"),
    "d_s04": ("fade_gradual_30s", "stop_then_retained", "paused_timer_no_fade"),
    "d_s04_lock": ("lock_fade_gradual_30s", "lock_ended_stopped"),
    "d_s06": ("no_overlap_music_then_sleep", "no_overlap_sleep_then_music",
              "paused_resume_by_new_layer"),
    "d_s06_lock": ("lock_shows_sleep_owner", "remote_playpause_controls_sleep",
                   "remote_next_prev_seek_ignored", "no_overlap_sleep_owner",
                   "old_24110_no_music_restart"),
    "d_s07": ("background_continues", "lock_continues", "pause_retains"),
    "d_s08": ("downloaded_audible_in_airplane", "undownloaded_offline_notice"),
    "d_s10": ("mp3_loop_no_click", "wav_loop_no_click", "no_dropout_or_stop", "four_min_each"),
    "d_s11": ("music_owner_lock_shows_song", "remote_playpause_music_ok"),
}
REPORT_PATHS = {
    "d_s02": "d_s02/manual-report.json",
    "d_s04": "d_s04/manual-report.json",
    "d_s04_lock": "d_s04_lock/manual-report.json",
    "d_s06": "d_s06/manual-report.json",
    "d_s06_lock": "d_s06_lock/manual-report.json",
    "d_s07": "d_s07/manual-report.json",
    "d_s08": "d_s08/manual-report.json",
    "d_s10": "d_s10/manual-report.json",
    "d_s11": "d_s11/manual-report.json",
}
DIAG_EVENTS = {
    "d_s02/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.toggle:heavy-rain:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:heavy-rain", "sleep.asset:playable:remote",
        "sleep.toggle:thunder:on", "sleep.prepare:ok:thunder", "sleep.asset:playable:remote",
        "sleep.toggle:rain-on-window:on", "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote",
        "sleep.toggle:thunder:off", "sleep.toggle:heavy-rain:off",
        "sleep.toggle:rain-on-window:off",
        "audio.owner:release:sleep", "audio.session:deactivate",
    ],
    "d_s03/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.prepare:ok:heavy-rain", "sleep.prepare:ok:thunder",
        "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote", "sleep.asset:playable:remote",
        "sleep.asset:playable:remote",
        "sleep.preset:save:11111111-1111-1111-1111-111111111111",
    ],
    "d_s03_relaunch/diag-ocr.json": [
        "sleep.start:presets=1,downloaded=0",
        "sleep.prepare:ok:heavy-rain", "sleep.prepare:ok:thunder",
        "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote", "sleep.asset:playable:remote",
        "sleep.asset:playable:remote",
        "sleep.preset:delete:11111111-1111-1111-1111-111111111111",
    ],
    "d_s04/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.prepare:ok:heavy-rain", "sleep.prepare:ok:thunder",
        "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote", "sleep.asset:playable:remote",
        "sleep.asset:playable:remote",
        "audio.owner:acquire:sleep",
        "sleep.timer:set:1", "sleep.timer:cancel",
        "sleep.timer:set:1", "sleep.timer:fired", "sleep.fade:start",
        "sleep.fade:done", "sleep.stop:retained",
        "audio.owner:release:sleep", "audio.session:deactivate",
        "audio.owner:acquire:sleep", "sleep.timer:set:1", "sleep.timer:fired",
    ],
    "d_s04_lock/diag/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.prepare:ok:heavy-rain", "sleep.prepare:ok:thunder",
        "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote", "sleep.asset:playable:remote",
        "sleep.asset:playable:remote",
        "audio.owner:acquire:sleep", "sleep.timer:set:1",
        "sleep.timer:fired", "sleep.fade:start", "sleep.fade:done",
        "sleep.stop:retained", "audio.owner:release:sleep", "audio.session:deactivate",
    ],
    "d_s05/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.asset:refresh:downloaded=0,cacheBytes=0",
        *[f"sleep.asset:download:ok:{sid}" for sid in (
            "light-rain", "heavy-rain", "thunder", "rain-on-window",
            "rain-on-car-roof", "rain-on-umbrella", "rain-on-tent", "rain-on-leaves")],
        "sleep.asset:category:ok=8,failed=0",
        "sleep.asset:download:ok:white-noise",
        "sleep.toggle:white-noise:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:white-noise", "sleep.asset:playable:download",
        "sleep.asset:refresh:downloaded=9,cacheBytes=0",
    ],
    "d_s05_clean/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=9",
        "sleep.asset:downloads:removed", "sleep.asset:cache:cleared",
        "sleep.asset:downloads:removed",
        "sleep.asset:refresh:downloaded=0,cacheBytes=0",
    ],
    "d_s06/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "audio.owner:acquire:music", "audio.owner:acquire:music",
        "sleep.toggle:rain-on-window:on", "audio.owner:acquire:sleep",
        "audio.owner:yield:music->sleep", "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote",
        "audio.owner:acquire:music", "audio.owner:yield:sleep->music",
        "sleep.yield:music",
        "sleep.toggle:thunder:on", "audio.owner:acquire:sleep",
        "audio.owner:yield:music->sleep", "sleep.prepare:ok:thunder",
        "sleep.asset:playable:remote",
    ],
    "d_s06_lock/diag/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "audio.owner:acquire:music", "audio.owner:acquire:music",
        "sleep.toggle:rain-on-window:on", "audio.owner:acquire:sleep",
        "audio.owner:yield:music->sleep", "sleep.prepare:ok:rain-on-window",
        "sleep.asset:playable:remote",
        "sleep.toggle:thunder:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:thunder", "sleep.asset:playable:remote",
        "sleep.timer:set:15",
    ],
    "d_s07/lock_diag/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.toggle:heavy-rain:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:heavy-rain", "sleep.asset:playable:remote",
        "sleep.toggle:thunder:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:thunder", "sleep.asset:playable:cache",
        "sleep.timer:set:15", "sleep.reconcile:noop",
        "audio.owner:release:sleep", "audio.session:deactivate",
        "sleep.stop:idle", "sleep.timer:cancel",
    ],
    "d_s08/diag/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=0",
        "sleep.asset:refresh:downloaded=0,cacheBytes=0",
        "sleep.asset:cache:cleared",
        "sleep.asset:download:ok:rain-on-window",
        "sleep.asset:refresh:downloaded=1,cacheBytes=0",
        "sleep.toggle:rain-on-window:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:rain-on-window", "sleep.asset:playable:download",
        "sleep.toggle:heavy-rain:on", "audio.owner:acquire:sleep",
        "sleep.prepare:failed:heavy-rain:offline", "sleep.notice:offline",
        "sleep.asset:playable:offline",
    ],
    "d_s10/diag-ocr.json": [
        "sleep.start:presets=0,downloaded=1",
        "sleep.toggle:heavy-rain:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:heavy-rain", "sleep.asset:playable:remote",
        "sleep.toggle:heavy-rain:off",
        "sleep.toggle:brown-noise:on", "audio.owner:acquire:sleep",
        "sleep.prepare:ok:brown-noise", "sleep.asset:playable:remote",
        "sleep.toggle:brown-noise:off", "audio.owner:release:sleep",
        "audio.session:deactivate", "sleep.stop:idle",
    ],
}


# ── 合成快照 / 文件 ──────────────────────────────────────────────────────────────────

def make_settings(*, play_mode="listLoop", old_share=0.35, appearance="system",
                  recognize_seconds=12) -> dict:
    values = {
        "appearance": appearance,
        "playMode": play_mode,
        "heartbeatOldShare": old_share,
        "recognizeSeconds": recognize_seconds,
        "quality": "lossless",
        "lyricsCacheLimit": 200,
        "playbackCacheLimit": 50,
        "wifiOnlyDownload": True,
        "backgroundDownload": True,
    }
    return {"present": True, "exists": True, "path": "Data/Settings.json",
            "raw_bytes": 400, "raw_sha256": "a" * 64, "values": values,
            "play_mode": play_mode, "heartbeat_old_share": old_share,
            "recognize_seconds": recognize_seconds, "appearance": appearance,
            "parse_error": None}


def make_favorites(titles_and_artists) -> dict:
    items = [{"id": f"fav_{index}", "title": title, "artists": [artist],
              "album": "专辑", "duration": 200.0, "platform": "qq", "added_at": GOOD_TS}
             for index, (title, artist) in enumerate(titles_and_artists)]
    return {"present": bool(items), "exists": bool(items), "path": "Data/Favorites.json",
            "raw_bytes": 200 if items else None, "sha256": "b" * 64 if items else None,
            "count": len(items), "titles": [item["title"] for item in items],
            "items": items, "parse_error": None}


def make_downloads(count=0, completed=0) -> dict:
    items = [{"id": f"dl_{index}", "title": f"下载{index}", "artists": ["歌手"],
              "status": "completed" if index < completed else "failed",
              "file_name": f"dl_{index}.m4a", "created_at": GOOD_TS}
             for index in range(count)]
    return {"present": bool(items), "exists": bool(items), "path": "Data/Downloads.json",
            "raw_bytes": 100 if items else None, "sha256": "c" * 64 if items else None,
            "count": count, "completed_count": completed,
            "titles": [item["title"] for item in items],
            "completed_titles": [item["title"] for item in items if item["status"] == "completed"],
            "items": items, "parse_error": None}


def make_heartbeat(events_count, disliked_songs=0, disliked_artists=0) -> dict:
    events = [{"index": index, "track_id": f"qq_e{index}", "title": f"事件{index}",
               "artists": ["歌手"], "started_at": GOOD_TS, "started_at_epoch": 788918400.0,
               "listened_seconds": 200.0, "completed": True}
              for index in range(events_count)]
    return {"present": True, "exists": True, "path": "Data/HeartbeatState.json",
            "raw_bytes": 500, "sha256": "d" * 64,
            "events_count": events_count, "events": events,
            "events_completed_count": events_count, "events_incomplete_count": 0,
            "disliked_songs": [f"qq_d{index}" for index in range(disliked_songs)],
            "disliked_songs_count": disliked_songs,
            "disliked_artists": [f"歌手{index}" for index in range(disliked_artists)],
            "disliked_artists_count": disliked_artists, "parse_error": None}


def make_sleep_presets(presets=None) -> dict:
    presets = presets or []
    return {"present": bool(presets), "exists": bool(presets),
            "path": "Data/SleepPresets.json",
            "raw_bytes": 400 if presets else None,
            "sha256": "e" * 64 if presets else None,
            "count": len(presets),
            "custom_count": sum(1 for item in presets if item.get("is_custom")),
            "names": [item["name"] for item in presets],
            "non_custom_ids": [item["id"] for item in presets if not item.get("is_custom")],
            "presets": presets, "parse_error": None, "shape": "list"}


def rain_test_preset() -> dict:
    return {
        "id": "11111111-1111-1111-1111-111111111111", "name": "raintest",
        "caption": "大雨 + 雷声 + 雨打窗", "is_custom": True,
        "mix": [{"sound_id": "heavy-rain", "name": "大雨", "volume": 0.7, "known": True},
                {"sound_id": "thunder", "name": "雷声", "volume": 0.25, "known": True},
                {"sound_id": "rain-on-window", "name": "雨打窗", "volume": 0.45, "known": True}],
        "mix_count": 3, "mix_preview": "大雨 + 雷声 + 雨打窗", "valid": True,
    }


def make_asset_dir(path, area, names, *, sizes=None) -> dict:
    sizes = sizes or {}
    files = []
    for name in names:
        ext = Path(name).suffix.lower()
        files.append({"name": name, "bytes": sizes.get(name, 1_048_576), "ext": ext,
                      "playable": ext in dse.PLAYABLE_EXTENSIONS,
                      "known_id": dse.SLEEP_FILE_TO_ID.get(name), "is_dir": False})
    audio = [item for item in files if item["playable"]]
    ext_hist: dict[str, int] = {}
    for item in audio:
        ext_hist[item["ext"]] = ext_hist.get(item["ext"], 0) + 1
    return {"path": path, "area": area, "present": True, "exists": True, "readable": True,
            "missing": False, "unreadable": False, "count": len(files),
            "audio_count": len(audio), "audio_bytes": sum(item["bytes"] for item in audio),
            "bytes": sum(item["bytes"] for item in files),
            "extensions": dict(sorted(ext_hist.items())), "files": files,
            "audio_names": [item["name"] for item in audio],
            "known_audio_names": sorted(item["name"] for item in audio if item["known_id"]),
            "unknown_audio": [item["name"] for item in audio if item["known_id"] is None],
            "other_files": [item["name"] for item in files if not item["playable"]],
            "stat_errors": []}


def make_sleep_assets(download_names=(), cache_names=(), sizes=None) -> dict:
    sizes = sizes or {}
    return {
        "downloads": make_asset_dir("/Library/Application Support/SleepSounds", "downloads",
                                    list(download_names), sizes=sizes),
        "cache": make_asset_dir("/Library/Caches/SleepSounds", "cache",
                                list(cache_names), sizes=sizes),
    }


def make_caches(*, discover=0, images=0, media=0, url=False) -> dict:
    return {
        "discover": {"path": "/Library/Caches/Discover", "present": discover > 0,
                     "file_count": discover, "files": [f"section-{i}.json" for i in range(discover)]},
        "images": {"path": "/Library/Caches/Images", "present": images > 0, "file_count": images},
        "media": {"path": "/Library/Caches/Media", "present": media > 0, "file_count": media},
        "url_cache": {"path": "/Library/Caches/com.jz.musichelper", "present": url,
                      "db_files": ["Cache.db"] if url else [], "data_file_count": 0},
    }


def make_playback(*, position, duration=205.48, mode="repeatAll", origin="favorites",
                  present=True, completed_naturally=False) -> dict:
    items = [SONG_TRACK, FAV_TRACK]
    return {"present": present, "exists": present, "path": "Data/PlaybackSnapshot.json",
            "raw_bytes": 400 if present else None, "sha256": "f" * 64 if present else None,
            "mode": mode if present else None, "origin": origin if present else None,
            "index": 0 if present else None, "item_count": len(items) if present else 0,
            "titles": [item["title"] for item in items] if present else [],
            "item_ids": [item["id"] for item in items] if present else [],
            "position": position if present else None,
            "duration": duration if present else None,
            "completed_naturally": completed_naturally if present else None,
            "parse_error": None}


def make_snap(captured_at, *, favorites=None, downloads=None, search=0, recent=0,
              recognize=0, events=90, disliked=0, disliked_artists=0,
              sleep_presets=None, sleep_assets=None, caches=None, playback=None,
              settings=None) -> dict:
    favorites = favorites if favorites is not None else [("你比从前快乐", "程小实")]
    recent_items = [{"id": SONG_TRACK["id"], "title": "十年", "artists": ["陈奕迅"],
                     "album": "专辑", "duration": 205.48, "platform": "qq"}
                    for _ in range(recent)]
    return {
        "captured_at": captured_at,
        "tool": "device_sleep_evidence.py",
        "bundle": "com.jz.musichelper",
        "host_today": "2026-12-18",
        "settings": settings or make_settings(),
        "favorites": make_favorites(favorites),
        "downloads": downloads if downloads is not None else make_downloads(0, 0),
        "search_history": {"present": search > 0, "exists": search > 0,
                           "path": "Data/SearchHistory.json", "raw_bytes": None,
                           "sha256": None, "count": search, "keywords": [],
                           "items": [], "parse_error": None},
        "recent_plays": {"present": recent > 0, "exists": recent > 0,
                         "path": "Data/RecentPlays.json", "raw_bytes": 100 if recent else None,
                         "sha256": "1" * 64 if recent else None, "count": recent,
                         "titles": [item["title"] for item in recent_items],
                         "items": recent_items, "parse_error": None},
        "recognize_history": {"present": recognize > 0, "exists": recognize > 0,
                              "path": "Data/RecognizeHistory.json", "raw_bytes": None,
                              "sha256": None, "count": recognize, "titles": [],
                              "items": [], "parse_error": None},
        "heartbeat": make_heartbeat(events, disliked_songs=disliked,
                                    disliked_artists=disliked_artists),
        "playback_snapshot": playback if playback is not None else make_playback(position=0.4),
        "sleep_presets": sleep_presets if sleep_presets is not None else make_sleep_presets(),
        "sleep_presets_backup": {"present": False, "exists": False,
                                 "path": "Data/SleepPresets.json.bak", "raw_bytes": None,
                                 "sha256": None, "count": 0, "custom_count": 0,
                                 "names": [], "non_custom_ids": [], "presets": [],
                                 "parse_error": None},
        "sleep_assets": sleep_assets if sleep_assets is not None else make_sleep_assets(),
        "legacy": dict(LEGACY),
        "caches": caches if caches is not None else make_caches(),
    }


def results_from_scenario(scenario_name: str) -> list[dict]:
    """把场景 JSON 的判据步骤转成 mtc_runner 同结构 results（id 一一对应）。"""
    steps = json.loads((SCENARIOS / scenario_name).read_text(encoding="utf-8"))
    rows: list[dict] = []
    for step in steps:
        kind = step.get("t")
        if kind not in RECORDING_TYPES:
            continue
        rid = step.get("id")
        if not rid:
            raise AssertionError(f"{scenario_name}: 判据步骤缺 id：{step}")
        if kind == "remember_var":
            detail = f"{step['var']} = 示例"
        elif kind == "expect_var":
            detail = f"期望「{step['var']}」命中"
        elif kind == "expect_text":
            detail = f"屏幕上有「{step['text']}」"
        elif kind == "expect_no_text":
            detail = f"屏幕上没有「{step['text']}」"
        elif kind == "tap_text":
            detail = f"OCR「{step['text']}」@(0.500,0.500)"
        elif kind == "scroll_to":
            detail = f"找到「{step['text']}」@y=0.50"
        else:
            detail = "ok"
        rows.append({"id": rid, "step": step, "ok": True, "detail": detail})
    return rows


def write_json(root: Path, rel: str, payload) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def make_manifest(rows: list[dict], captured_at: str) -> dict:
    return {"case": "M7-SLEEP", "captured_at": captured_at, "device": "phone",
            "verdict": "PASS", "results": rows, "files": []}


def make_manual_report(case: str, captured_at: str, check_ids, *, ok: bool = True) -> dict:
    rows = [{"id": rid, "ok": ok, "detail": f"{rid} 机主确认"} for rid in check_ids]
    return {"ok": ok, "captured_at": captured_at, "case": case, "operator": "机主",
            "checks": rows}


def make_audio_scan(video_rel: str, video_bytes: bytes, captured_at: str, *, kind: str,
                    envelope: dict, fade: dict | None) -> dict:
    payload = {
        "kind": "audio-scan", "captured_at": captured_at, "tool": "device_sleep_evidence.py",
        "video": str(video_rel), "video_sha256": hashlib.sha256(video_bytes).hexdigest(),
        "video_bytes": len(video_bytes), "hop_seconds": 0.1, "audible_dbfs": -55.0,
        "min_gap_seconds": 0.4,
        "envelope": {"ok": True, "audible_segments": 1, "gaps": [], "gaps_count": 0,
                     "max_gap_seconds": None, "audible_total_seconds": 10.0,
                     "duration_seconds": 20.0, "audible_dbfs": -55.0, "min_gap_seconds": 0.4,
                     "hop_seconds": 0.1, "segments": [], **envelope},
        "fade": fade or {
            "ok": False, "reason": "no-audible-to-silence-transition", "fade_seconds": 30.0,
            "hop_seconds": 0.1, "audible_dbfs": -55.0, "min_drop_db": 6.0, "tolerance_db": 3.0,
            "candidate_count": 0, "candidates": [], "chosen": None, "fade_start": None,
            "fade_end": None, "buckets_db": None, "drop_db": None, "early_drop_db": None,
            "late_drop_db": None, "monotonic": None, "halves_declining": None,
            "pre_db": None, "pre_audible": None, "post_silence_db": None, "post_silent": None,
        },
        "fade_seconds": 30.0, "fade_start_override": None,
    }
    payload.update({key: payload["envelope"][key] for key in (
        "audible_segments", "gaps", "gaps_count", "max_gap_seconds",
        "audible_total_seconds", "duration_seconds", "segments")})
    return payload


def good_fade_payload() -> dict:
    return {
        "ok": True, "reason": None, "fade_seconds": 30.0, "hop_seconds": 0.1,
        "audible_dbfs": -55.0, "min_drop_db": 6.0, "tolerance_db": 3.0,
        "candidate_count": 1,
        "chosen": {"source": "auto", "fade_start": 8.0, "fade_end": 38.0,
                   "buckets_db": [-20.75, -22.48, -24.66, -27.55, -31.87, -40.3],
                   "drop_db": 19.55, "early_drop_db": 3.91, "late_drop_db": 12.75,
                   "monotonic": True, "halves_declining": True, "pre_db": -20.0,
                   "post_silence_db": -180.0, "pre_audible": True, "post_silent": True,
                   "ok": True},
        "candidates": [
            {"source": "auto", "fade_start": 8.0, "fade_end": 38.0,
             "buckets_db": [-20.75, -22.48, -24.66, -27.55, -31.87, -40.3],
             "drop_db": 19.55, "early_drop_db": 3.91, "late_drop_db": 12.75,
             "monotonic": True, "halves_declining": True, "pre_db": -20.0,
             "post_silence_db": -180.0, "pre_audible": True, "post_silent": True,
             "ok": True}],
        "fade_start": 8.0, "fade_end": 38.0,
        "buckets_db": [-20.75, -22.48, -24.66, -27.55, -31.87, -40.3],
        "drop_db": 19.55, "early_drop_db": 3.91, "late_drop_db": 12.75,
        "monotonic": True, "halves_declining": True, "pre_db": -20.0,
        "pre_audible": True, "post_silence_db": -180.0, "post_silent": True,
    }


def make_diag(text: str, captured_at: str) -> dict:
    payload = dse.parse_sleep_diag_texts([text])
    payload["captured_at"] = captured_at
    payload["source"] = "mtc_probe.ocr_items（有序拼接）"
    payload["shots"] = ["diag-1.png"]
    return payload


def write_logs(ev_root: Path, *, g26: bool = True) -> None:
    write_text(ev_root / "local-verify.txt",
               "✔ 1/2 gates 全绿\n✔ 2/2 判据全过\n")
    write_text(ev_root / "gates.txt",
               "全绿：23 道闸 + 23 场考试\npbxproj 检查通过：120 个对象，3 个 target\n")
    write_text(ev_root / "swift-test.txt",
               "Executed 1200 tests, with 0 failures\nTest Suite 'All tests' passed\n")
    sim = ev_root / "simulator" / "build"
    write_text(sim / "a1-drill-result.log",
               "✔ A 跨包\n✔ B 同包\n✔ C 同包\n✔ D 系统框架\nA-1 演练通过\n")
    write_text(sim / "v3-uitest.log",
               "Executed 110 tests, with 0 failures\nTEST SUCCEEDED\n")
    write_text(ev_root / "g24-recognize-drill.log",
               "HEAD=efc6607c\n  ✔ M1 预期红\n  ✔ M2 预期红\n  ✔ M3 预期红\n  ✔ M4 预期红\n"
               "✅ G24 变异演练通过（M1,M2,M3,M4 预期红）\n")
    write_text(ev_root / "g25-heartbeat-drill.log",
               "HEAD=0ce2b1c2\n  ✔ M1 预期红\n  ✔ M2 预期红\n  ✔ M3 预期红\n  ✔ M4 预期红\n"
               "✅ G25 变异演练通过（M1,M2,M3,M4 预期红）\n")
    if g26:
        write_text(ev_root / "g26-g27-sleep-drill.log",
                   "HEAD=deadbeef\n## G26 助眠第二源（M1–M4）\n"
                   "  ✔ M1 G26 R1 预期红\n  ✔ M2 G26 R2 预期红\n"
                   "  ✔ M3 G26 R3 预期红\n  ✔ M4 G26 R9 预期红\n"
                   "## G27 音频 owner/NowPlaying（M1–M4）\n"
                   "  ✔ M1 G27 R1 预期红\n  ✔ M2 G27 R2 预期红\n"
                   "  ✔ M3 G27 R3 预期红\n  ✔ M4 G27 R3 预期红\n"
                   "真实仓库 G26：exit=0（0 命中，扫描 300 个 Swift 文件）\n"
                   "真实仓库 G27：exit=0（0 命中，扫描 300 个 Swift 文件）\n"
                   "✅ G26/G27 变异演练通过（G26 M1–M4 + G27 M1–M4 预期红；用时 88.0s）\n")


def png_shots(root: Path, round_name: str, count: int = 4) -> None:
    directory = root / EVIDENCE_REL / "device" / "sleep" / round_name
    directory.mkdir(parents=True, exist_ok=True)
    for index in range(count):
        (directory / f"m7-{round_name.replace('/', '-')}-shot-{index:02d}.png").write_bytes(
            b"\x89PNG\r\n\x1a\n" + bytes([index % 251]))


def build_fixture(root: Path, *, captured: str = GOOD_TS, g26: bool = True) -> Path:
    """合成完整 evidence/v3-M7/device/sleep/** 夹具；返回 evidence 根。"""
    ev_root = root / EVIDENCE_REL
    base = ev_root / "device" / "sleep"
    cap = captured

    # ── 快照 ──────────────────────────────────────────────────────────────────────
    pre_snap = make_snap(
        cap, recent=0, events=89,
        caches=make_caches(discover=0, images=0, media=0, url=False),
        sleep_assets=make_sleep_assets(
            cache_names=["light-rain.mp3", "heavy-rain.mp3", "thunder.mp3"]),
        playback=make_playback(position=52.354456712, duration=205.479, mode="repeatAll",
                               origin="favorites"),
        settings=make_settings(play_mode="listLoop", old_share=0.35))
    pre_after = make_snap(
        cap, recent=1, events=90,
        caches=make_caches(discover=0, images=0, media=0, url=False),
        sleep_assets=make_sleep_assets(
            cache_names=["light-rain.mp3", "heavy-rain.mp3", "thunder.mp3"]),
        playback=make_playback(position=0.42, duration=205.479, mode="repeatAll",
                               origin="favorites"))
    d_s03_snap = make_snap(
        cap, recent=1, events=90,
        sleep_presets=make_sleep_presets([rain_test_preset()]),
        sleep_assets=make_sleep_assets(cache_names=["rain-on-window.mp3", "heavy-rain.mp3",
                                                     "thunder.mp3"]),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s03r_snap = make_snap(
        cap, recent=1, events=90,
        sleep_presets=make_sleep_presets([]),
        sleep_assets=make_sleep_assets(cache_names=["rain-on-window.mp3", "heavy-rain.mp3",
                                                    "thunder.mp3"]),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s05_snap = make_snap(
        cap, recent=1, events=90,
        sleep_assets=make_sleep_assets(download_names=SLEEP_RAIN_FILES + ["white-noise.wav"]),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s05_clean_snap = make_snap(
        cap, recent=1, events=90,
        sleep_assets=make_sleep_assets(),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s06_snap = make_snap(
        cap, recent=3, events=92,
        sleep_assets=make_sleep_assets(cache_names=["rain-on-window.mp3", "thunder.mp3"]),
        caches=make_caches(discover=10, images=28, media=1, url=False),
        playback=make_playback(position=0.4, duration=205.479, mode="repeatAll",
                               origin="favorites"))
    d_s06_lock_snap = make_snap(
        cap, recent=4, events=93,
        sleep_assets=make_sleep_assets(cache_names=["rain-on-window.mp3", "thunder.mp3"]),
        caches=make_caches(discover=10, images=28, media=1, url=False),
        playback=make_playback(position=0.4, duration=205.479, mode="repeatAll",
                               origin="favorites"))
    d_s08_before = make_snap(
        cap, recent=4, events=93,
        sleep_assets=make_sleep_assets(download_names=["rain-on-window.mp3"]),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s08_snap = make_snap(
        cap, recent=4, events=93,
        sleep_assets=make_sleep_assets(download_names=["rain-on-window.mp3"]),
        caches=make_caches(discover=10, images=28, media=0, url=False))
    d_s10_snap = make_snap(
        cap, recent=4, events=93,
        sleep_assets=make_sleep_assets(download_names=["rain-on-window.mp3"],
                                       cache_names=["heavy-rain.mp3", "brown-noise.wav"]),
        caches=make_caches(discover=10, images=28, media=1, url=False))
    d_s11_snap = make_snap(
        cap, recent=5, events=97,
        sleep_assets=make_sleep_assets(download_names=["rain-on-window.mp3"],
                                       cache_names=["heavy-rain.mp3", "brown-noise.wav"]),
        caches=make_caches(discover=10, images=28, media=1, url=False),
        playback=make_playback(position=0.35, duration=205.479, mode="repeatAll",
                               origin="favorites"),
        settings=make_settings(play_mode="listLoop", old_share=0.35))
    post_snap = make_snap(
        cap, recent=0, events=97,
        sleep_assets=make_sleep_assets(),
        caches=make_caches(discover=0, images=0, media=0, url=False),
        playback=make_playback(position=0.35, duration=205.479, mode="repeatAll",
                               origin="favorites"),
        settings=make_settings(play_mode="listLoop", old_share=0.35))

    snapshots = {
        "pre/snapshot.json": pre_snap,
        "pre/snapshot_after.json": pre_after,
        "d_s03/snapshot.json": d_s03_snap,
        "d_s03_relaunch/snapshot.json": d_s03r_snap,
        "d_s05/snapshot.json": d_s05_snap,
        "d_s05_clean/snapshot.json": d_s05_clean_snap,
        "d_s06/snapshot.json": d_s06_snap,
        "d_s06_lock/snapshot.json": d_s06_lock_snap,
        "d_s08/before.json": d_s08_before,
        "d_s08/snapshot.json": d_s08_snap,
        "d_s10/snapshot.json": d_s10_snap,
        "d_s11/snapshot.json": d_s11_snap,
        "post/snapshot.json": post_snap,
    }
    for rel, payload in snapshots.items():
        write_json(root, f"{EVIDENCE_REL}/device/sleep/{rel}", payload)

    # ── 轮次 manifest（判据 id 直接来自场景 JSON；全部 PASS） ────────────────────────────
    for round_name, scenario in ROUND_SCENARIOS.items():
        rows = results_from_scenario(scenario)
        write_json(root, f"{EVIDENCE_REL}/device/sleep/{round_name}/manifest.json",
                   make_manifest(rows, cap))

    # ── 诊断（真实解析器产出的形状；一次解析即可保证计数与证据口径一致） ─────────────────
    for rel, events in DIAG_EVENTS.items():
        lines = []
        base_seconds = 0
        for index, event in enumerate(events):
            minute, second = divmod(base_seconds + index * 2, 60)
            lines.append(f"23:{10 + minute:02d}:{second:02d} [info] {event}")
        write_json(root, f"{EVIDENCE_REL}/device/sleep/{rel}",
                   make_diag("\n".join(lines) + "\n", cap))

    # ── 手动报告（机主/操作者） ─────────────────────────────────────────────────────────
    for key, ids in MANUAL_REPORTS.items():
        write_json(root, f"{EVIDENCE_REL}/device/sleep/{REPORT_PATHS[key]}",
                   make_manual_report(f"M7-SLEEP-{key}", cap, ids))

    # ── 录屏（假字节）+ audio-scan（真实 sha/bytes 对应） ───────────────────────────────
    manual = base / "manual"
    manual.mkdir(parents=True, exist_ok=True)
    ds02_bytes = b"M7-SLEEP-DS02" + b"\x01" * 600_000
    ds04_bytes = b"M7-SLEEP-DS04" + b"\x02" * 600_000
    ds10_bytes = b"M7-SLEEP-DS10" + b"\x03" * 1_100_000
    (manual / "DS02.mov").write_bytes(ds02_bytes)
    (manual / "DS04.mov").write_bytes(ds04_bytes)
    (manual / "DS10.mov").write_bytes(ds10_bytes)
    write_json(root, f"{EVIDENCE_REL}/device/sleep/d_s02/audio-scan.json", make_audio_scan(
        "manual/DS02.mov", ds02_bytes, cap, kind="ds02",
        envelope={"audible_segments": 1, "gaps": [], "gaps_count": 0,
                  "max_gap_seconds": None, "audible_total_seconds": 28.0,
                  "duration_seconds": 45.0}, fade=None))
    write_json(root, f"{EVIDENCE_REL}/device/sleep/d_s04/audio-scan.json", make_audio_scan(
        "manual/DS04.mov", ds04_bytes, cap, kind="ds04",
        envelope={"audible_segments": 1, "gaps": [], "gaps_count": 0,
                  "max_gap_seconds": None, "audible_total_seconds": 72.0,
                  "duration_seconds": 105.0}, fade=good_fade_payload()))
    write_json(root, f"{EVIDENCE_REL}/device/sleep/d_s10/audio-scan.json", make_audio_scan(
        "manual/DS10.mov", ds10_bytes, cap, kind="ds10",
        envelope={"audible_segments": 2,
                  "gaps": [{"start": 250.0, "end": 262.0, "duration": 12.0}],
                  "gaps_count": 1, "max_gap_seconds": 12.0,
                  "audible_total_seconds": 500.0, "duration_seconds": 520.0}, fade=None))

    # ── cleanup/clean-cache.json ──────────────────────────────────────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/sleep/cleanup/clean-cache.json", {
        "captured_at": cap, "ok": True, "removed": ["section-a.json", "section-b.json"],
        "note": "合成夹具",
    })

    # ── 截图（≥60 张） ────────────────────────────────────────────────────────────────
    for round_name in ROUND_SCENARIOS:
        png_shots(root, round_name, 4)
    for extra_round in ("d_s01", "d_s02", "d_s04", "d_s05", "d_s06", "d_s07", "d_s08",
                        "d_s10", "d_s11", "cleanup", "pre"):
        png_shots(root, extra_round, 2)

    # ── 日志 ─────────────────────────────────────────────────────────────────────────
    write_logs(ev_root, g26=g26)
    return ev_root


# ── 断言 helpers ─────────────────────────────────────────────────────────────────────

def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def mutate_json(path: Path, fn) -> None:
    payload = load(path)
    fn(payload)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def mutate_diag(root: Path, rel: str, fn) -> None:
    """改诊断 JSON 的解析结构（字段直改；用于坏例，不重跑 OCR）。"""
    path = root / EVIDENCE_REL / "device" / "sleep" / rel
    payload = load(path)
    fn(payload)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def base_rel(round_name: str, filename: str) -> str:
    return f"{EVIDENCE_REL}/device/sleep/{round_name}/{filename}"


def run_entry(tmp: Path) -> dict:
    return ev.device_sleep_entry(tmp, tmp / EVIDENCE_REL)


def git_commit(root: Path) -> None:
    env = dict(os.environ)
    env.update({
        "GIT_AUTHOR_NAME": "selftest", "GIT_AUTHOR_EMAIL": "selftest@example.invalid",
        "GIT_COMMITTER_NAME": "selftest", "GIT_COMMITTER_EMAIL": "selftest@example.invalid",
        "GIT_AUTHOR_DATE": COMMIT_TS, "GIT_COMMITTER_DATE": COMMIT_TS,
    })
    subprocess.run(["git", "-C", str(root), "init", "-q"], check=True, env=env)
    (root / "README.md").write_text("m7 s3 selftest\n", encoding="utf-8")
    subprocess.run(["git", "-C", str(root), "add", "README.md"], check=True, env=env)
    subprocess.run(["git", "-C", str(root), "commit", "-q", "-m", "selftest code"], check=True, env=env)


def run_main(root: Path, slices: str = "sleep") -> tuple[int, dict, str]:
    proc = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "dev" / "evidence_v3.py"),
         "--round", "v3-M7", "--root", str(root), "--device-slices", slices],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=240)
    manifest_path = root / EVIDENCE_REL / "manifest.json"
    manifest = load(manifest_path) if manifest_path.is_file() else {}
    if proc.returncode not in (0, 1):
        raise AssertionError(f"evidence_v3 main 异常退出 {proc.returncode}：{proc.stderr[-800:]}")
    return proc.returncode, manifest, proc.stdout + proc.stderr


def main() -> int:
    failures: list[str] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        print(f"  {'PASS' if cond else 'FAIL'} {name}{(' — ' + detail) if detail else ''}")
        if not cond:
            failures.append(name)

    print("M7-S3 evidence selftest：合成夹具")
    with tempfile.TemporaryDirectory() as raw:
        tmp = Path(raw)
        build_fixture(tmp)
        result = run_entry(tmp)
        false_checks = [key for key, value in result["checks"].items() if not value]
        print(f"  entry ok={result['ok']} checks={len(result['checks'])} runs={len(result['runs'])} "
              f"shots={result['screenshots_count']} issues={len(result['issues'])}")
        check("synthetic-all-green", result["ok"] is True and not false_checks and not result["issues"],
              f"false={false_checks} issues={result['issues'][:4]}")
        check("synthetic-optional-skipped",
              result["optional_rounds"] == {"ran": [], "skipped": ["d_s09"]},
              str(result["optional_rounds"]))
        required_checks = (
            "pre_baseline", "pre_sleep_clean", "pre_quiesced",
            "d_s01_sidebar_entry", "d_s01_no_placeholder",
            "d_s02_three_layers", "d_s02_sheet_volume", "d_s02_close_one_layer",
            "d_s02_all_off", "d_s02_diag", "d_s02_recording", "d_s02_manual_ear",
            "d_s03_builtin", "d_s03_saved", "d_s03_persisted_applied", "d_s03_deleted",
            "d_s04_timer_menu_cancel", "d_s04_recording", "d_s04_fade_foreground",
            "d_s04_retained_recover", "d_s04_paused_timer", "d_s04_manual_ear",
            "d_s04_lock_setup", "d_s04_lock", "d_s04_lock_manual",
            "d_s05_download_category", "d_s05_single_wav_playable", "d_s05_clean_actions",
            "d_s05_no_music_pollution", "d_s05_clean_no_music_pollution",
            "d_s05_clean_deleted_files",
            "d_s06_music_to_sleep", "d_s06_sleep_to_music", "d_s06_reenter_paused_resume",
            "d_s06_mini_hidden_restored", "d_s06_manual_no_overlap", "d_s06_clean_quiet",
            "d_s06_lock_owner", "d_s06_lock_manual",
            "d_s07_leave_tab", "d_s07_background", "d_s07_pause_retains", "d_s07_lock",
            "d_s07_reset_keeps_timer", "d_s07_manual",
            "d_s08_setup", "d_s08_manual", "d_s08_diag_offline",
            "d_s08_notice_persistent_clean",
            "d_s10_long_play", "d_s10_seam_ear", "d_s10_data_sane",
            "d_s11_regression", "d_s11_data_sane", "d_s11_lock_diag", "d_s11_manual",
            "cleanup_actions", "cleanup_post_restored",
            "sleep_videos_present", "sleep_video_integrity", "sleep_shots_present",
        )
        check("synthetic-required-checks",
              all(name in result["checks"] for name in required_checks),
              f"missing={[n for n in required_checks if n not in result['checks']]}")
        check("synthetic-counts", len(result["checks"]) == len(required_checks),
              f"checks={len(result['checks'])} expected={len(required_checks)}")
        check("synthetic-runs", len(result["runs"]) == 21
              and all(run["verdict"] == "PASS" and run["passed"] == run["total"]
                      for run in result["runs"].values())
              and all(run["passed"] >= ev.SLEEP_ROUND_MINIMUMS[name]
                      for name, run in result["runs"].items()),
              f"runs={len(result['runs'])}")
        check("synthetic-time-chain",
              result["first_captured_at"] is not None and result["last_captured_at"] is not None
              and result["first_captured_at"] <= result["last_captured_at"]
              and result["log_mtime"] == result["first_captured_at"],
              f"first={result['first_captured_at']} last={result['last_captured_at']}")
        unverified_text = " / ".join(item["check"] for item in result["unverified"])
        check("synthetic-unverified",
              len(result["unverified"]) == 19
              and "U13" in unverified_text and "源不可达" in unverified_text
              and "整夜" in unverified_text and "锁屏" in unverified_text
              and "机主手动项" in unverified_text and "坐标/OCR" in unverified_text
              and "中断恢复" in unverified_text and "application/octet-stream" in unverified_text
              and "定时中" in unverified_text
              and "D-S11 首轮" in unverified_text and "D-S07 首轮" in unverified_text
              and "CI 模拟器" in unverified_text and "84 个" in unverified_text
              and "外部请求" in unverified_text
              and "杀进程" in unverified_text,
              f"unverified={[item['check'] for item in result['unverified']]}")
        check("synthetic-videos",
              all(result["manual_videos"][name]["ok"] is True
                  for name in ("manual/DS02.mov", "manual/DS04.mov", "manual/DS10.mov")),
              str({k: v["ok"] for k, v in result["manual_videos"].items()}))
        check("synthetic-pre-baseline",
              result["pre"]["favorites"]["titles"] == ["你比从前快乐"]
              and result["pre"]["sleep_assets"]["cache_count"] == 3
              and result["pre"]["quiesced_position"] == 0.42
              and result["pre"]["playback"]["position"] == 52.354456712,
              f"pre={result['pre']['sleep_assets']} quiesced={result['pre']['quiesced_position']}")
        check("synthetic-post-restored",
              result["post"]["favorites"]["titles"] == ["你比从前快乐"]
              and result["post"]["sleep_assets"] == {"downloads_count": 0, "cache_count": 0}
              and result["post"]["caches"]["discover"] == 0,
              f"post={result['post']}")
        check("synthetic-fade-facts",
              result["d_s04"]["audio"]["fade"]["ok"] is True
              and result["d_s04"]["audio"]["fade"]["drop_db"] >= 6.0
              and result["d_s04"]["audio"]["fade"]["halves_declining"] is True,
              f"fade={result['d_s04']['audio']['fade']}")
        check("synthetic-d_s05-files",
              result["d_s05"]["downloads"]["count"] == 9
              and "white-noise.wav" in (result["d_s05"]["downloads"]["names"] or [])
              and result["d_s05"]["downloads"]["extensions"] == {".mp3": 8, ".wav": 1},
              f"d_s05={result['d_s05']['downloads']}")
        check("synthetic-d_s06-owner",
              result["d_s06"]["owner"]["acquire"]["sleep"] == 2
              and result["d_s06"]["owner"]["yield"].get("music->sleep") == 2
              and result["d_s06"]["owner"]["yield"].get("sleep->music") == 1,
              f"owner={result['d_s06']['owner']}")

        # 可选 D-S09（U13 探针，需另批预算）：做了 → +1 check、optional ran、U13 从 unverified 移除；
        # 探针不足 8 条/坏 → 红；目录存在但缺 manifest → issue（不静默忽略）。
        d_s09_dir = tmp / EVIDENCE_REL / "device/sleep/d_s09"
        d_s09_dir.mkdir(parents=True, exist_ok=True)
        probe = {"captured_at": GOOD_TS, "network": "Wi-Fi", "ok": True,
                 "license": {"checked": True, "conclusion": "测试结论：保留署名"},
                 "probe": [{"id": f"id-{i}", "url": "https://example.invalid/x", "status": 200,
                            "content_type": "audio/mpeg", "bytes": 1000, "ok": True}
                           for i in range(8)]}
        (d_s09_dir / "source-probe.json").write_text(
            json.dumps(probe, ensure_ascii=False), encoding="utf-8")
        (d_s09_dir / "manifest.json").write_text(json.dumps({
            "captured_at": GOOD_TS, "verdict": "PASS",
            "results": [{"id": "d_s09-source-probe", "ok": True}]}, ensure_ascii=False),
            encoding="utf-8")
        result09 = run_entry(tmp)
        check("optional-d_s09-ran",
              result09["ok"] is True and result09["checks"].get("d_s09_source_probe") is True
              and len(result09["checks"]) == len(required_checks) + 1
              and result09["optional_rounds"] == {"ran": ["d_s09"], "skipped": []}
              and all("U13" not in item["check"] for item in result09["unverified"])
              and len(result09["unverified"]) == len(result["unverified"]) - 1,
              f"ok={result09['ok']} opt={result09['optional_rounds']} unv={len(result09['unverified'])}")
        (d_s09_dir / "source-probe.json").write_text(json.dumps({
            **probe, "probe": probe["probe"][:7]}, ensure_ascii=False), encoding="utf-8")
        bad09 = run_entry(tmp)
        check("optional-d_s09-bad-probe-red",
              bad09["ok"] is False and bad09["checks"].get("d_s09_source_probe") is False,
              f"ok={bad09['ok']} check={bad09['checks'].get('d_s09_source_probe')}")
        (d_s09_dir / "manifest.json").unlink()
        bad09b = run_entry(tmp)
        check("optional-d_s09-dir-without-manifest",
              bad09b["ok"] is False and any("d_s09" in item for item in bad09b["issues"]),
              f"issues={bad09b['issues']}")

    print("M7-S3 evidence selftest：坏例必红")

    def bad_case(name: str, mutate, expect_check: str | None = None, issue_part: str | None = None) -> None:
        with tempfile.TemporaryDirectory() as raw_bad:
            bad = Path(raw_bad)
            build_fixture(bad)
            mutate(bad)
            res = run_entry(bad)
            ok = res["ok"] is False
            if expect_check is not None:
                ok = ok and res["checks"].get(expect_check) is False
            if issue_part is not None:
                ok = ok and any(issue_part in item for item in res["issues"])
            detail = f"ok={res['ok']} check={expect_check}={res['checks'].get(expect_check)}"
            if not ok:
                detail += f" issues={res['issues'][:4]}"
            check(name, ok, detail)

    bad_case("bad-missing-round",
             lambda b: (b / base_rel("d_s05_clean", "manifest.json")).unlink(),
             issue_part="d_s05_clean", expect_check="d_s05_clean_actions")
    bad_case("bad-verdict-fail",
             lambda b: mutate_json(b / base_rel("d_s02", "manifest.json"),
                                   lambda m: m.update({"verdict": "FAIL"})),
             issue_part="d_s02 轮 verdict != PASS")
    bad_case("bad-result-false",
             lambda b: mutate_json(b / base_rel("d_s01", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "d_s01-sidebar-entry"]),
             expect_check="d_s01_sidebar_entry")
    bad_case("bad-pre-favorites-dirty",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["favorites"].update(
                                       {"count": 2, "titles": ["你比从前快乐", "晴天"]})),
             expect_check="pre_baseline")
    bad_case("bad-pre-legacy-sha-format",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["legacy"].update({"downloads_sha256": "not-a-sha"})),
             expect_check="pre_baseline")
    bad_case("bad-pre-old-downloads",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["sleep_assets"].update(
                                       {"downloads": dse.summarize_sleep_asset_files(
                                           "x", "downloads", ["heavy-rain.mp3"],
                                           {"heavy-rain.mp3": {"bytes": 1000, "is_dir": False}},
                                           exists=True)})),
             expect_check="pre_sleep_clean")
    bad_case("bad-pre-cache-not-empty",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["caches"]["discover"].update(
                                       {"present": True, "file_count": 3})),
             expect_check="pre_sleep_clean")
    bad_case("bad-pre-not-quiesced",
             lambda b: mutate_json(b / base_rel("pre", "snapshot_after.json"),
                                   lambda s: s["playback_snapshot"].update({"position": 52.35})),
             expect_check="pre_quiesced")
    bad_case("bad-d_s01-no-moon",
             lambda b: mutate_json(b / base_rel("d_s01", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "d_s01-no-moon-entry"]),
             expect_check="d_s01_sidebar_entry")
    bad_case("bad-d_s02-three-layers-missing",
             lambda b: mutate_json(b / base_rel("d_s02", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "d_s02-playing-3"]),
             expect_check="d_s02_three_layers")
    # 诊断去掉一层 prepare:ok → d_s02_diag 红
    bad_case("bad-d_s02-diag-prepare",
             lambda b: mutate_diag(b, "d_s02/diag-ocr.json",
                                   lambda d: d["sleep"]["prepare"].update(
                                       {"ok": 2, "ok_ids": ["heavy-rain", "thunder"]})),
             expect_check="d_s02_diag")
    # 3 层录制太短（有声 <12s）→ d_s02_recording 红
    bad_case("bad-d_s02-recording-silent",
             lambda b: mutate_json(b / base_rel("d_s02", "audio-scan.json"),
                                   lambda a: a["envelope"].update(
                                       {"audible_total_seconds": 4.0})),
             expect_check="d_s02_recording")
    bad_case("bad-d_s02-manual-ear",
             lambda b: mutate_json(b / base_rel("d_s02", "manual-report.json"),
                                   lambda r: r["checks"][0].update({"ok": False})),
             expect_check="d_s02_manual_ear")
    # 弹层音量没变（expect_no 未命中）→ d_s02_sheet_volume 红
    bad_case("bad-d_s02-sheet-volume",
             lambda b: mutate_json(b / base_rel("d_s02", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "d_s02-sheet-volume-changed"]),
             expect_check="d_s02_sheet_volume")
    # 自定义组合落盘音量不对（thunder 0.25→0.9）→ d_s03_saved 红
    bad_case("bad-d_s03-mix-volume",
             lambda b: mutate_json(b / base_rel("d_s03", "snapshot.json"),
                                   lambda s: s["sleep_presets"]["presets"][0]["mix"][1].update(
                                       {"volume": 0.9})),
             expect_check="d_s03_saved")
    bad_case("bad-d_s03-not-persisted",
             lambda b: mutate_json(b / base_rel("d_s03", "snapshot.json"),
                                   lambda s: s.update({"sleep_presets": make_sleep_presets([])})),
             expect_check="d_s03_saved")
    bad_case("bad-d_s03-delete-failed",
             lambda b: mutate_json(b / base_rel("d_s03_relaunch", "snapshot.json"),
                                   lambda s: s.update(
                                       {"sleep_presets": make_sleep_presets([rain_test_preset()])})),
             expect_check="d_s03_deleted")
    # 淡出趋势不达标（drop 2 dB）→ d_s04_fade_foreground 红
    bad_case("bad-d_s04-fade-flat",
             lambda b: mutate_json(b / base_rel("d_s04", "audio-scan.json"),
                                   lambda a: a["fade"].update(
                                       {"ok": False, "drop_db": 2.0,
                                        "chosen": {**a["fade"]["chosen"], "ok": False,
                                                   "drop_db": 2.0}})),
             expect_check="d_s04_fade_foreground")
    # 淡出结束未置 retained（stop.retained=0）→ d_s04_fade_foreground 红
    bad_case("bad-d_s04-no-retained",
             lambda b: mutate_diag(b, "d_s04/diag-ocr.json",
                                   lambda d: d["sleep"]["stop"].update(
                                       {"retained": 0, "idle": 1})),
             expect_check="d_s04_fade_foreground")
    # 暂停到点却进入淡出（fade.start=2）→ d_s04_paused_timer 红
    bad_case("bad-d_s04-paused-timer-faded",
             lambda b: mutate_diag(b, "d_s04/diag-ocr.json",
                                   lambda d: d["sleep"]["fade"].update(
                                       {"start": 2, "done": 2})),
             expect_check="d_s04_paused_timer")
    # 锁屏定时未触发/未 reconcile → d_s04_lock 红
    bad_case("bad-d_s04-lock-not-fired",
             lambda b: mutate_diag(b, "d_s04_lock/diag/diag-ocr.json",
                                   lambda d: (d["sleep"]["timer"].update({"fired": 0}),
                                              d["sleep"]["reconcile"].update({"count": 0}))),
             expect_check="d_s04_lock")
    bad_case("bad-d_s04-lock-manual",
             lambda b: mutate_json(b / base_rel("d_s04_lock", "manual-report.json"),
                                   lambda r: r["checks"][0].update({"ok": False})),
             expect_check="d_s04_lock")
    # 下载文件缺 wav → d_s05_download_category / d_s05_single_wav_playable 红
    def _drop_wav(b: Path) -> None:
        mutate_json(b / base_rel("d_s05", "snapshot.json"),
                    lambda s: s["sleep_assets"].update(
                        {"downloads": make_asset_dir(
                            "/Library/Application Support/SleepSounds", "downloads",
                            SLEEP_RAIN_FILES)}))
    bad_case("bad-d_s05-wav-missing", _drop_wav, expect_check="d_s05_single_wav_playable")
    bad_case("bad-d_s05-category-count", _drop_wav, expect_check="d_s05_download_category")
    # 音乐下载记录被污染（Data/Downloads.json 多 1 条）→ d_s05_no_music_pollution 红
    bad_case("bad-d_s05-music-download-polluted",
             lambda b: mutate_json(b / base_rel("d_s05", "snapshot.json"),
                                   lambda s: s.update({"downloads": make_downloads(1, 1)})),
             expect_check="d_s05_no_music_pollution")
    # Download/Music 被助眠下载污染（688→697）→ d_s05_no_music_pollution 红
    bad_case("bad-d_s05-legacy-music-polluted",
             lambda b: mutate_json(b / base_rel("d_s05", "snapshot.json"),
                                   lambda s: s["legacy"]["file_counts"].update(
                                       {"Download/Music": 697})),
             expect_check="d_s05_no_music_pollution")
    bad_case("bad-d_s05-clean-cache-not-cleared",
             lambda b: mutate_diag(b, "d_s05_clean/diag-ocr.json",
                                   lambda d: d["sleep"]["cache"].update({"cleared": 0})),
             expect_check="d_s05_clean_actions")
    bad_case("bad-d_s05-clean-download-left",
             lambda b: mutate_json(b / base_rel("d_s05_clean", "snapshot.json"),
                                   lambda s: s["sleep_assets"].update(
                                       {"downloads": make_asset_dir(
                                           "/Library/Application Support/SleepSounds",
                                           "downloads", ["heavy-rain.mp3"])})),
             expect_check="d_s05_clean_deleted_files")
    # D-S05 清理轮里音乐侧被改（事件增长）→ d_s05_clean_no_music_pollution 红
    bad_case("bad-d_s05-clean-events-grow",
             lambda b: mutate_json(b / base_rel("d_s05_clean", "snapshot.json"),
                                   lambda s: s["heartbeat"].update(
                                       {"events_count": 99, "events": s["heartbeat"]["events"] + [{}] * 9})),
             expect_check="d_s05_clean_no_music_pollution")
    # 互斥：缺 music→sleep 的 yield → d_s06_music_to_sleep 红
    bad_case("bad-d_s06-music-to-sleep-yield",
             lambda b: mutate_diag(b, "d_s06/diag-ocr.json",
                                   lambda d: d["owner"]["yield"].update({"music->sleep": 0})),
             expect_check="d_s06_music_to_sleep")
    # 互斥：sleep→music 没让位（缺 sleep.yield:music）→ d_s06_sleep_to_music 红
    bad_case("bad-d_s06-sleep-yield",
             lambda b: mutate_diag(b, "d_s06/diag-ocr.json",
                                   lambda d: d["sleep"]["yield"].update({"music": 0})),
             expect_check="d_s06_sleep_to_music")
    # 旧 owner 迟到 release（stale-release:sleep>0）→ d_s06_clean_quiet 红
    bad_case("bad-d_s06-stale-release",
             lambda b: mutate_diag(b, "d_s06/diag-ocr.json",
                                   lambda d: d["owner"]["stale_release"].update({"sleep": 1})),
             expect_check="d_s06_clean_quiet")
    # 锁屏 next 误拉音乐（yield sleep->music=1）→ d_s06_lock_owner 红
    bad_case("bad-d_s06-lock-music-restarted",
             lambda b: mutate_diag(b, "d_s06_lock/diag/diag-ocr.json",
                                   lambda d: (d["owner"]["yield"].update({"sleep->music": 1}),
                                              d["sleep"]["yield"].update({"music": 1}))),
             expect_check="d_s06_lock_owner")
    bad_case("bad-d_s06-lock-manual",
             lambda b: mutate_json(b / base_rel("d_s06_lock", "manual-report.json"),
                                   lambda r: r["checks"][3].update({"ok": False})),
             expect_check="d_s06_lock_owner")
    # 重置后定时丢了（timer.cancel=0）→ d_s07_reset_keeps_timer 红
    bad_case("bad-d_s07-timer-cancel-missing",
             lambda b: mutate_diag(b, "d_s07/lock_diag/diag-ocr.json",
                                   lambda d: d["sleep"]["timer"].update({"cancel": 0})),
             expect_check="d_s07_reset_keeps_timer")
    # 重置后误置 retained（fade/fired 出现）→ d_s07_reset_keeps_timer 红
    bad_case("bad-d_s07-timer-fired",
             lambda b: mutate_diag(b, "d_s07/lock_diag/diag-ocr.json",
                                   lambda d: d["sleep"]["timer"].update({"fired": 1})),
             expect_check="d_s07_reset_keeps_timer")
    bad_case("bad-d_s07-manual",
             lambda b: mutate_json(b / base_rel("d_s07", "manual-report.json"),
                                   lambda r: r["checks"][1].update({"ok": False})),
             expect_check="d_s07_lock")
    # 离线仍然走远程（playable.remote=1）→ d_s08_diag_offline 红
    bad_case("bad-d_s08-offline-remote",
             lambda b: mutate_diag(b, "d_s08/diag/diag-ocr.json",
                                   lambda d: d["sleep"]["playable"].update(
                                       {"remote": 1, "offline": 0})),
             expect_check="d_s08_diag_offline")
    bad_case("bad-d_s08-no-notice",
             lambda b: mutate_diag(b, "d_s08/diag/diag-ocr.json",
                                   lambda d: d["sleep"]["notice"].update(
                                       {"counts": {}, "total": 0})),
             expect_check="d_s08_diag_offline")
    bad_case("bad-d_s08-cache-left",
             lambda b: mutate_json(b / base_rel("d_s08", "snapshot.json"),
                                   lambda s: s["sleep_assets"].update(
                                       {"cache": make_asset_dir(
                                           "/Library/Caches/SleepSounds", "cache",
                                           ["heavy-rain.mp3"])})),
             expect_check="d_s08_notice_persistent_clean")
    bad_case("bad-d_s08-manual",
             lambda b: mutate_json(b / base_rel("d_s08", "manual-report.json"),
                                   lambda r: r["checks"][0].update({"ok": False})),
             expect_check="d_s08_manual")
    # D-S08 期间心跳事件增长（音乐被误拉起/额外播放）→ d_s08_notice_persistent_clean 红
    bad_case("bad-d_s08-events-grow",
             lambda b: mutate_json(b / base_rel("d_s08", "snapshot.json"),
                                   lambda s: s.update({"heartbeat": make_heartbeat(94)})),
             expect_check="d_s08_notice_persistent_clean")
    # 长播缓存缺 wav → d_s10_long_play 红
    bad_case("bad-d_s10-wav-not-cached",
             lambda b: mutate_json(b / base_rel("d_s10", "snapshot.json"),
                                   lambda s: s["sleep_assets"]["cache"].update(
                                       {"audio_names": ["heavy-rain.mp3"],
                                        "audio_count": 1})),
             expect_check="d_s10_long_play")
    # 长播录屏坏 sha → d_s10_long_play + sleep_video_integrity 红
    bad_case("bad-d_s10-bad-video-sha",
             lambda b: mutate_json(b / base_rel("d_s10", "audio-scan.json"),
                                   lambda a: a.update({"video_sha256": "0" * 64})),
             expect_check="d_s10_long_play")
    bad_case("bad-d_s10-manual",
             lambda b: mutate_json(b / base_rel("d_s10", "manual-report.json"),
                                   lambda r: r["checks"][0].update({"ok": False})),
             expect_check="d_s10_seam_ear")
    # D-S10 期间心跳事件/最近播放增长（不应有音乐播放）→ d_s10_data_sane 红
    bad_case("bad-d_s10-events-grow",
             lambda b: mutate_json(b / base_rel("d_s10", "snapshot.json"),
                                   lambda s: s.update({"heartbeat": make_heartbeat(94)})),
             expect_check="d_s10_data_sane")
    # D-S11：设置页混入「助眠模式」（D9 破）→ d_s11_regression 红
    bad_case("bad-d_s11-settings-sleep-entry",
             lambda b: mutate_json(b / base_rel("d_s11", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "d_s11-settings-no-sleep"]),
             expect_check="d_s11_regression")
    # D-S11：播放断点未静默（position=45）→ d_s11_data_sane 红
    bad_case("bad-d_s11-not-quiesced",
             lambda b: mutate_json(b / base_rel("d_s11", "snapshot.json"),
                                   lambda s: s["playback_snapshot"].update({"position": 45.0})),
             expect_check="d_s11_data_sane")
    # D-S11：旧版被改 → d_s11_data_sane 红
    bad_case("bad-d_s11-legacy-changed",
             lambda b: mutate_json(b / base_rel("d_s11", "snapshot.json"),
                                   lambda s: s["legacy"].update({"downloads_sha256": "9" * 64})),
             expect_check="d_s11_data_sane")
    bad_case("bad-d_s11-manual",
             lambda b: mutate_json(b / base_rel("d_s11", "manual-report.json"),
                                   lambda r: r["checks"][0].update({"ok": False})),
             expect_check="d_s11_manual")
    # cleanup/post：post 收藏未复原 → cleanup_post_restored 红
    bad_case("bad-post-favorites-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["favorites"].update(
                                       {"count": 2, "titles": ["你比从前快乐", "晴天"]})),
             expect_check="cleanup_post_restored")
    # post 搜索/最近未清
    bad_case("bad-post-recent-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["recent_plays"].update({"count": 1})),
             expect_check="cleanup_post_restored")
    # post 事件未涨（events < pre）
    bad_case("bad-post-events-not-grow",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s.update({"heartbeat": make_heartbeat(80)})),
             expect_check="cleanup_post_restored")
    # post 旧版被改
    bad_case("bad-post-legacy-changed",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["legacy"].update({"legacy_record_count": 687})),
             expect_check="cleanup_post_restored")
    # post 缓存残留
    bad_case("bad-post-cache-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["caches"]["media"].update(
                                       {"present": True, "file_count": 2})),
             expect_check="cleanup_post_restored")
    # post 旧 SleepSounds 缓存残留
    bad_case("bad-post-sleep-cache-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["sleep_assets"].update(
                                       {"cache": make_asset_dir(
                                           "/Library/Caches/SleepSounds", "cache",
                                           ["heavy-rain.mp3"])})),
             expect_check="cleanup_post_restored")
    # post 断点未静默
    bad_case("bad-post-not-quiesced",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["playback_snapshot"].update({"position": 50.0})),
             expect_check="cleanup_post_restored")
    bad_case("bad-clean-cache-failed",
             lambda b: mutate_json(b / base_rel("cleanup", "clean-cache.json"),
                                   lambda c: c.update({"ok": False})),
             expect_check="cleanup_post_restored")
    # 录屏缺失 → sleep_videos_present / d_s02_recording 红
    bad_case("bad-ds02-video-missing",
             lambda b: (b / EVIDENCE_REL / "device/sleep/manual/DS02.mov").unlink(),
             expect_check="sleep_videos_present")
    # 录屏字节坏 sha → sleep_video_integrity 红
    bad_case("bad-ds04-video-tampered",
             lambda b: (b / EVIDENCE_REL / "device/sleep/manual/DS04.mov").write_bytes(
                 b"tampered" + b"\x00" * 600_000),
             expect_check="sleep_video_integrity")
    bad_case("bad-cleanup-manifest",
             lambda b: mutate_json(b / base_rel("cleanup", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "cleanup-zero-tracks"]),
             expect_check="cleanup_actions")

    print("M7-S3 evidence selftest：evidence_v3 main() 合成 manifest + 时间链 + g26-g27 位")
    with tempfile.TemporaryDirectory() as raw_main:
        root = Path(raw_main)
        ev_root = build_fixture(root, captured=GOOD_TS, g26=True)
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "sleep")
        criteria = manifest.get("criteria", [])
        device = next((item for item in criteria if item.get("id") == "device/sleep"), {})
        false_checks = [key for key, value in (device.get("checks") or {}).items() if not value]
        ids = [item.get("id") for item in criteria]
        print(f"  main rc={code} criteria={ids} device.ok={device.get('ok')} "
              f"checks={len(device.get('checks') or {})} shots={len(manifest.get('screenshots', []))}")
        check("main-synthetic-manifest", code == 0 and bool(manifest)
              and device.get("ok") is True and device.get("id") == "device/sleep"
              and not false_checks and device.get("issues") == [],
              f"rc={code} false={false_checks} issues={device.get('issues')}")
        check("main-criteria-append-only",
              len(criteria) == 9 and criteria[2].get("id") == "swift-test.txt"
              and criteria[2].get("executed") == 1200
              and ids[-2] == "g26-g27-sleep-drill.log"
              and criteria[-2].get("ok") is True
              and ids[-1] == "device/sleep",
              f"ids={ids}")
        # 切片只收本片 device entry；g24/g25 演练日志按 S1/S2 既有逻辑「文件存在即追加」保留（非本片 device 证据），
        # 不因 sleep 切片而改变 S1/S2 语义。
        check("main-s3-slice-no-s1-s2-device",
              "device/recognize" not in ids and "device/heartbeat" not in ids
              and "device/discover" not in ids and "device/discover-s2" not in ids
              and "g24-recognize-drill.log" in ids and "g25-heartbeat-drill.log" in ids,
              f"ids={ids}")
        check("main-device-meta",
              device.get("first_captured_at") == GOOD_TS
              and device.get("last_captured_at") is not None
              and device.get("last_captured_at") >= GOOD_TS
              and device.get("log_mtime") == GOOD_TS
              and device.get("screenshots_count") == len(manifest.get("screenshots", []))
              and device.get("optional_rounds") == {"ran": [], "skipped": ["d_s09"]}
              and "pre" in device and "post" in device
              and "d_s02" in device and "d_s04" in device and "d_s06" in device
              and "d_s08" in device and "d_s11" in device,
              f"first={device.get('first_captured_at')} last={device.get('last_captured_at')} "
              f"shots={device.get('screenshots_count')}")

    with tempfile.TemporaryDirectory() as raw_no_g26:
        root = Path(raw_no_g26)
        ev_root = build_fixture(root, captured=GOOD_TS, g26=False)
        write_logs(ev_root, g26=False)
        git_commit(root)
        code, manifest, _ = run_main(root, "sleep")
        criteria = manifest.get("criteria", [])
        g26_entry = next((item for item in criteria if item.get("id") == "g26-g27-sleep-drill.log"), {})
        device = next((item for item in criteria if item.get("id") == "device/sleep"), {})
        check("g26-missing-red-placeholder",
              code == 1 and g26_entry.get("ok") is False
              and "待生成" in str(g26_entry.get("reason"))
              and device.get("ok") is True,
              f"rc={code} g26={g26_entry.get('ok')} device={device.get('ok')}")

    # 真机前实际状态：g26-g27 演练已落盘，但 device/sleep 尚未跑 → 演练 ok + device/sleep 红占位（不能假绿）
    with tempfile.TemporaryDirectory() as raw_g26_only:
        root = Path(raw_g26_only)
        ev_root = root / EVIDENCE_REL
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "sleep")
        criteria = manifest.get("criteria", [])
        g26_entry = next((item for item in criteria if item.get("id") == "g26-g27-sleep-drill.log"), {})
        dev = next((item for item in criteria if item.get("id") == "device/sleep"), {})
        check("g26-present-sleep-unrun-red-placeholder",
              code == 1 and g26_entry.get("ok") is True and dev.get("ok") is False
              and "未跑" in str(dev.get("reason") or ""),
              f"rc={code} g26={g26_entry.get('ok')} dev={dev.get('ok')} reason={dev.get('reason')}")

    # S3 **未跑**（无 device/sleep、无 g26-g27 日志）→ --device-slices sleep 仍红占位（不能假绿）
    with tempfile.TemporaryDirectory() as raw_unrun:
        root = Path(raw_unrun)
        ev_root = root / EVIDENCE_REL
        write_logs(ev_root, g26=False)
        (ev_root / "g24-recognize-drill.log").unlink()
        (ev_root / "g25-heartbeat-drill.log").unlink()
        git_commit(root)
        code, manifest, _ = run_main(root, "sleep")
        criteria = manifest.get("criteria", [])
        ids = [item.get("id") for item in criteria]
        dev = next((item for item in criteria if item.get("id") == "device/sleep"), {})
        g26 = next((item for item in criteria if item.get("id") == "g26-g27-sleep-drill.log"), {})
        check("s3-unrun-red-placeholder",
              code == 1 and dev.get("ok") is False
              and "未跑" in str(dev.get("reason") or "")
              and g26.get("ok") is False and "待生成" in str(g26.get("reason") or "")
              and ids[-2:] == ["g26-g27-sleep-drill.log", "device/sleep"],
              f"rc={code} ids={ids} dev={dev.get('ok')} g26={g26.get('ok')}")

    with tempfile.TemporaryDirectory() as raw_s1:
        root = Path(raw_s1)
        ev_root = build_fixture(root, captured=GOOD_TS, g26=True)
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "recognize")
        ids = [item.get("id") for item in manifest.get("criteria", [])]
        check("s1-slice-not-polluted-by-s3",
              code == 0 and "g26-g27-sleep-drill.log" not in ids
              and "device/sleep" not in ids and "g24-recognize-drill.log" in ids,
              f"rc={code} ids={ids}")

    with tempfile.TemporaryDirectory() as raw_s2:
        root = Path(raw_s2)
        ev_root = build_fixture(root, captured=GOOD_TS, g26=True)
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "heartbeat")
        ids = [item.get("id") for item in manifest.get("criteria", [])]
        check("s2-slice-not-polluted-by-s3",
              code == 0 and "g26-g27-sleep-drill.log" not in ids
              and "device/sleep" not in ids and "g25-heartbeat-drill.log" in ids,
              f"rc={code} ids={ids}")

    # 真机前预设备：--device-slices none → 7 条（base 5 + g24 + g25），不含 g26-g27 / device/sleep
    with tempfile.TemporaryDirectory() as raw_none:
        root = Path(raw_none)
        ev_root = build_fixture(root, captured=GOOD_TS, g26=True)
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "none")
        ids = [item.get("id") for item in manifest.get("criteria", [])]
        check("pre-device-none-7-criteria",
              code == 0 and len(ids) == 7
              and "g26-g27-sleep-drill.log" not in ids and "device/sleep" not in ids
              and "g24-recognize-drill.log" in ids and "g25-heartbeat-drill.log" in ids
              and ids[2] == "swift-test.txt",
              f"rc={code} ids={ids}")

    with tempfile.TemporaryDirectory() as raw_bad_time:
        root = Path(raw_bad_time)
        ev_root = build_fixture(root, captured=BAD_TS, g26=True)
        write_logs(ev_root, g26=True)
        git_commit(root)
        code, manifest, _ = run_main(root, "sleep")
        device = next((item for item in manifest.get("criteria", [])
                       if item.get("id") == "device/sleep"), {})
        missing = device.get("missing_result_lines") or []
        print(f"  bad-time rc={code} device.ok={device.get('ok')} missing={missing[:2]}")
        check("bad-time-chain-red", code == 1 and device.get("ok") is False
              and device.get("log_mtime") == BAD_TS
              and any("早于 code commit" in line for line in missing),
              f"rc={code} ok={device.get('ok')} missing={missing[:2]}")
        check("bad-time-other-criteria-still-ok",
              any(item.get("id") == "g26-g27-sleep-drill.log" and item.get("ok") is True
                  for item in manifest.get("criteria", [])))

    print("M7-S3 evidence selftest：真实仓库既有 entry 不受影响")
    real_g26 = ROOT / "evidence" / "v3-M7" / "g26-g27-sleep-drill.log"
    if real_g26.is_file():
        entry = ev.log_entry(
            ROOT, ROOT / "evidence" / "v3-M7", "g26-g27-sleep-drill.log",
            "python3 tools/dev/g26_g27_sleep_drill.py（本机 WSL；G26 M1–M4 + G27 M1–M4 预期红）",
            ev.g26_lines if hasattr(ev, "g26_lines") else
            [r"## G26", r"## G27", r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4",
             r"真实仓库 G26：exit=0", r"真实仓库 G27：exit=0", r"G26/G27 变异演练通过"])
        check("real-g26-g27-drill-log-ok", entry.get("ok") is True,
              f"ok={entry.get('ok')} missing={entry.get('missing_result_lines')}")
    else:
        print("  SKIP 真实 evidence/v3-M7/g26-g27-sleep-drill.log 尚未落盘（G26/G27 演练后生成）")
    m6 = ROOT / "evidence" / "v3-M6"
    if (m6 / "device" / "discover" / "s2_pre" / "snapshot.json").is_file():
        s1 = ev.device_discover_entry(ROOT, m6)
        s2 = ev.device_discover_s2_entry(ROOT, m6)
        check("real-m6-s1-still-ok", s1["ok"] is True and len(s1["checks"]) == 39,
              f"ok={s1['ok']} checks={len(s1['checks'])}")
        check("real-m6-s2-still-ok", s2["ok"] is True and len(s2["checks"]) == 77,
              f"ok={s2['ok']} checks={len(s2['checks'])} issues={s2['issues'][:3]}")
    else:
        print("  SKIP 真实 evidence/v3-M6 不存在")
    if (ROOT / "evidence" / "v3-M7" / "device" / "recognize" / "pre" / "snapshot.json").is_file():
        real = ev.device_recognize_entry(ROOT, ROOT / "evidence" / "v3-M7")
        check("real-v3-m7-s1-entry-ok", real["ok"] is True,
              f"ok={real['ok']} checks={len(real['checks'])} issues={real['issues'][:4]}")
    else:
        print("  SKIP 真实 evidence/v3-M7/device/recognize 尚未落盘")
    if (ROOT / "evidence" / "v3-M7" / "device" / "heartbeat" / "pre" / "snapshot.json").is_file():
        real_hb = ev.device_heartbeat_entry(ROOT, ROOT / "evidence" / "v3-M7")
        check("real-v3-m7-s2-entry-ok", real_hb["ok"] is True,
              f"ok={real_hb['ok']} checks={len(real_hb['checks'])} issues={real_hb['issues'][:4]}")
    else:
        print("  SKIP 真实 evidence/v3-M7/device/heartbeat 尚未落盘（真机段生成后再跑本项）")
    if (ROOT / "evidence" / "v3-M7" / "device" / "sleep" / "pre" / "snapshot.json").is_file():
        real_sl = ev.device_sleep_entry(ROOT, ROOT / "evidence" / "v3-M7")
        check("real-v3-m7-s3-entry-ok", real_sl["ok"] is True,
              f"ok={real_sl['ok']} checks={len(real_sl['checks'])} issues={real_sl['issues'][:4]}")
    else:
        print("  SKIP 真实 evidence/v3-M7/device/sleep 尚未落盘（真机段生成后再跑本项）")

    # 工具自测（同一份解析器/淡出判据）
    tool = subprocess.run([sys.executable, str(ROOT / "tools" / "dev" / "device_sleep_evidence.py"),
                           "--selftest"], capture_output=True, text=True, encoding="utf-8",
                          errors="replace", timeout=120)
    # 场景 ↔ 证据一致性：证据会读 diag 的轮次，其场景必须包含「复制全部」步骤（否则真机跑完没诊断）；
    # 同时核对 21 个场景的 check 数 ≥ 证据 rounds 下限（防止改场景时把判据步骤删掉）。
    scenario_dir = ROOT / "tools/dev/scenarios/mtc"
    diag_rounds = {
        "M7_SLEEP_DS02": "d_s02", "M7_SLEEP_DS03": "d_s03",
        "M7_SLEEP_DS03_RELAUNCH": "d_s03_relaunch", "M7_SLEEP_DS04": "d_s04",
        "M7_SLEEP_DS04_LOCK_DIAG": "d_s04_lock/diag", "M7_SLEEP_DS05": "d_s05",
        "M7_SLEEP_DS05_CLEAN": "d_s05_clean", "M7_SLEEP_DS06": "d_s06",
        "M7_SLEEP_DS06_LOCK_DIAG": "d_s06_lock/diag",
        "M7_SLEEP_DS07_LOCK_DIAG": "d_s07/lock_diag",
        "M7_SLEEP_DS08_DIAG": "d_s08/diag", "M7_SLEEP_DS10": "d_s10",
    }
    missing_diag = []
    for scenario_name, round_name in diag_rounds.items():
        path = scenario_dir / f"{scenario_name}.json"
        steps = json.loads(path.read_text(encoding="utf-8")) if path.is_file() else []
        if not any(str(step.get("id", "")).endswith("-copy-diag") for step in steps):
            missing_diag.append(f"{scenario_name}（{round_name}）")
    check("scenarios-diag-coverage", not missing_diag, f"缺复制诊断步骤：{missing_diag}")
    scenario_counts = {}
    for path in sorted(scenario_dir.glob("M7_SLEEP_*.json")):
        steps = json.loads(path.read_text(encoding="utf-8"))
        scenario_counts[path.stem] = sum(1 for step in steps if step.get("id"))
    check("scenarios-check-id-coverage",
          len(scenario_counts) == 21
          and sum(scenario_counts.values()) == 348
          and scenario_counts.get("M7_SLEEP_DS06", 0) >= 20
          and scenario_counts.get("M7_SLEEP_DS06_LOCK_DIAG", 0) >= 10
          and scenario_counts.get("M7_SLEEP_PRE", 0) >= 1,
          f"scenarios={len(scenario_counts)} ids={sum(scenario_counts.values())}")

    check("device-sleep-evidence-selftest", tool.returncode == 0
          and "selftest: OK" in tool.stdout,
          f"rc={tool.returncode} tail={tool.stdout.strip().splitlines()[-1:] }")

    print(f"selftest: {'OK' if not failures else 'FAIL'}（{len(failures)} 项失败）")
    for name in failures:
        print(f"  ✘ {name}")
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
