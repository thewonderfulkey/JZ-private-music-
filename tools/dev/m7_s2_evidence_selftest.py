#!/usr/bin/env python3
"""M7-S2 `evidence_v3.device_heartbeat_entry` 自测（不碰设备/不联网/不写 evidence/v3-M7）。

用法（仓库根）：`py -3.14 tools/dev/m7_s2_evidence_selftest.py`

做法：
1. 在 `tempfile` 合成完整 `evidence/v3-M7/device/heartbeat/**` 夹具：
   - 轮次 manifest **直接由 `tools/dev/scenarios/mtc/M7_HB_*.json` 的判据步骤生成** ——
     evidence 里引用的每个 result id 都必须真实存在于场景里（场景↔证据 一一对应，缺 id 就红）；
   - 快照按 `device_heartbeat_evidence.py --snapshot-json` 的真实形状（settings/heartbeat/collections/
     playback_snapshot/legacy/audio_files/caches 等）；events 带 `started_at_epoch`（供 48h 旧爱池预检）；
   - 含 6 份诊断 OCR（`--diag-ocr-json` 形状）、h5/h6 手动报告、h5/h6 gap 报告 + 真 sha 录屏、
     `cleanup/clean-cache.json`、g24/g25 演练日志、≥120 张截图。
2. 断言：checks 全 true、optional_rounds 正确、issue 为空、时间链字段。
3. 坏例必红：缺 check / 缺快照 / verdict FAIL / 录屏坏 sha / pre 基线不干净 / 冷启动前提不满足 /
   h4b oldLove 数不对 / h4a 出现 oldLove / h1 模式未持久化 / h3 三入口缺一 / h5 gap 超 2s /
   h5 歌名命中不足 / h6 降级提示缺失 / h6 末尾回绕 / h6 有 list fallback / h8 回归缺项 /
   cleanup 未复原 / 事件未增长。
4. 通过 `evidence_v3.py --root <tmp> --device-slices heartbeat` 真跑 `main()`：
   - 合成 v3-M7 证据包生成 `manifest.json`，`device/heartbeat` ok=true 且 checks 全 true；
   - `criteria[2]` 仍是 `swift-test.txt`；g25 演练位存在且 ok；`g25` 缺日志 → 红占位（待生成）；
   - captured_at 改到 commit 之前 → `device/heartbeat` 被时间链判红；
   - `--device-slices recognize`（S1 切片）不追加 g25 / device/heartbeat（不污染 S1）。
5. 真实仓库：M6 `device/discover`、`device/discover-s2`、S1 `device/recognize` 仍 ok（不破坏既有 entry）；
   真实 `device/heartbeat` 尚未落盘则如实跳过。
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

SCENARIOS = ROOT / "tools" / "dev" / "scenarios" / "mtc"
EVIDENCE_REL = "evidence/v3-M7"
RECORDING_TYPES = {
    "tap_text", "tap_text_optional", "scroll_to", "expect_text", "expect_no_text",
    "expect_var", "remember_var", "tap_row", "tap_var", "tap_longest", "scan_rows",
    "scan_issues", "mark_region", "expect_new_rows", "expect_keyboard", "tap_key",
}
ROUND_SCENARIOS = {
    "h7_cold/prep": "M7_HB_H7A.json",
    "h7_cold": "M7_HB_H7.json",
    "prep/p1": "M7_HB_PREP1.json", "prep/p2": "M7_HB_PREP2.json",
    "prep/p3": "M7_HB_PREP3.json", "prep/p4": "M7_HB_PREP4.json",
    "prep/p5": "M7_HB_PREP5.json", "prep/p6": "M7_HB_PREP6.json",
    "h4/b": "M7_HB_H4B.json", "h4/a": "M7_HB_H4A.json",
    "h1": "M7_HB_H1.json", "h1/relaunch": "M7_HB_H1_RELAUNCH.json",
    "h2": "M7_HB_H2.json",
    "h3": "M7_HB_H3.json", "h3/restart": "M7_HB_H3_RESTART.json",
    "h3/restore": "M7_HB_H3_RESTORE.json", "h3/restart2": "M7_HB_H3_RESTART2.json",
    "h5/setup": "M7_HB_H5_SETUP.json", "h5/diag": "M7_HB_H5_DIAG.json",
    "h6/setup": "M7_HB_H6_SETUP.json", "h6/diag": "M7_HB_H6_DIAG.json",
    "h8": "M7_HB_H8.json", "cleanup": "M7_HB_CLEANUP.json",
}
# 固定时间戳：夹具 captured_at=GOOD_TS，合成 git commit=COMMIT_TS（分开两次 main() 验证时间链绿/红）
COMMIT_TS = "2026-12-17T00:00:00+00:00"
GOOD_TS = "2026-12-17T01:00:00+00:00"
BAD_TS = "2026-12-16T23:00:00+00:00"

LEGACY = {
    "downloads_present": True, "downloads_bytes": 1005858,
    "downloads_sha256": "cd4827913fb89abe110549964288a064d0ed0a2f4f39502963e0cd4d6337af5b",
    "legacy_record_count": 688,
    "file_counts": {"Download/Music": 689, "Download/Cover": 688, "Download/Lyrics": 671},
    "parse_error": None,
}
CLEAN_AUDIO = {
    "present": False, "unexpected": [], "unexpected_count": 0,
    "recording_only_in_known": [], "scan_errors": [],
    "extensions": [".pcm", ".wav", ".caf", ".m4a", ".mp3", ".flac", ".aac",
                   ".aif", ".aiff", ".opus", ".ogg", ".ape"],
    "known_audio": {
        "download_music": {"path": "/Documents/Download/Music", "present": True,
                           "readable": True, "count": 689, "audio_count": 689},
        "playback_cache_media": {"path": "/Library/Caches/Media", "present": True,
                                 "readable": True, "count": 0, "audio_count": 0,
                                 "extensions": {}},
    },
    "scanned_files": 10, "dirs_visited": 8,
}


def trk(track_id: str, title: str, artist: str) -> dict:
    return {"id": track_id, "title": title, "artists": [artist], "album": "专辑",
            "duration": 240.0, "coverURL": None, "platform": "qq"}


# 旧爱池（收藏 5 首 6 歌手里取 5；下载 3 首含 演员 → 并集 6 首 6 歌手）
T_TEN = trk("qq_f1", "十年", "陈奕迅")
T_JIANG = trk("qq_f2", "江南", "林俊杰")
T_GUANG = trk("qq_f3", "光年之外", "邓紫棋")
T_QING = trk("qq_f4", "晴天", "周杰伦")
T_NI = trk("qq_f5", "你比从前快乐", "程小实")
T_YAN = trk("qq_d3", "演员", "薛之谦")
FAV_ITEMS = [T_TEN, T_JIANG, T_GUANG, T_QING, T_NI]  # 新的在前（与 upsertFavorite 一致）
DL_ITEMS = [(T_QING, "completed"), (T_TEN, "completed"), (T_YAN, "completed")]
OLD_UNION_IDS = {"qq_f1", "qq_f2", "qq_f3", "qq_f4", "qq_f5", "qq_d3"}

# h7 冷启动
T_SEED = trk("kuwo_seed", "热歌", "榜单歌手")
T_HOT = [trk("kuwo_h1", "热歌一", "歌手甲"), trk("kuwo_h2", "热歌二", "歌手乙"),
         trk("kuwo_h3", "热歌三", "歌手丙"), trk("kuwo_h4", "热歌四", "歌手丁")]
T_H7P5 = trk("qq_h5", "新歌常听", "歌手戊")
# h4b（0.6）：新 新/旧/新/旧/旧/新
H4B_RUN = [trk("qq_n1", "新歌一", "歌手A"), T_TEN, trk("qq_n2", "新歌二", "歌手B"),
           T_JIANG, T_GUANG, trk("qq_n3", "新歌三", "歌手C")]
H4B_DIAG = [
    ("recall", "explore", "qq_n1"), ("oldLove", "download", "qq_f1"),
    ("recall", "seed", "qq_n2"), ("oldLove", "favorite", "qq_f2"),
    ("oldLove", "favorite", "qq_f3"), ("recall", "explore", "qq_n3"),
    # 6 次「下一首」期间 lookahead 补的 2 首未播预取（第 7 位 0.6 图案仍是 old 位；不参与前 6 首比例）
    ("oldLove", "favorite", "qq_f4"), ("recall", "artist", "qq_n10"),
]
T_N10 = trk("qq_n10", "新歌十", "歌手J")
# h4a（0）：6 首全 recall
H4A_RUN = [trk("qq_n4", "新歌四", "歌手D"), trk("qq_n5", "新歌五", "歌手E"),
           trk("qq_n6", "新歌六", "歌手F"), trk("qq_n7", "新歌七", "歌手G"),
           trk("qq_n8", "新歌八", "歌手H"), trk("qq_n9", "新歌九", "歌手I")]
H4A_DIAG = [("recall", reason, f"qq_n{index + 4}")
            for index, reason in enumerate(("artist", "explore", "seed", "artist", "explore", "search"))]
# 6 次「下一首」期间 lookahead 补的 2 首未播预取（slider 0：新位 → recall）
H4A_DIAG += [("recall", "explore", "qq_n10"), ("recall", "artist", "qq_n11")]
# h1：6 首（+1 首 upcoming）
H1_RUN = [trk("qq_m1", "新歌甲", "歌手甲"), trk("qq_m2", "新歌乙", "歌手乙"),
          trk("qq_m3", "新歌丙", "歌手丙"), trk("qq_m4", "新歌丁", "歌手丁"),
          trk("qq_m5", "新歌戊", "歌手戊"), trk("qq_m6", "新歌己", "歌手己")]
H1_UPCOMING = trk("qq_m7", "新歌庚", "歌手庚")
H1_DIAG = [("recall", reason, f"qq_m{index + 1}")
           for index, reason in enumerate(("artist", "seed", "explore", "artist", "seed", "explore", "artist"))]
# 6 次「下一首」期间 lookahead 再补 1 首（共 2 首未播预取：p7、p8）
H1_DIAG += [("recall", "artist", "qq_m8")]
# h2
T_H2_UP = trk("qq_s1", "新歌子", "歌手子")
# h3
T_P1 = trk("qq_p1", "新歌丑", "歌手丑")
T_P2 = trk("qq_p2", "新歌寅", "歌手寅")
T_P3 = trk("qq_p3", "新歌卯", "歌手卯")
T_P4 = trk("qq_p4", "新歌辰", "歌手辰")
# h5
H5_RUN = [trk(f"qq_a{i}", f"新歌A{i}", f"歌手A{i}") for i in range(1, 7)]
H5_UPCOMING = trk("qq_a7", "新歌A7", "歌手A7")
# h6
T_B1 = trk("qq_b1", "新歌B1", "歌手B1")
T_B2 = trk("qq_b2", "新歌B2", "歌手B2")
# h8
T_C1 = trk("qq_c1", "新歌C1", "歌手C1")
T_C2 = trk("qq_c2", "新歌C2", "歌手C2")
# prep 搜索
PREP_KEYWORDS = ["演员", "十年", "江南", "光年之外", "晴天", "你比从前快乐"]
PIANO = trk("qq_piano", "钢琴曲", "钢琴师")

ROUND_VARS = {
    "h7_cold/prep": {"seed": "热歌"},
    "h7_cold": {
        "h7up1": "热歌一",
        "t1": "热歌一", "a1": "歌手甲", "r1": "热歌榜第 1 名",
        "t2": "热歌二", "a2": "歌手乙", "r2": "热歌榜第 2 名",
        "t3": "热歌三", "a3": "歌手丙", "r3": "热歌榜第 3 名",
        "t4": "热歌四", "a4": "歌手丁", "r4": "热歌榜第 4 名",
        "t5": "新歌常听", "a5": "歌手戊", "r5": "因为你常听 歌手戊",
    },
    "prep/p1": {"r1": "你比从前快乐"}, "prep/p2": {"r1": "晴天"},
    "prep/p3": {"r1": "光年之外"}, "prep/p4": {"r1": "江南"},
    "prep/p5": {"r1": "十年"}, "prep/p6": {"r1": "演员"},
    "h4/b": {
        "qtitle": "钢琴曲",
        "t1": "新歌一", "a1": "歌手A", "r1": "为你探索",
        "t2": "十年", "a2": "陈奕迅", "r2": "你下载过 陈奕迅 的歌",
        "t3": "新歌二", "a3": "歌手B", "r3": "和《十年》同风格",
        "t4": "江南", "a4": "林俊杰", "r4": "你收藏过 林俊杰",
        "t5": "光年之外", "a5": "邓紫棋", "r5": "你收藏过 邓紫棋",
        "t6": "新歌三", "a6": "歌手C", "r6": "为你探索",
    },
    "h4/a": {
        "qtitle": "钢琴曲",
        "t1": "新歌四", "a1": "歌手D", "r1": "因为你常听 歌手D",
        "t2": "新歌五", "a2": "歌手E", "r2": "和《新歌四》同风格",
        "t3": "新歌六", "a3": "歌手F", "r3": "为你探索",
        "t4": "新歌七", "a4": "歌手G", "r4": "因为你常听 歌手G",
        "t5": "新歌八", "a5": "歌手H", "r5": "和《新歌七》同风格",
        "t6": "新歌九", "a6": "歌手I", "r6": "为你探索",
    },
    "h1": {
        "qtitle": "钢琴曲",
        "t1": "新歌甲", "a1": "歌手甲", "r1": "因为你常听 歌手甲",
        "t2": "新歌乙", "a2": "歌手乙", "r2": "和《新歌甲》同风格",
        "t3": "新歌丙", "a3": "歌手丙", "r3": "为你探索",
        "t4": "新歌丁", "a4": "歌手丁", "r4": "因为你常听 歌手丁",
        "t5": "新歌戊", "a5": "歌手戊", "r5": "和《新歌丁》同风格",
        "t6": "新歌己", "a6": "歌手己", "r6": "为你探索",
    },
    "h1/relaunch": {},
    "h2": {"fav0": "十年", "up1": "新歌子", "prevtitle": "你比从前快乐"},
    "h3": {"t0": "你比从前快乐", "t1": "新歌丑", "t2": "新歌寅",
           "u0": "新歌卯", "u1": "新歌辰"},
    "h3/restart": {}, "h3/restore": {}, "h3/restart2": {},
    "h5/setup": {"fav0": "十年", "up1": "新歌A1"},
    "h5/diag": {},
    "h6/setup": {"fav0": "十年", "up1": "新歌B1", "up2": "新歌B2"},
    "h6/diag": {},
    "h8": {"fav0": "十年"},
    "cleanup": {},
}


def good_ts(offset_seconds: int = 0) -> str:
    base = datetime.fromisoformat(GOOD_TS)
    return base.fromtimestamp(base.timestamp() + offset_seconds, tz=timezone.utc).isoformat(timespec="seconds")


def evt(track: dict, index: int, *, listened: float = 200.0, completed: bool = False) -> dict:
    epoch = 788918400.0 + index * 300.0  # 2026-01-01 起（仅用于 48h 预检；一定早于 captured_at）
    return {
        "index": 0, "track_id": track["id"], "title": track["title"],
        "artists": list(track["artists"]),
        "started_at": datetime.fromtimestamp(epoch, tz=timezone.utc).isoformat(timespec="seconds"),
        "started_at_epoch": epoch, "listened_seconds": listened, "completed": completed,
    }


def events_of(tracks: list[dict], base_index: int = 0, **kwargs) -> list[dict]:
    out = []
    for offset, track in enumerate(tracks):
        row = evt(track, base_index + offset, **kwargs)
        out.append(row)
    return out


def pb(*, mode: str, origin: str, index: int, items: list[dict],
       position: float = 0.0, duration: float = 240.0) -> dict:
    return {
        "present": True, "exists": True, "path": "Data/PlaybackSnapshot.json",
        "raw_bytes": 2048, "sha256": "pb-sha",
        "mode": mode, "origin": origin, "index": index, "item_count": len(items),
        "titles": [item["title"] for item in items],
        "item_ids": [item["id"] for item in items],
        "position": position, "duration": duration, "completed_naturally": False,
        "parse_error": None,
    }


def caches_of(*, discover_files=None, media: int = 0) -> dict:
    discover_files = list(discover_files or [])
    return {
        "discover": {"path": "/Library/Caches/Discover", "present": bool(discover_files),
                     "file_count": len(discover_files), "files": discover_files},
        "images": {"path": "/Library/Caches/Images", "present": False, "file_count": 0},
        "media": {"path": "/Library/Caches/Media", "present": media > 0, "file_count": media},
        "url_cache": {"path": "/Library/Caches/com.jz.musichelper", "present": False,
                      "db_files": [], "data_file_count": 0},
    }


def make_snap(*, captured_at: str, play_mode: str = "listLoop",
              old_share: float = 1.0 / 3.0, appearance: str = "system",
              recognize_seconds: int = 12,
              favorites: list[dict] | None = None,
              downloads: list[tuple[dict, str]] | None = None,
              search_keywords: list[str] | None = None,
              recent_items: list[dict] | None = None,
              events: list[dict] | None = None,
              disliked_songs: list[str] | None = None,
              disliked_artists: list[str] | None = None,
              playback: dict | None = None,
              caches: dict | None = None,
              imports_present: bool = False,
              recognize_count: int = 0,
              legacy: dict | None = None,
              audio_section: dict | None = None) -> dict:
    favorites = list(favorites or [])
    downloads = list(downloads or [])
    search_keywords = list(search_keywords or [])
    recent_items = list(recent_items or [])
    events = list(events or [])
    disliked_songs = list(disliked_songs or [])
    disliked_artists = list(disliked_artists or [])
    fav_items = [{"id": track["id"], "title": track["title"],
                  "artists": list(track["artists"]), "album": track["album"],
                  "duration": track["duration"], "platform": track["platform"],
                  "added_at": "2026-12-17T00:30:00+00:00"} for track in favorites]
    download_items = [{"id": track["id"], "title": track["title"],
                       "artists": list(track["artists"]), "album": track["album"],
                       "duration": track["duration"], "platform": track["platform"],
                       "status": status, "file_missing": False,
                       "file_name": f"{track['title']}.m4a", "local_path": None,
                       "created_at": "2026-12-17T00:40:00+00:00",
                       "finished_at": "2026-12-17T00:41:00+00:00"}
                      for track, status in downloads]
    completed_downloads = [item for item in download_items if item["status"] == "completed"]
    # 真实设备上 v3 下载与旧版 688 首共用 Download/Music 目录：该计数 = 基线 + 当前 v3 已完成下载数
    # （evidence_v3 的 legacy_key 不含 Music 计数，由 legacy_music_ok 按此式校验）。
    legacy_block = dict(LEGACY if legacy is None else legacy)
    if legacy is None:
        legacy_counts = dict(legacy_block.get("file_counts") or {})
        legacy_counts["Download/Music"] = (int(legacy_counts.get("Download/Music") or 0)
                                          + len(completed_downloads))
        legacy_block["file_counts"] = legacy_counts
    return {
        "captured_at": captured_at,
        "tool": "device_heartbeat_evidence.py",
        "bundle": "com.jz.musichelper",
        "host_today": "2026-12-17",
        "settings": {
            "present": True, "exists": True, "path": "Data/Settings.json",
            "raw_bytes": 900, "raw_sha256": "settings-sha",
            "values": {"playMode": play_mode, "heartbeatOldShare": old_share,
                       "recognizeSeconds": recognize_seconds, "appearance": appearance},
            "play_mode": play_mode, "heartbeat_old_share": old_share,
            "recognize_seconds": recognize_seconds, "appearance": appearance,
            "parse_error": None,
        },
        "heartbeat": {
            "present": bool(events or disliked_songs or disliked_artists),
            "exists": bool(events or disliked_songs or disliked_artists),
            "path": "Data/HeartbeatState.json",
            "raw_bytes": 1024 if (events or disliked_songs) else None,
            "sha256": "hb-sha" if (events or disliked_songs) else None,
            "events_count": len(events), "events": events,
            "events_completed_count": sum(1 for event in events if event.get("completed")),
            "events_incomplete_count": sum(1 for event in events if not event.get("completed")),
            "disliked_songs": disliked_songs, "disliked_songs_count": len(disliked_songs),
            "disliked_artists": disliked_artists,
            "disliked_artists_count": len(disliked_artists),
            "parse_error": None,
        },
        "favorites": {
            "present": bool(favorites), "exists": bool(favorites), "path": "Data/Favorites.json",
            "raw_bytes": 300 if favorites else None, "sha256": "fav-sha" if favorites else None,
            "count": len(favorites), "titles": [track["title"] for track in favorites],
            "items": fav_items, "parse_error": None,
        },
        "downloads": {
            "present": bool(download_items), "exists": bool(download_items),
            "path": "Data/Downloads.json",
            "raw_bytes": 500 if download_items else None,
            "sha256": "dl-sha" if download_items else None,
            "count": len(download_items), "completed_count": len(completed_downloads),
            "titles": [item["title"] for item in download_items],
            "completed_titles": [item["title"] for item in completed_downloads],
            "items": download_items, "parse_error": None,
        },
        "search_history": {
            "present": bool(search_keywords), "exists": bool(search_keywords),
            "path": "Data/SearchHistory.json",
            "raw_bytes": 200 if search_keywords else None,
            "sha256": "search-sha" if search_keywords else None,
            "count": len(search_keywords), "keywords": search_keywords,
            "items": [{"keyword": keyword, "recorded_at": "2026-12-17T00:35:00+00:00"}
                      for keyword in search_keywords],
            "parse_error": None,
        },
        "recent_plays": {
            "present": bool(recent_items), "exists": bool(recent_items),
            "path": "Data/RecentPlays.json",
            "raw_bytes": 400 if recent_items else None,
            "sha256": "recent-sha" if recent_items else None,
            "count": len(recent_items), "titles": [item["title"] for item in recent_items],
            "items": [{"id": item["id"], "title": item["title"],
                       "artists": list(item["artists"]), "album": item["album"],
                       "duration": item["duration"], "platform": item["platform"]}
                      for item in recent_items],
            "parse_error": None,
        },
        "recognize_history": {
            "present": recognize_count > 0, "exists": recognize_count > 0,
            "path": "Data/RecognizeHistory.json", "raw_bytes": None, "sha256": None,
            "count": recognize_count,
            "titles": ["晴天"] if recognize_count else [], "parse_error": None,
        },
        "imports": {
            "present": imports_present, "exists": imports_present,
            "path": "Data/ImportedPlaylists.json", "raw_bytes": None, "sha256": None,
            "count": 1 if imports_present else 0, "playlists": [], "song_count": 1 if imports_present else 0,
            "parse_error": None,
        },
        "playback_snapshot": playback if playback is not None else {
            "present": False, "exists": False, "path": "Data/PlaybackSnapshot.json",
            "raw_bytes": None, "sha256": None, "mode": None, "origin": None, "index": None,
            "item_count": None, "titles": [], "item_ids": [], "position": None,
            "duration": None, "completed_naturally": None, "parse_error": None,
        },
        "legacy": legacy_block,
        "audio_files": audio_section if audio_section is not None else dict(CLEAN_AUDIO),
        "caches": caches if caches is not None else caches_of(),
    }


def diag_payload(captured_at: str, chrono: list[tuple[str, str, str]], *,
                 coldstart: tuple[int, int] = (0, 0), fallbacks: dict | None = None,
                 picks_extra: int = 0) -> dict:
    """按 `--diag-ocr-json` 形状造诊断；`picks` 为「新→旧」（诊断页新的在上）。"""
    fallbacks = {"list": 0, "end": 0, "replay": 0, "none": 0, **(fallbacks or {})}
    picks_new_first = []
    for channel, reason, track in reversed(chrono):
        picks_new_first.append({"time": "23:10:00", "channel": channel, "reason": reason,
                                "score": 80.0, "track": track})
    counts: dict[str, int] = {}
    reasons: dict[str, int] = {}
    for pick in picks_new_first:
        counts[pick["channel"]] = counts.get(pick["channel"], 0) + 1
        reasons[pick["reason"]] = reasons.get(pick["reason"], 0) + 1
    return {
        "kind": "diag-ocr", "captured_at": captured_at, "entries": 40,
        "picks": picks_new_first, "picks_total": len(picks_new_first),
        "picks_order": "observed（真实使用：诊断页新的在上 → 截图从上到下 = 新→旧）",
        "pick_counts": counts, "reason_counts": reasons,
        "fallbacks": fallbacks, "fallback_total": sum(fallbacks.values()),
        "coldstart": {"on": coldstart[0], "off": coldstart[1]},
        "mode": {"on": 1, "off": 0}, "plan": {"start": 6, "done": 6, "empty": 0},
        "prefetch": {"ok": 6, "failed": 0}, "dislike": 0,
        "restore": {"events": 0, "counts": [], "count_total": 0},
        "entry_samples": [], "shots": ["diag-1.png"],
    }


def results_from_scenario(scenario_name: str, overrides: dict | None = None) -> list[dict]:
    """把场景 JSON 的判据步骤转成 mtc_runner 同结构 results（id 一一对应）。"""
    overrides = overrides or {}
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
            var = step["var"]
            value = overrides.get(var, "示例歌")
            detail = f"{var} = {value}"
        elif kind == "expect_var":
            detail = f"期望「{step['var']}」→ 比「示例」，命中"
        elif kind == "expect_text":
            detail = f"屏幕上有「{step['text']}」"
        elif kind == "expect_no_text":
            detail = f"屏幕上没有「{step['text']}」"
        elif kind == "tap_text":
            detail = f"OCR「{step['text']}」@(0.500,0.500)"
        elif kind == "tap_row":
            detail = f"第 {int(step.get('index', 0)) + 1} 行「{overrides.get(step.get('var', 'row'), '示例歌')}」@(0.500,0.500)"
        elif kind == "scroll_to":
            detail = f"第 0 屏找到「{step['text']}」@y=0.50"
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
    return {"case": "M7-HB", "captured_at": captured_at, "device": "phone",
            "verdict": "PASS", "results": rows, "files": []}


def manual_report(captured_at: str, video: str, video_bytes: int, duration: float,
                  expect: dict[str, list[str]], forbid: dict[str, list[str]],
                  ok: bool = True) -> dict:
    return {
        "ok": ok, "captured_at": captured_at, "video": video, "video_bytes": video_bytes,
        "duration_sec": duration, "fps": 30.0, "frames": 40, "step_sec": 1.5,
        "expect": expect, "expect_ok": all(bool(v) for v in expect.values()),
        "forbid": forbid, "forbid_ok": all(not v for v in forbid.values()),
        "vanish": {}, "vanish_ok": True, "keep_after": {}, "keep_after_ok": True,
        "ocr": [], "elapsed_sec": 3.0,
    }


def gap_payload(captured_at: str, video: str, video_sha: str, video_bytes: int,
                *, gaps: list[float], segments: int, audible_total: float,
                duration: float, ok: bool = True) -> dict:
    rows = []
    cursor = 10.0
    for duration_gap in gaps:
        rows.append({"start": round(cursor, 2), "end": round(cursor + duration_gap, 2),
                     "duration": round(duration_gap, 2)})
        cursor += duration_gap + 60.0
    return {
        "kind": "gap-report", "captured_at": captured_at, "tool": "device_heartbeat_evidence.py",
        "video": video, "video_sha256": video_sha, "video_bytes": video_bytes,
        "ok": ok, "audible_segments": segments, "gaps": rows, "gaps_count": len(rows),
        "max_gap_seconds": max(gaps) if gaps else None,
        "audible_total_seconds": audible_total, "duration_seconds": duration,
        "audible_dbfs": -55.0, "min_gap_seconds": 0.4, "hop_seconds": 0.1,
        "segments": [],
    }


def write_logs(ev_root: Path, *, g25: bool = True) -> None:
    write_text(ev_root / "local-verify.txt",
               "✔ 1/2 gates 全绿\n✔ 2/2 判据全过\n")
    write_text(ev_root / "gates.txt",
               "全绿：21 道闸 + 21 场考试\npbxproj 检查通过：110 个对象，3 个 target\n")
    write_text(ev_root / "swift-test.txt",
               "Executed 960 tests, with 0 failures\nTest Suite 'All tests' passed\n")
    sim = ev_root / "simulator" / "build"
    write_text(sim / "a1-drill-result.log",
               "✔ A 跨包\n✔ B 同包\n✔ C 同包\n✔ D 系统框架\nA-1 演练通过\n")
    write_text(sim / "v3-uitest.log",
               "Executed 94 tests, with 0 failures\nTEST SUCCEEDED\n")
    write_text(ev_root / "g24-recognize-drill.log",
               "HEAD=efc6607c\n  ✔ M1 预期红\n  ✔ M2 预期红\n  ✔ M3 预期红\n  ✔ M4 预期红\n"
               "✅ G24 变异演练通过（M1,M2,M3,M4 预期红）\n")
    if g25:
        write_text(ev_root / "g25-heartbeat-drill.log",
                   "HEAD=deadbeef\n  ✔ M1 预期红\n  ✔ M2 预期红\n  ✔ M3 预期红\n  ✔ M4 预期红\n"
                   "✅ G25 变异演练通过（M1,M2,M3,M4 预期红）\n")


def png_shots(root: Path, round_name: str, count: int = 6) -> None:
    directory = root / EVIDENCE_REL / "device" / "heartbeat" / round_name
    directory.mkdir(parents=True, exist_ok=True)
    for index in range(count):
        (directory / f"m7-{round_name.replace('/', '-')}-shot-{index:02d}.png").write_bytes(
            b"\x89PNG\r\n\x1a\n" + bytes([index % 251]))


def build_fixture(root: Path, *, captured: str = GOOD_TS, g25: bool = True) -> Path:
    """合成完整 evidence/v3-M7/device/heartbeat/** 夹具；返回 evidence 根。"""
    ev_root = root / EVIDENCE_REL
    base = ev_root / "device" / "heartbeat"
    cap = captured

    # ── 事件链（时间顺序；started_at_epoch 仅用于 48h 旧爱池预检，全部早于 captured_at） ──
    h7_events = events_of([T_SEED, *T_HOT], 0, completed=False)
    prep_events = h7_events + events_of([T_H7P5], 10, completed=True)
    h4b_events = prep_events + events_of([PIANO, *H4B_RUN[:5]], 20, completed=False)
    h4a_events = h4b_events + events_of([PIANO, *H4A_RUN[:5]], 40, completed=False)
    h1_events = h4a_events + events_of([PIANO, *H1_RUN[:5]], 60, completed=False)
    h2_events = h1_events + events_of([T_TEN, T_H2_UP], 80, completed=False)
    h3_events = h2_events + events_of([T_NI, T_P1], 90, completed=False)
    h5_events = h3_events + events_of([T_TEN, *H5_RUN[:5]], 100, completed=True)
    # h6：next1 关十年、next2 关 B1（user next → completed=False）；B2 自然播完 → completed=True
    h6_events = h5_events + events_of([T_TEN, T_B1], 120, completed=False) \
        + events_of([T_B2], 125, completed=True)
    h8_events = list(h6_events)

    # ── 快照 ──────────────────────────────────────────────────────────────────────
    pre_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=1.0 / 3.0,
                         favorites=[T_NI], downloads=[], search_keywords=[],
                         recent_items=[], events=[], caches=caches_of(),
                         playback=pb(mode="repeatAll", origin="favorites", index=0, items=[T_NI],
                                     position=88.0, duration=184.9))
    h7_before_snap = make_snap(captured_at=cap, favorites=[], downloads=[], search_keywords=[],
                               recent_items=[T_SEED], events=[],
                               caches=caches_of(discover_files=["section-kuwoHot.json",
                                                                "section-neteaseHot.json"]),
                               playback=pb(mode="repeatAll", origin="chart", index=0, items=[T_SEED]))
    h7_after_snap = make_snap(captured_at=cap, play_mode="singleLoop", favorites=[], downloads=[],
                              search_keywords=[], recent_items=[T_H7P5, *reversed(T_HOT), T_SEED],
                              events=h7_events,
                              playback=pb(mode="repeatOne", origin="chart", index=104, items=[T_SEED]))
    prep_snap = make_snap(captured_at=cap, play_mode="singleLoop",
                          favorites=FAV_ITEMS, downloads=DL_ITEMS,
                          search_keywords=PREP_KEYWORDS,
                          recent_items=[T_H7P5, *reversed(T_HOT), T_SEED],
                          events=prep_events,
                          playback=pb(mode="repeatOne", origin="chart", index=104, items=[T_SEED]))
    h4b_recent = [*reversed(H4B_RUN), T_H7P5, *reversed(T_HOT), T_SEED]
    h4b_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.6,
                         favorites=FAV_ITEMS, downloads=DL_ITEMS,
                         search_keywords=PREP_KEYWORDS, recent_items=h4b_recent,
                         events=h4b_events,
                         playback=pb(mode="repeatAll", origin="search", index=25,
                                     items=[PIANO, *H4B_RUN]))
    h4a_recent = [*reversed(H4A_RUN), *h4b_recent]
    h4a_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.0,
                         favorites=FAV_ITEMS, downloads=DL_ITEMS,
                         search_keywords=PREP_KEYWORDS, recent_items=h4a_recent,
                         events=h4a_events,
                         playback=pb(mode="repeatAll", origin="search", index=25,
                                     items=[PIANO, *H4A_RUN]))
    h1_recent = [*reversed(H1_RUN), *h4a_recent]
    h1_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h1_recent,
                        events=h1_events,
                        playback=pb(mode="heartbeat", origin="search", index=25,
                                    items=[PIANO, *H1_RUN], position=30.0, duration=240.0))
    h1r_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.0,
                         favorites=FAV_ITEMS, downloads=DL_ITEMS,
                         search_keywords=PREP_KEYWORDS, recent_items=h1_recent,
                         events=h1_events,
                         playback=pb(mode="repeatAll", origin="search", index=25,
                                     items=[PIANO, *H1_RUN], position=30.0, duration=240.0))
    h2_recent = [T_NI, T_H2_UP, T_TEN, *h1_recent]
    fav_queue = [T_TEN, T_JIANG, T_GUANG, T_QING, T_NI]
    h2_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h2_recent,
                        events=h2_events,
                        playback=pb(mode="repeatAll", origin="favorites", index=4,
                                    items=[*fav_queue, T_H2_UP], position=30.0, duration=240.0))
    h3_recent = [T_P2, T_P1, T_NI, T_H2_UP, T_TEN, *h1_recent]
    h3_disliked = [T_NI["id"], T_P1["id"], T_P3["id"]]
    h3_artists = ["程小实", "歌手丑", "歌手卯"]
    h3_queue = [*fav_queue, T_H2_UP, T_P1, T_P2]
    h3_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h3_recent,
                        events=h3_events, disliked_songs=h3_disliked,
                        disliked_artists=h3_artists,
                        playback=pb(mode="heartbeat", origin="favorites", index=6,
                                    items=h3_queue, position=40.0, duration=240.0))
    h3r_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                         favorites=FAV_ITEMS, downloads=DL_ITEMS,
                         search_keywords=PREP_KEYWORDS, recent_items=h3_recent,
                         events=h3_events, disliked_songs=h3_disliked,
                         disliked_artists=h3_artists)
    h3restore_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                               favorites=FAV_ITEMS, downloads=DL_ITEMS,
                               search_keywords=PREP_KEYWORDS, recent_items=h3_recent,
                               events=h3_events, disliked_songs=[], disliked_artists=[])
    h3r2_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                          favorites=FAV_ITEMS, downloads=DL_ITEMS,
                          search_keywords=PREP_KEYWORDS, recent_items=h3_recent,
                          events=h3_events, disliked_songs=[], disliked_artists=[])
    h5_setup_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                              favorites=FAV_ITEMS, downloads=DL_ITEMS,
                              search_keywords=PREP_KEYWORDS,
                              recent_items=[T_TEN, *[item for item in h3_recent if item["id"] != T_TEN["id"]]],
                              events=h3_events,
                              playback=pb(mode="heartbeat", origin="favorites", index=0,
                                          items=fav_queue, position=5.0, duration=240.0),
                              caches=caches_of(media=2))
    h5_recent = [*reversed(H5_RUN), T_TEN, *[item for item in h3_recent if item["id"] != T_TEN["id"]]]
    h5_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h5_recent,
                        events=h5_events,
                        playback=pb(mode="heartbeat", origin="favorites", index=10,
                                    items=[*fav_queue, *H5_RUN], position=120.0, duration=240.0),
                        caches=caches_of(media=3))
    h6_before_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                               favorites=FAV_ITEMS, downloads=DL_ITEMS,
                               search_keywords=PREP_KEYWORDS,
                               recent_items=[T_TEN, *[item for item in h5_recent if item["id"] != T_TEN["id"]]],
                               events=h5_events,
                               playback=pb(mode="heartbeat", origin="favorites", index=0,
                                           items=fav_queue, position=8.0, duration=240.0),
                               caches=caches_of(media=3))
    h6_recent = [T_B2, T_B1, T_TEN,
                 *[item for item in h5_recent if item["id"] != T_TEN["id"]]]
    h6_snap = make_snap(captured_at=cap, play_mode="heartbeat", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h6_recent,
                        events=h6_events,
                        playback=pb(mode="heartbeat", origin="favorites", index=6,
                                    items=[*fav_queue, T_B1, T_B2], position=250.0, duration=250.0),
                        caches=caches_of(media=3))
    h8_recent = [T_TEN, *[item for item in h6_recent if item["id"] != T_TEN["id"]]]
    h8_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.0,
                        favorites=FAV_ITEMS, downloads=DL_ITEMS,
                        search_keywords=PREP_KEYWORDS, recent_items=h8_recent,
                        events=h8_events,
                        playback=pb(mode="repeatAll", origin="favorites", index=0,
                                    items=fav_queue, position=30.0, duration=240.0),
                        caches=caches_of(discover_files=["section-kuwoHot.json"], media=3))
    post_snap = make_snap(captured_at=cap, play_mode="listLoop", old_share=0.35,
                          favorites=[T_NI], downloads=[], search_keywords=[],
                          recent_items=[], events=h8_events, caches=caches_of())

    snapshots = {
        "pre/snapshot.json": pre_snap,
        "h7_cold/before.json": h7_before_snap,
        "h7_cold/snapshot.json": h7_after_snap,
        "prep/snapshot.json": prep_snap,
        "h4/b/snapshot.json": h4b_snap,
        "h4/a/snapshot.json": h4a_snap,
        "h1/snapshot.json": h1_snap,
        "h1/relaunch/snapshot.json": h1r_snap,
        "h2/snapshot.json": h2_snap,
        "h3/snapshot.json": h3_snap,
        "h3/restart/snapshot.json": h3r_snap,
        "h3/restore/snapshot.json": h3restore_snap,
        "h3/restart2/snapshot.json": h3r2_snap,
        "h5/setup/snapshot.json": h5_setup_snap,
        "h5/snapshot.json": h5_snap,
        "h6/before.json": h6_before_snap,
        "h6/snapshot.json": h6_snap,
        "h8/snapshot.json": h8_snap,
        "post/snapshot.json": post_snap,
    }
    for rel, payload in snapshots.items():
        write_json(root, f"{EVIDENCE_REL}/device/heartbeat/{rel}", payload)

    # ── 轮次 manifest（判据 id 直接来自场景 JSON；全部 PASS） ─────────────────────────────
    for round_name, scenario in ROUND_SCENARIOS.items():
        rows = results_from_scenario(scenario, ROUND_VARS.get(round_name))
        write_json(root, f"{EVIDENCE_REL}/device/heartbeat/{round_name}/manifest.json",
                   make_manifest(rows, cap))

    # ── 诊断 OCR（6 份；h4b/h4a/h1/h5/h6/h7） ─────────────────────────────────────────
    diags = {
        "h7_cold/diag-ocr.json": diag_payload(
            cap,
            [("hot", "hot", "kuwo_h1"), ("hot", "hot", "kuwo_h2"), ("hot", "hot", "kuwo_h3"),
             ("hot", "hot", "kuwo_h4"), ("recall", "artist", "qq_h5")],
            coldstart=(4, 1)),
        "h4/b/diag-ocr.json": diag_payload(cap, H4B_DIAG, coldstart=(0, 6)),
        "h4/a/diag-ocr.json": diag_payload(cap, H4A_DIAG, coldstart=(0, 6)),
        "h1/diag-ocr.json": diag_payload(cap, H1_DIAG, coldstart=(0, 8)),
        "h5/diag-ocr.json": diag_payload(
            cap,
            [("recall", "artist", f"qq_a{i}") for i in range(1, 8)],
            coldstart=(0, 7)),
        "h6/diag-ocr.json": diag_payload(
            cap,
            [("recall", "artist", "qq_b1"), ("recall", "explore", "qq_b2")],
            coldstart=(0, 2), fallbacks={"end": 1}),
    }
    for rel, payload in diags.items():
        write_json(root, f"{EVIDENCE_REL}/device/heartbeat/{rel}", payload)

    # ── 手动录屏 + 手动报告 + gap 报告（真 sha） ───────────────────────────────────────
    manual_dir = base / "manual"
    manual_dir.mkdir(parents=True, exist_ok=True)
    h5_video = manual_dir / "H5.mov"
    h6_video = manual_dir / "H6.mov"
    h5_video.write_bytes(b"H5-MOV" + b"0" * 1_100_000)
    h6_video.write_bytes(b"H6-MOV" + b"1" * 1_100_000)
    h5_sha = hashlib.sha256(h5_video.read_bytes()).hexdigest()
    h6_sha = hashlib.sha256(h6_video.read_bytes()).hexdigest()
    h5_titles = [f"新歌A{i}" for i in range(1, 7)]
    write_json(root, f"{EVIDENCE_REL}/device/heartbeat/h5/manual-report.json",
               manual_report(cap, "manual/H5.mov", h5_video.stat().st_size, 1500.0,
                             expect={title: ["f0001.png", "f0002.png"] for title in h5_titles},
                             forbid={}))
    write_json(root, f"{EVIDENCE_REL}/device/heartbeat/h6/manual-report.json",
               manual_report(cap, "manual/H6.mov", h6_video.stat().st_size, 60.0,
                             expect={"暂时没有新歌了": ["f0001.png"], "已停在最后一首": ["f0001.png"],
                                     "心动模式": ["f0001.png"]},
                             forbid={"暂无新歌": [], "暂时选不出下一首": [], "先按列表继续": []}))
    write_json(root, f"{EVIDENCE_REL}/device/heartbeat/h5/gap-report.json",
               gap_payload(cap, "manual/H5.mov", h5_sha, h5_video.stat().st_size,
                           gaps=[0.8, 1.1, 0.9, 1.4, 0.7, 1.2], segments=7,
                           audible_total=1400.0, duration=1500.0))
    write_json(root, f"{EVIDENCE_REL}/device/heartbeat/h6/gap-report.json",
               gap_payload(cap, "manual/H6.mov", h6_sha, h6_video.stat().st_size,
                           gaps=[3.2, 4.0], segments=3,
                           audible_total=40.0, duration=60.0))

    # ── cleanup 报告 + 截图（含手动 frames） ────────────────────────────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/heartbeat/cleanup/clean-cache.json",
               {"captured_at": cap, "removed": ["/Library/Caches/Discover/section-kuwoHot.json",
                                                "/Library/Caches/Images/a.jpg"],
                "ok": True})
    for round_name in ROUND_SCENARIOS:
        png_shots(root, round_name, 6)
    frames = base / "manual" / "frames"
    frames.mkdir(parents=True, exist_ok=True)
    for index in range(3):
        (frames / f"f{index:04d}.png").write_bytes(b"\x89PNG\r\n\x1a\n" + bytes([index]))
    return ev_root


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def mutate_json(path: Path, fn) -> None:
    payload = load(path)
    fn(payload)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def base_rel(round_name: str, filename: str) -> str:
    return f"{EVIDENCE_REL}/device/heartbeat/{round_name}/{filename}"


def run_entry(tmp: Path) -> dict:
    return ev.device_heartbeat_entry(tmp, tmp / EVIDENCE_REL)


def git_commit(root: Path) -> None:
    env = dict(os.environ)
    env.update({
        "GIT_AUTHOR_NAME": "selftest", "GIT_AUTHOR_EMAIL": "selftest@example.invalid",
        "GIT_COMMITTER_NAME": "selftest", "GIT_COMMITTER_EMAIL": "selftest@example.invalid",
        "GIT_AUTHOR_DATE": COMMIT_TS, "GIT_COMMITTER_DATE": COMMIT_TS,
    })
    subprocess.run(["git", "-C", str(root), "init", "-q"], check=True, env=env)
    (root / "README.md").write_text("m7 s2 selftest\n", encoding="utf-8")
    subprocess.run(["git", "-C", str(root), "add", "README.md"], check=True, env=env)
    subprocess.run(["git", "-C", str(root), "commit", "-q", "-m", "selftest code"], check=True, env=env)


def run_main(root: Path, slices: str = "heartbeat") -> tuple[int, dict, str]:
    proc = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "dev" / "evidence_v3.py"),
         "--round", "v3-M7", "--root", str(root), "--device-slices", slices],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180)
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

    print("M7-S2 evidence selftest：合成夹具")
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
              result["optional_rounds"] == {"ran": [], "skipped": ["probe"]},
              str(result["optional_rounds"]))
        check("synthetic-required-checks", all(
            name in result["checks"] for name in (
                "pre_baseline", "pre_no_audio_files", "h7_cold_precondition", "h7_hot_cache_ready",
                "h7_hot_first", "h7_takeover", "h7_no_fallback", "h7_tracks_unique_diverse",
                "prep_runs", "prep_data_ready", "prep_search_dated", "prep_old_pool",
                "h4b_slider_right", "h4b_old_love_three", "h4b_six_unique_diverse", "h4b_no_fallback",
                "h4a_slider_left", "h4a_no_old_love", "h4a_six_unique_diverse", "h4a_modes",
                "h1_mode_and_reason", "h1_six_unique_diverse", "h1_mode_persisted",
                "h2_queue_view", "h2_previous", "h2_append_only", "h2_data_sane",
                "h3_strip_dislike", "h3_more_menu_dislike", "h3_upcoming_dislike",
                "h3_disliked_songs_match", "h3_artists_penalized", "h3_state_deltas",
                "h3_settings_count", "h3_restart_keeps", "h3_restore_clears",
                "h3_restart_after_restore",
                "h5_events_and_append", "h5_data_sane",
                "h6_prefetch_ready", "h6_manual_fallback_notice", "h6_offline_prefetch_played",
                "h6_tail_no_wrap", "h6_diag_fallback", "h6_gap_audible", "h6_data_sane",
                "h8_regression", "h8_data_sane", "cleanup_actions", "cleanup_post_restored",
                "manual_videos_present", "manual_video_integrity", "heartbeat_shots_present")))
        check("synthetic-counts", len(result["checks"]) == 53,
              f"checks={len(result['checks'])}")
        check("synthetic-time-chain",
              result["first_captured_at"] is not None and result["last_captured_at"] is not None
              and result["first_captured_at"] <= result["last_captured_at"]
              and result["log_mtime"] == result["first_captured_at"])
        check("synthetic-run-counts",
              result["runs"]["h1"]["passed"] == 34 and result["runs"]["h4/b"]["passed"] == 41
              and result["runs"]["h3"]["passed"] == 27 and result["runs"]["cleanup"]["passed"] == 36,
              f"h1={result['runs']['h1']['passed']} h4/b={result['runs']['h4/b']['passed']} "
              f"h3={result['runs']['h3']['passed']} cleanup={result['runs']['cleanup']['passed']}")
        check("synthetic-h4b-evidence",
              (result.get("h4b") or {}).get("pick_counts") == {"oldLove": 4, "recall": 4}
              and (result.get("h4b") or {}).get("played_channels")
              == ["recall", "oldLove", "recall", "oldLove", "oldLove", "recall"]
              and (result.get("h4b") or {}).get("played_count") == 6
              and (result.get("h4b") or {}).get("upcoming_planned") == 2
              and (result.get("h4a") or {}).get("pick_counts") == {"recall": 8}
              and (result.get("h4a") or {}).get("played_count") == 6
              and (result.get("h1") or {}).get("played_count") == 6
              and (result.get("h1") or {}).get("upcoming_planned") == 2,
              f"h4b={((result.get('h4b') or {}).get('pick_counts'))} "
              f"h4a={((result.get('h4a') or {}).get('pick_counts'))}")
        check("synthetic-h5-state-facts",
              (result.get("h5") or {}).get("events_delta") == 6
              and (result.get("h5") or {}).get("new_event_ids_distinct") is True
              and (result.get("h5") or {}).get("recent_covers_new_events") is True
              and (result.get("h5") or {}).get("gap_unverified") is True
              and bool(result.get("unverified")),
              f"h5={result.get('h5')} unverified={result.get('unverified')}")
        check("synthetic-h6-tail-facts",
              (result.get("h6") or {}).get("playback", {}).get("index") == 6
              and (result.get("h6") or {}).get("playback", {}).get("item_count") == 7
              and (result.get("h6") or {}).get("diag", {}).get("fallbacks", {}).get("end") == 1,
              f"h6={((result.get('h6') or {}).get('playback'))}")
        check("synthetic-prep-old-pool",
              len((result.get("prep") or {}).get("eligible_old_candidates") or []) == 6
              and len((result.get("prep") or {}).get("eligible_old_artists") or []) == 6,
              f"old={(result.get('prep') or {}).get('eligible_old_candidates')}")

    print("M7-S2 evidence selftest：坏例必红")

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
             lambda b: (b / base_rel("h2", "manifest.json")).unlink(),
             issue_part="h2", expect_check="h2_queue_view")
    bad_case("bad-verdict-fail",
             lambda b: mutate_json(b / base_rel("h1", "manifest.json"),
                                   lambda m: m.update({"verdict": "FAIL"})),
             issue_part="h1 轮 verdict != PASS")
    bad_case("bad-result-false",
             lambda b: mutate_json(b / base_rel("h1", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "h1-mode-heartbeat"]),
             expect_check="h1_mode_and_reason")
    # `picks` 为「新→旧」8 条：index 3 = 第 5 首（oldLove，已播）→ 改 recall 后前 6 首 oldLove 只剩 2
    bad_case("bad-h4b-old-love-missing",
             lambda b: mutate_json(b / base_rel("h4/b", "diag-ocr.json"),
                                   lambda d: d["picks"].__setitem__(3, {**d["picks"][3], "channel": "recall"})),
             expect_check="h4b_old_love_three")
    bad_case("bad-h4b-first-old",
             lambda b: mutate_json(b / base_rel("h4/b", "diag-ocr.json"),
                                   lambda d: d["picks"][-1].update({"channel": "oldLove"})),
             expect_check="h4b_old_love_three")
    # `picks` 新→旧 8 条：index -1 = 第 1 首（已播）→ 改 oldLove → 前 6 首 oldLove=1
    bad_case("bad-h4a-has-old-love",
             lambda b: mutate_json(b / base_rel("h4/a", "diag-ocr.json"),
                                   lambda d: d["picks"][-1].update({"channel": "oldLove"})),
             expect_check="h4a_no_old_love")
    bad_case("bad-h4b-slider-not-06",
             lambda b: mutate_json(b / base_rel("h4/b", "snapshot.json"),
                                   lambda s: s["settings"]["values"].update({"heartbeatOldShare": 0.55})),
             expect_check="h4b_slider_right")
    bad_case("bad-h4b-duplicate-track",
             lambda b: mutate_json(b / base_rel("h4/b", "snapshot.json"),
                                   lambda s: s["recent_plays"]["items"][0].update(
                                       {"id": "qq_n2", "title": "新歌二", "artists": ["歌手B"]})),
             expect_check="h4b_six_unique_diverse")
    bad_case("bad-pre-favorites-dirty",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["favorites"].update({"count": 2, "titles": ["你比从前快乐", "晴天"]})),
             expect_check="pre_baseline")
    bad_case("bad-pre-legacy-sha-format",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s["legacy"].update({"downloads_sha256": "not-a-sha"})),
             expect_check="pre_baseline")
    bad_case("bad-h7-cold-with-favorite",
             lambda b: mutate_json(b / base_rel("h7_cold", "before.json"),
                                   lambda s: s["favorites"].update({"count": 1, "titles": ["你比从前快乐"]})),
             expect_check="h7_cold_precondition")
    bad_case("bad-h7-no-hot-reason",
             lambda b: mutate_json(b / base_rel("h7_cold", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "h7-pick1-hot"]),
             expect_check="h7_hot_first")
    bad_case("bad-h7-never-takeover",
             lambda b: mutate_json(b / base_rel("h7_cold", "diag-ocr.json"),
                                   lambda d: d.update({"coldstart": {"on": 5, "off": 0},
                                                       "picks": [{**p, "channel": "hot", "reason": "hot"}
                                                                 for p in d["picks"]]})),
             expect_check="h7_takeover")
    bad_case("bad-prep-not-dated",
             lambda b: mutate_json(b / base_rel("prep", "snapshot.json"),
                                   lambda s: [item.update({"recorded_at": None})
                                              for item in s["search_history"]["items"]]),
             expect_check="prep_search_dated")
    bad_case("bad-prep-old-played",
             lambda b: mutate_json(b / base_rel("prep", "snapshot.json"),
                                   lambda s: s["heartbeat"]["events"].extend(
                                       [{"index": 0, "track_id": "qq_f1", "title": "十年",
                                         "artists": ["陈奕迅"], "started_at": "2026-12-17T00:59:00+00:00",
                                         "started_at_epoch": 1797469140.0, "listened_seconds": 200.0,
                                         "completed": True},
                                        {"index": 1, "track_id": "qq_f2", "title": "江南",
                                         "artists": ["林俊杰"], "started_at": "2026-12-17T00:59:30+00:00",
                                         "started_at_epoch": 1797469170.0, "listened_seconds": 200.0,
                                         "completed": True}])),
             expect_check="prep_old_pool")
    bad_case("bad-h1-mode-not-persisted",
             lambda b: mutate_json(b / base_rel("h1", "snapshot.json"),
                                   lambda s: s["settings"]["values"].update({"playMode": "listLoop"})),
             expect_check="h1_mode_persisted")
    bad_case("bad-h1-three-same-artist",
             lambda b: mutate_json(b / base_rel("h1", "snapshot.json"),
                                   lambda s: [item.update({"artists": ["同一歌手"]})
                                              for item in s["recent_plays"]["items"][:3]]),
             expect_check="h1_six_unique_diverse")
    bad_case("bad-h2-origin-wrong",
             lambda b: mutate_json(b / base_rel("h2", "snapshot.json"),
                                   lambda s: s["playback_snapshot"].update({"origin": "search"})),
             expect_check="h2_append_only")
    bad_case("bad-h2-prev-wrong-track",
             lambda b: mutate_json(b / base_rel("h2", "manifest.json"),
                                   lambda m: [row.update({"detail": "prevtitle = 新歌子"})
                                              for row in m["results"] if row["id"] == "h2-prev-title"]),
             expect_check="h2_previous")
    bad_case("bad-h3-only-two-disliked",
             lambda b: mutate_json(b / base_rel("h3", "snapshot.json"),
                                   lambda s: s["heartbeat"].update(
                                       {"disliked_songs": ["qq_f5", "qq_p1"], "disliked_songs_count": 2})),
             expect_check="h3_disliked_songs_match")
    bad_case("bad-h3-current-changed",
             lambda b: mutate_json(b / base_rel("h3", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "h3-current-kept"]),
             expect_check="h3_upcoming_dislike")
    bad_case("bad-h3-restore-kept",
             lambda b: mutate_json(b / base_rel("h3/restore", "snapshot.json"),
                                   lambda s: s["heartbeat"].update(
                                       {"disliked_songs": ["qq_f5"], "disliked_songs_count": 1})),
             expect_check="h3_restore_clears")
    bad_case("bad-h5-recent-not-cover",
             lambda b: mutate_json(b / base_rel("h5", "snapshot.json"),
                                   lambda s: s["recent_plays"].update(
                                       {"items": [it for it in s["recent_plays"]["items"]
                                                  if it.get("title") != "新歌A1"]})),
             expect_check="h5_events_and_append")
    bad_case("bad-h6-bad-video-sha",
             lambda b: mutate_json(b / base_rel("h6", "gap-report.json"),
                                   lambda g: g.update({"video_sha256": "0" * 64})),
             expect_check="manual_video_integrity")
    bad_case("bad-h5-events-not-enough",
             lambda b: mutate_json(b / base_rel("h5", "snapshot.json"),
                                   lambda s: s["heartbeat"].update(
                                       {"events": s["heartbeat"]["events"][:-2],
                                        "events_count": s["heartbeat"]["events_count"] - 2})),
             expect_check="h5_events_and_append")
    bad_case("bad-h6-manual-forbid-hit",
             lambda b: mutate_json(b / base_rel("h6", "manual-report.json"),
                                   lambda r: r["forbid"].update({"先按列表继续": ["f0001.png"]})),
             expect_check="h6_manual_fallback_notice")
    bad_case("bad-h6-not-at-tail",
             lambda b: mutate_json(b / base_rel("h6", "snapshot.json"),
                                   lambda s: s["playback_snapshot"].update({"index": 0})),
             expect_check="h6_tail_no_wrap")
    bad_case("bad-h6-list-fallback",
             lambda b: mutate_json(b / base_rel("h6", "diag-ocr.json"),
                                   lambda d: d["fallbacks"].update({"list": 1, "end": 0})
                                   or d.update({"fallback_total": 1})),
             expect_check="h6_diag_fallback")
    bad_case("bad-h6-not-cached",
             lambda b: mutate_json(b / base_rel("h6", "before.json"),
                                   lambda s: s["caches"]["media"].update({"present": False, "file_count": 1})),
             expect_check="h6_prefetch_ready")
    bad_case("bad-h6-not-played",
             lambda b: mutate_json(b / base_rel("h6", "snapshot.json"),
                                   lambda s: s["recent_plays"]["items"].__setitem__(
                                       0, {"id": "qq_other", "title": "别的歌", "artists": ["别人"],
                                           "album": "专辑", "duration": 240.0, "platform": "qq"})),
             expect_check="h6_offline_prefetch_played")
    bad_case("bad-h8-mode-missing",
             lambda b: mutate_json(b / base_rel("h8", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "h8-mode-shuffle"]),
             expect_check="h8_regression")
    bad_case("bad-h8-pause-not-saved",
             lambda b: mutate_json(b / base_rel("h8", "snapshot.json"),
                                   lambda s: s["playback_snapshot"].update({"position": 0.0})),
             expect_check="h8_data_sane")
    bad_case("bad-post-fav-changed",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["favorites"].update({"count": 2, "titles": ["你比从前快乐", "晴天"]})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-downloads-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["downloads"].update({"count": 1, "completed_count": 1})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-share-not-default",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["settings"]["values"].update({"heartbeatOldShare": 0.0})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-events-not-grow",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["heartbeat"].update({"events": [], "events_count": 0})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-legacy-changed",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["legacy"].update({"file_counts": {"Download/Music": 690}})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-cache-left",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["caches"]["discover"].update({"present": True, "file_count": 2})),
             expect_check="cleanup_post_restored")
    bad_case("bad-post-parse-error",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["heartbeat"].update({"parse_error": "pull-failed"})),
             expect_check="cleanup_post_restored")
    bad_case("bad-clean-cache-failed",
             lambda b: mutate_json(b / base_rel("cleanup", "clean-cache.json"),
                                   lambda c: c.update({"ok": False})),
             expect_check="cleanup_post_restored")

    print("M7-S2 evidence selftest：evidence_v3 main() 合成 manifest + 时间链 + g25 位")
    with tempfile.TemporaryDirectory() as raw_main:
        root = Path(raw_main)
        ev_root = build_fixture(root, captured=GOOD_TS, g25=True)
        write_logs(ev_root)
        git_commit(root)
        code, manifest, _ = run_main(root, "heartbeat")
        criteria = manifest.get("criteria", [])
        device = next((item for item in criteria if item.get("id") == "device/heartbeat"), {})
        false_checks = [key for key, value in (device.get("checks") or {}).items() if not value]
        ids = [item.get("id") for item in criteria]
        print(f"  main rc={code} criteria={ids} device.ok={device.get('ok')} "
              f"checks={len(device.get('checks') or {})} shots={len(manifest.get('screenshots', []))}")
        check("main-synthetic-manifest", code == 0 and bool(manifest)
              and device.get("ok") is True and device.get("id") == "device/heartbeat"
              and not false_checks and device.get("issues") == [],
              f"rc={code} false={false_checks} issues={device.get('issues')}")
        check("main-criteria-append-only",
              len(criteria) == 8 and criteria[2].get("id") == "swift-test.txt"
              and criteria[2].get("executed") == 960
              and ids[-2] == "g25-heartbeat-drill.log"
              and criteria[-2].get("ok") is True
              and ids[-1] == "device/heartbeat",
              f"ids={ids}")
        check("main-device-meta",
              device.get("first_captured_at") == GOOD_TS
              and device.get("last_captured_at") is not None
              and device.get("last_captured_at") >= GOOD_TS
              and device.get("log_mtime") == GOOD_TS
              and device.get("screenshots_count") == len(manifest.get("screenshots", []))
              and device.get("optional_rounds") == {"ran": [], "skipped": ["probe"]}
              and "pre" in device and "post" in device
              and "h4b" in device and "h4a" in device and "h6" in device,
              f"first={device.get('first_captured_at')} last={device.get('last_captured_at')} "
              f"shots={device.get('screenshots_count')}")
        check("main-manual-videos",
              "manual/H5.mov" not in (device.get("manual_videos") or {})
              and (device.get("manual_videos") or {}).get("manual/H6.mov", {}).get("ok") is True)

    with tempfile.TemporaryDirectory() as raw_no_g25:
        root = Path(raw_no_g25)
        ev_root = build_fixture(root, captured=GOOD_TS, g25=False)
        write_logs(ev_root, g25=False)
        git_commit(root)
        code, manifest, _ = run_main(root, "heartbeat")
        criteria = manifest.get("criteria", [])
        g25_entry = next((item for item in criteria if item.get("id") == "g25-heartbeat-drill.log"), {})
        device = next((item for item in criteria if item.get("id") == "device/heartbeat"), {})
        check("g25-missing-red-placeholder",
              code == 1 and g25_entry.get("ok") is False
              and "待生成" in str(g25_entry.get("reason"))
              and device.get("ok") is True,
              f"rc={code} g25={g25_entry.get('ok')} device={device.get('ok')}")

    with tempfile.TemporaryDirectory() as raw_s1:
        root = Path(raw_s1)
        ev_root = build_fixture(root, captured=GOOD_TS, g25=False)
        write_logs(ev_root, g25=False)
        git_commit(root)
        code, manifest, _ = run_main(root, "recognize")
        ids = [item.get("id") for item in manifest.get("criteria", [])]
        check("s1-slice-not-polluted-by-s2",
              code == 0 and "g25-heartbeat-drill.log" not in ids
              and "device/heartbeat" not in ids and "g24-recognize-drill.log" in ids,
              f"rc={code} ids={ids}")

    with tempfile.TemporaryDirectory() as raw_bad_time:
        root = Path(raw_bad_time)
        ev_root = build_fixture(root, captured=BAD_TS, g25=True)
        write_logs(ev_root)
        git_commit(root)
        code, manifest, _ = run_main(root, "heartbeat")
        device = next((item for item in manifest.get("criteria", [])
                       if item.get("id") == "device/heartbeat"), {})
        missing = device.get("missing_result_lines") or []
        print(f"  bad-time rc={code} device.ok={device.get('ok')} missing={missing[:2]}")
        check("bad-time-chain-red", code == 1 and device.get("ok") is False
              and device.get("log_mtime") == BAD_TS
              and any("早于 code commit" in line for line in missing),
              f"rc={code} ok={device.get('ok')} missing={missing[:2]}")
        check("bad-time-other-criteria-still-ok",
              any(item.get("id") == "g25-heartbeat-drill.log" and item.get("ok") is True
                  for item in manifest.get("criteria", [])))

    print("M7-S2 evidence selftest：真实仓库既有 entry 不受影响")
    real_g25 = ROOT / "evidence" / "v3-M7" / "g25-heartbeat-drill.log"
    if real_g25.is_file():
        g25_entry = ev.log_entry(
            ROOT, ROOT / "evidence" / "v3-M7", "g25-heartbeat-drill.log",
            "python3 tools/dev/g25_heartbeat_drill.py（本机 WSL；变异 M1–M4 预期红）",
            [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G25 变异演练通过"])
        check("real-g25-drill-log-ok", g25_entry.get("ok") is True,
              f"ok={g25_entry.get('ok')} missing={g25_entry.get('missing_result_lines')}")
    else:
        print("  SKIP 真实 evidence/v3-M7/g25-heartbeat-drill.log 尚未落盘（G25 演练/真机后生成）")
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
    real_m7 = ROOT / "evidence" / "v3-M7" / "device" / "recognize" / "pre" / "snapshot.json"
    if real_m7.is_file():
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

    print(f"selftest: {'OK' if not failures else 'FAIL'}（{len(failures)} 项失败）")
    for name in failures:
        print(f"  ✘ {name}")
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
