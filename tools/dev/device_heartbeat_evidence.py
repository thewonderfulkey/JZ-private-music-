#!/usr/bin/env python3
"""M7-S2 心动真机走查的只读取证 + 录屏/诊断后处理（不写设备、不联网、不自动删任何文件）。

给 `evidence_v3.device_heartbeat_entry` 提供机器事实：

- `--snapshot-json <path>`（HouseArrest 只读）：设置（`heartbeatOldShare` / `playMode` /
  `recognizeSeconds` / `appearance`）、`Data/HeartbeatState.json`（events / dislikedSongs /
  dislikedArtists）、收藏 / 下载 / 搜索历史 / 最近播放 / 识曲历史、`Data/ImportedPlaylists.json`
  （导入缺口；通常不存在）、`Data/PlaybackSnapshot.json`（队列只追加 / 末尾停住 / 模式）、
  旧版 `downloads.json` 与 `Download/*` 计数、音频文件扫描（复用识曲工具）、缓存摘要
  （发现页 section 文件名 / 图片 / 播放缓存 / URL 缓存）。
- `--diag-ocr-json <path> --shots a.png,b.png,...`（本机，不连手机）：对「播放诊断」页截图做
  OCR 并按时间戳/事件签名拼接去重，统计 `heartbeat.*` 诊断：
  `heartbeat.pick:channel=<c>,reason=<r>,score=<s>,track=<id>` 逐条列出并按 channel/reason 计数，
  `heartbeat.fallback:list|end|replay|none`、`heartbeat.coldstart:on|off`、
  `heartbeat.dislike:track=`、`heartbeat.restore:count=`、`heartbeat.mode:on|off`、
  `heartbeat.plan:start|done|empty`、`heartbeat.prefetch:ok|failed` 计数。
  **注意顺序**：诊断页「新的在上」；按从上到下滚动截图时 `picks` 是「新→旧」（`order` 字段标明）；
  证据侧（`device_heartbeat_entry`）会翻成时间顺序再判比例/首首新。
  （诊断是内存 ring；**必须在杀 App 前**在设置 → 播放诊断里滚到 `heartbeat.` 段截图。）
- `--gap-json <path> --video <mov>`（本机）：录屏音频能量分析（h5 锁屏连听 gap）：
  8k 单声道 → 0.1s hop 的 RMS dBFS → 有声段（> `--audible-dbfs`，默认 -55）→ 合并
  < `--min-gap`（默认 0.4s）的短暂停顿 → 相邻有声段之间的静音段 = gap；
  输出 `gaps[]` / `gaps_count` / `max_gap_seconds` / `audible_segments` / `audible_total_seconds`。
  若同时给 `--envelope-txt` 则逐行写 `t rms_db` 供复核（可复算）。
- `--audio-scan-json <path>`：只跑音频扫描 + 旧版摘要。
- `--cleanup`：**只读**打印/写出清理清单（不连手机、不删任何东西）；清理仍走 App 设置与既有工具
  （`device_discover_evidence.py --clean-cache` 等），遵 S1 纪律。
- `--selftest`：纯函数自测（合成信封 / 诊断 OCR 文本 / RMS 序列 / gap；不连手机）。

只读保证：`--snapshot-json` / `--audio-scan-json` 只调用 `listdir` / `stat` / `pull`；
`--gap-json` 只读本地录屏；不写、不删、不改名设备上任何文件。
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import math
import re
import subprocess
import sys
import tempfile
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import device_recognize_evidence as rec_ev  # noqa: E402

BUNDLE = rec_ev.BUNDLE
REFERENCE_DATE = datetime(2001, 1, 1, tzinfo=timezone.utc)  # JSONEncoder 默认 Date 编码起点

# 诊断事件名（计划 §8.3 / HeartbeatEngine 实际写入；只读解析，不参与产品判断）
HEARTBEAT_CHANNELS = ("recall", "oldLove", "playlist", "hot", "library")
# OCR 小写化后 → 规范 channel 名（`oldLove` 会被读成 oldlove/oldLove）
CHANNEL_CANONICAL = {"recall": "recall", "oldlove": "oldLove", "playlist": "playlist",
                     "hot": "hot", "library": "library"}
HEARTBEAT_REASONS = ("download", "favorite", "playlist", "search", "artist", "seed", "explore", "hot")
FALLBACK_KINDS = ("list", "end", "replay", "none")

# 诊断 OCR：每条记录 `HH:MM:SS [info] heartbeat....`
DIAG_ENTRY_RE = re.compile(r"(\d{2}:\d{2}:\d{2})\s*\[(info|warning|error)\]")
_DIAG_TRANS = str.maketrans({
    "［": "[", "］": "]", "：": ":", "，": ",", "（": "(", "）": ")",
    "＝": "=", "　": " ", "–": "-", "—": "-", "—": "-",
})
_HB_SPLIT_RE = re.compile(r"(?=heartbeat\.)")


# ── 通用工具 ────────────────────────────────────────────────────────────────────────

def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _decode_payload(raw: bytes | None) -> tuple[object | None, str | None]:
    """解 JSON 信封（`{"schema":…,"savedAt":…,"payload":…}`）或裸 payload。"""
    if raw is None:
        return None, None
    try:
        obj = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        return None, f"json: {exc}"
    if isinstance(obj, dict) and "payload" in obj:
        return obj["payload"], None
    return obj, None


def _decode_date(value) -> str | None:
    """JSONEncoder 默认 Date = 2001-01-01 起的秒数（number）；也容忍 ISO 字符串。"""
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        try:
            return (REFERENCE_DATE + timedelta(seconds=float(value))).isoformat(timespec="seconds")
        except (OverflowError, ValueError):
            return None
    if isinstance(value, str) and value.strip():
        try:
            parsed = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
        except ValueError:
            return None
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed.astimezone(timezone.utc).isoformat(timespec="seconds")
    return None


def _parse_iso(value) -> datetime | None:
    if not isinstance(value, str) or not value.strip():
        return None
    try:
        parsed = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def _section_base(raw: bytes | None, path: str) -> dict:
    return {
        "present": raw is not None,
        "exists": raw is not None,
        "path": path,
        "raw_bytes": None if raw is None else len(raw),
        "sha256": None if raw is None else _sha256(raw),
    }


def _track_id_key(value) -> str:
    """TrackID 规范化：`{"platform":..,"raw":..}` → `platform_raw`（与 `TrackID.key` / 诊断 `track=` 同口径）。

    真实容器里 `DisplayedTrack.id` / `dislikedSongs` / `events[].track.id` 是 `TrackID` Codable 对象
    （`{"platform":"qq","raw":"…"}`），必须归一成 `qq_…` 才能与 `heartbeat.pick:…,track=qq_…` 及
    `dislikedSongs` 互比；字符串形式（旧 fixture/测试）原样返回。
    """
    if isinstance(value, dict):
        platform = str(value.get("platform", ""))
        raw = str(value.get("raw", ""))
        if platform or raw:
            return f"{platform}_{raw}"
        return json.dumps(value, ensure_ascii=False, sort_keys=True)
    return str(value or "")


def _track_dict(track: dict) -> dict:
    artists = track.get("artists")
    return {
        "id": _track_id_key(track.get("id")),
        "title": str(track.get("title", "")),
        "artists": [str(a) for a in artists] if isinstance(artists, list) else [],
        "album": str(track.get("album", "")),
        "duration": track.get("duration"),
        "platform": track.get("platform"),
    }


def _track_items(payload) -> list[dict]:
    """`DisplayedTrack` 或 `{track, addedAt}` 列表 → 摘要（带 id/title/artists）。"""
    out: list[dict] = []
    for item in payload or []:
        if not isinstance(item, dict):
            continue
        track = item.get("track") if isinstance(item.get("track"), dict) else item
        entry = _track_dict(track)
        if "addedAt" in item:
            entry["added_at"] = _decode_date(item.get("addedAt"))
        out.append(entry)
    return out


# ── 各数据段摘要（纯函数；--selftest 直接测） ────────────────────────────────────────

def summarize_settings(raw: bytes | None, read_error: str | None = None) -> dict:
    base = {
        "present": raw is not None,
        "exists": raw is not None,
        "path": "Data/Settings.json",
        "raw_bytes": None if raw is None else len(raw),
        "raw_sha256": None if raw is None else _sha256(raw),
    }
    if raw is None:
        return {**base, "values": {}, "play_mode": None, "heartbeat_old_share": None,
                "recognize_seconds": None, "appearance": None, "parse_error": read_error}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, dict):
        err = "payload-not-object"
    values = rec_ev.flatten_settings(payload) if err is None else {}
    return {
        **base,
        "values": values,
        "play_mode": values.get("playMode"),
        "heartbeat_old_share": values.get("heartbeatOldShare"),
        "recognize_seconds": values.get("recognizeSeconds"),
        "appearance": values.get("appearance"),
        "parse_error": err,
    }


def summarize_favorites(raw: bytes | None, read_error: str | None = None) -> dict:
    base = _section_base(raw, "Data/Favorites.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "titles": [], "items": [], "parse_error": read_error}
        return {**base, "count": 0, "titles": [], "items": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "titles": [], "items": [], "parse_error": err}
    items = _track_items(payload)
    return {**base, "count": len(items), "titles": [item["title"] for item in items],
            "items": items, "parse_error": None}


def summarize_recent(raw: bytes | None, read_error: str | None = None) -> dict:
    base = _section_base(raw, "Data/RecentPlays.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "titles": [], "items": [], "parse_error": read_error}
        return {**base, "count": 0, "titles": [], "items": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "titles": [], "items": [], "parse_error": err}
    items = _track_items(payload)
    return {**base, "count": len(items), "titles": [item["title"] for item in items],
            "items": items, "parse_error": None}


def summarize_recognize(raw: bytes | None, read_error: str | None = None) -> dict:
    base = _section_base(raw, "Data/RecognizeHistory.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "titles": [], "parse_error": read_error}
        return {**base, "count": 0, "titles": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "titles": [], "parse_error": err}
    items = _track_items(payload)
    return {**base, "count": len(items), "titles": [item["title"] for item in items],
            "parse_error": None}


def summarize_search(raw: bytes | None, read_error: str | None = None) -> dict:
    """搜索历史：新载荷 `[SearchHistoryEntry{keyword, recordedAt}]`；旧 `[String]` 也读。"""
    base = _section_base(raw, "Data/SearchHistory.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "keywords": [], "items": [], "parse_error": read_error}
        return {**base, "count": 0, "keywords": [], "items": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "keywords": [], "items": [], "parse_error": err}
    keywords: list[str] = []
    items: list[dict] = []
    for item in payload:
        if isinstance(item, dict):
            keyword = str(item.get("keyword", ""))
            keywords.append(keyword)
            items.append({"keyword": keyword,
                          "recorded_at": _decode_date(item.get("recordedAt"))})
        else:
            keywords.append(str(item))
            items.append({"keyword": str(item), "recorded_at": None})
    return {**base, "count": len(keywords), "keywords": keywords, "items": items,
            "parse_error": None}


def summarize_downloads(raw: bytes | None, read_error: str | None = None) -> dict:
    """`Downloads.json`：`[DownloadRecord]`（`displayTrack` 优先；旧记录回退 `song`）。"""
    base = _section_base(raw, "Data/Downloads.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "completed_count": None, "titles": [],
                    "completed_titles": [], "items": [], "parse_error": read_error}
        return {**base, "count": 0, "completed_count": 0, "titles": [],
                "completed_titles": [], "items": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "completed_count": None, "titles": [],
                "completed_titles": [], "items": [], "parse_error": err}
    items: list[dict] = []
    for record in payload:
        if not isinstance(record, dict):
            continue
        display = record.get("displayTrack") if isinstance(record.get("displayTrack"), dict) else None
        song = record.get("song") if isinstance(record.get("song"), dict) else {}
        if display is not None:
            track = _track_dict(display)
        else:
            # 旧记录（无 displayTrack）：`song` = Track{name, singer, ...}；singer 用 "/" 连接。
            singer = str(song.get("singer", ""))
            artists = [part.strip() for part in singer.split("/") if part.strip()]
            track = {
                "id": f"{song.get('platform', '')}_{song.get('platformID', '')}",
                "title": str(song.get("name", "")),
                "artists": artists or ([singer] if singer else []),
                "album": str(song.get("album", "")),
                "duration": song.get("duration"),
                "platform": song.get("platform"),
            }
        items.append({
            "id": track["id"],
            "title": track["title"],
            "artists": track["artists"],
            "album": track["album"],
            "duration": track["duration"],
            "platform": track["platform"],
            "status": str(record.get("status", "")),
            "file_missing": bool(record.get("fileMissing")) if record.get("fileMissing") is not None else None,
            "file_name": record.get("fileName"),
            "local_path": record.get("localPath"),
            "created_at": _decode_date(record.get("createdAt")),
            "finished_at": _decode_date(record.get("finishedAt")),
        })
    completed = [item for item in items if item["status"] == "completed"]
    return {
        **base,
        "count": len(items),
        "completed_count": len(completed),
        "titles": [item["title"] for item in items],
        "completed_titles": [item["title"] for item in completed],
        "items": items,
        "parse_error": None,
    }


def summarize_heartbeat(raw: bytes | None, read_error: str | None = None) -> dict:
    """`Data/HeartbeatState.json`：payload = {events, dislikedSongs, dislikedArtists}（schema 1 信封）。"""
    base = _section_base(raw, "Data/HeartbeatState.json")
    empty = {
        "events_count": 0, "events": [], "disliked_songs": [], "disliked_songs_count": 0,
        "disliked_artists": [], "disliked_artists_count": 0,
        "events_completed_count": 0, "events_incomplete_count": 0,
    }
    if raw is None:
        if read_error:
            return {**base, **empty, "events_count": None, "disliked_songs_count": None,
                    "disliked_artists_count": None, "parse_error": read_error}
        return {**base, **empty, "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, dict):
        err = "payload-not-object"
    if err is not None:
        return {**base, **empty, "events_count": None, "disliked_songs_count": None,
                "disliked_artists_count": None, "parse_error": err}
    events_out: list[dict] = []
    events_raw = payload.get("events")
    if events_raw is None:
        events_raw = []
    if not isinstance(events_raw, list):
        return {**base, **empty, "events_count": None, "disliked_songs_count": None,
                "disliked_artists_count": None, "parse_error": "events-not-list"}
    for index, event in enumerate(events_raw):
        if not isinstance(event, dict):
            continue
        track = event.get("track") if isinstance(event.get("track"), dict) else {}
        track_summary = _track_dict(track)
        raw_started = event.get("startedAt")
        started = _decode_date(raw_started)
        elapsed = event.get("listenedSeconds")
        events_out.append({
            "index": index,
            "track_id": track_summary["id"],
            "title": track_summary["title"],
            "artists": track_summary["artists"],
            "started_at": started,
            "started_at_epoch": float(raw_started) if isinstance(raw_started, (int, float)) else None,
            "listened_seconds": float(elapsed) if isinstance(elapsed, (int, float)) else None,
            "completed": bool(event.get("completed")),
        })
    songs = payload.get("dislikedSongs")
    artists = payload.get("dislikedArtists")
    songs = [_track_id_key(song) for song in songs] if isinstance(songs, list) else []
    artists = [str(artist) for artist in artists] if isinstance(artists, list) else []
    completed_count = sum(1 for event in events_out if event["completed"])
    return {
        **base,
        "events_count": len(events_out),
        "events": events_out,
        "events_completed_count": completed_count,
        "events_incomplete_count": len(events_out) - completed_count,
        "disliked_songs": songs,
        "disliked_songs_count": len(songs),
        "disliked_artists": artists,
        "disliked_artists_count": len(artists),
        "parse_error": None,
    }


def summarize_imports(raw: bytes | None, read_error: str | None = None) -> dict:
    """`Data/ImportedPlaylists.json`（第五路信号；IMP 未落地 → 通常不存在；缺口登记）。"""
    base = _section_base(raw, "Data/ImportedPlaylists.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "playlists": [], "song_count": None, "parse_error": read_error}
        return {**base, "count": 0, "playlists": [], "song_count": 0, "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "playlists": [], "song_count": None, "parse_error": err}
    playlists: list[dict] = []
    song_count = 0
    for item in payload:
        if not isinstance(item, dict):
            continue
        songs = item.get("songs") if isinstance(item.get("songs"), list) else []
        song_count += len(songs)
        playlists.append({"name": str(item.get("name", "")),
                          "song_count": len(songs),
                          "imported_at": _decode_date(item.get("importedAt"))})
    return {**base, "count": len(playlists), "playlists": playlists,
            "song_count": song_count, "parse_error": None}


def summarize_playback_snapshot(raw: bytes | None, read_error: str | None = None) -> dict:
    """`Data/PlaybackSnapshot.json`（断点快照：队列/当前 index/模式/末尾位置）。"""
    base = _section_base(raw, "Data/PlaybackSnapshot.json")
    empty = {"mode": None, "origin": None, "index": None, "item_count": None,
             "titles": [], "item_ids": [], "position": None, "duration": None,
             "completed_naturally": None}
    if raw is None:
        if read_error:
            return {**base, **empty, "parse_error": read_error}
        return {**base, **empty, "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, dict):
        err = "payload-not-object"
    if err is not None:
        return {**base, **empty, "parse_error": err}
    items = _track_items(payload.get("items") if isinstance(payload.get("items"), list) else [])
    return {
        **base,
        "mode": payload.get("mode"),
        "origin": payload.get("origin"),
        "index": payload.get("index"),
        "item_count": len(items),
        "titles": [item["title"] for item in items],
        "item_ids": [item["id"] for item in items],
        "position": payload.get("position"),
        "duration": payload.get("duration"),
        "completed_naturally": payload.get("completedNaturally"),
        "parse_error": None,
    }


async def caches_section(svc) -> dict:
    """缓存摘要：发现页 section 文件名（供冷启动热榜复用核对）/ 图片 / 播放缓存 / URL 缓存。"""
    out: dict = {}
    discover = await rec_ev.listdir(svc, "/Library/Caches/Discover")
    out["discover"] = {"path": "/Library/Caches/Discover", "present": bool(discover),
                       "file_count": len(discover or []), "files": list(discover or [])}
    for key, path in (("images", "/Library/Caches/Images"), ("media", "/Library/Caches/Media")):
        names = await rec_ev.listdir(svc, path)
        out[key] = {"path": path, "present": bool(names), "file_count": len(names or [])}
    url_dir = f"/Library/Caches/{BUNDLE}"
    url_names = await rec_ev.listdir(svc, url_dir) or []
    db_files = [name for name in url_names if name == "Cache.db" or name.startswith("Cache.db-")]
    data_names = await rec_ev.listdir(svc, url_dir + "/fsCachedData") or []
    out["url_cache"] = {"path": url_dir, "present": bool(db_files or data_names),
                        "db_files": db_files, "data_file_count": len(data_names)}
    return out


async def snapshot(svc) -> dict:
    data_listing = await rec_ev.listdir(svc, "/Documents/Data") or []

    def read_error(name: str, raw: bytes | None) -> str | None:
        """文件在 Data/ 清单里但 pull 失败 → 显式 `pull-failed`（不静默当「不存在」）。"""
        return "pull-failed" if raw is None and name in data_listing else None

    async def read(name: str) -> bytes | None:
        return await rec_ev.pull_bytes(svc, f"/Documents/Data/{name}")

    settings_raw = await read("Settings.json")
    heartbeat_raw = await read("HeartbeatState.json")
    favorites_raw = await read("Favorites.json")
    downloads_raw = await read("Downloads.json")
    search_raw = await read("SearchHistory.json")
    recent_raw = await read("RecentPlays.json")
    recognize_raw = await read("RecognizeHistory.json")
    imports_raw = await read("ImportedPlaylists.json")
    playback_raw = await read("PlaybackSnapshot.json")
    return {
        "captured_at": _iso_now(),
        "tool": "device_heartbeat_evidence.py",
        "bundle": BUNDLE,
        "host_today": date.today().isoformat(),
        "settings": summarize_settings(settings_raw, read_error("Settings.json", settings_raw)),
        "heartbeat": summarize_heartbeat(heartbeat_raw, read_error("HeartbeatState.json", heartbeat_raw)),
        "favorites": summarize_favorites(favorites_raw, read_error("Favorites.json", favorites_raw)),
        "downloads": summarize_downloads(downloads_raw, read_error("Downloads.json", downloads_raw)),
        "search_history": summarize_search(search_raw, read_error("SearchHistory.json", search_raw)),
        "recent_plays": summarize_recent(recent_raw, read_error("RecentPlays.json", recent_raw)),
        "recognize_history": summarize_recognize(recognize_raw, read_error("RecognizeHistory.json", recognize_raw)),
        "imports": summarize_imports(imports_raw, read_error("ImportedPlaylists.json", imports_raw)),
        "playback_snapshot": summarize_playback_snapshot(playback_raw, read_error("PlaybackSnapshot.json", playback_raw)),
        "legacy": await rec_ev.legacy_section(svc),
        "audio_files": await rec_ev.scan_audio(svc),
        "caches": await caches_section(svc),
    }


async def audio_scan_only(svc) -> dict:
    return {
        "captured_at": _iso_now(),
        "tool": "device_heartbeat_evidence.py",
        "bundle": BUNDLE,
        "audio_files": await rec_ev.scan_audio(svc),
        "legacy": await rec_ev.legacy_section(svc),
    }


# ── 诊断 OCR：拼接 + 计数（纯函数；--selftest 直接测） ─────────────────────────────────

def _norm_ocr_text(text: str) -> str:
    return re.sub(r"\s+", "", str(text).translate(_DIAG_TRANS))


def split_diag_entries(text: str) -> list[dict]:
    """把一屏 OCR 文本（阅读顺序拼接）拆成 `{time, level, body}` 列表。"""
    normalized = _norm_ocr_text(text)
    matches = list(DIAG_ENTRY_RE.finditer(normalized))
    entries: list[dict] = []
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(normalized)
        entries.append({"time": match.group(1), "level": match.group(2),
                        "body": normalized[match.end():end]})
    if not entries and normalized:
        entries.append({"time": "", "level": "", "body": normalized})
    return entries


def _entry_sig(entry: dict) -> str:
    """拼接去重用的条目签名：心跳事件取事件名+前段字段；其它取正文前 24 字符。"""
    body = entry.get("body", "")
    match = re.search(r"heartbeat\.[a-z]+(?::[A-Za-z0-9_=,.\-]+)?", body)
    if match:
        return match.group(0)[:56]
    return body[:24]


def stitch_diag_entries(screens: list[list[dict]], max_overlap: int | None = None) -> list[dict]:
    """把按滚动顺序截取的若干屏条目拼成一条：相邻屏用「后缀 == 前缀」去重（时间+签名）。

    `max_overlap` 默认不限：诊断一屏常含 >6 条（大段歌词），滚动到底后的整屏重复或
    跨屏大片重叠都必须按整屏匹配，否则同一批 heartbeat.pick 会被反复计入（2026-12-18
    M7-S2 h4b 真机实测：56 条日志 / 18 屏时 `picks_total` 5，40 屏时重复成 39）。
    """
    out: list[dict] = []
    for entries in screens:
        if not entries:
            continue
        limit = min(len(out), len(entries))
        if max_overlap is not None:
            limit = min(limit, max_overlap)
        overlap = 0
        for size in range(limit, 0, -1):
            tail = out[-size:]
            head = entries[:size]
            if all(_same_entry(a, b) for a, b in zip(tail, head)):
                overlap = size
                break
        out.extend(entries[overlap:])
    return out


def _same_entry(left: dict, right: dict) -> bool:
    left_sig, right_sig = _entry_sig(left), _entry_sig(right)
    if not left_sig or not right_sig or left_sig != right_sig:
        return False
    if left.get("time") and right.get("time"):
        return left["time"] == right["time"]
    return True


def parse_diag_texts(texts: list[str]) -> dict:
    """多屏 OCR 文本 → 结构化心跳诊断计数（已拼接去重）。"""
    screens = [split_diag_entries(text) for text in texts]
    entries = stitch_diag_entries(screens)
    picks: list[dict] = []
    fallbacks = {kind: 0 for kind in FALLBACK_KINDS}
    coldstart = {"on": 0, "off": 0}
    mode = {"on": 0, "off": 0}
    plan = {"start": 0, "done": 0, "empty": 0}
    prefetch = {"ok": 0, "failed": 0}
    dislike_events = 0
    restore_events = 0
    restore_counts: list[int] = []
    samples: list[str] = []
    for entry in entries:
        for chunk in _HB_SPLIT_RE.split(entry.get("body", "")):
            chunk = chunk.strip()
            if not chunk:
                continue
            low = chunk.lower()
            if low.startswith("heartbeat.pick:"):
                pick = _parse_pick(chunk, entry.get("time", ""))
                if pick is not None:
                    picks.append(pick)
                continue
            matched = re.match(r"heartbeat\.fallback:(list|end|replay|none)", low)
            if matched:
                fallbacks[matched.group(1)] += 1
                continue
            matched = re.match(r"heartbeat\.coldstart:(on|off)", low)
            if matched:
                coldstart[matched.group(1)] += 1
                continue
            matched = re.match(r"heartbeat\.mode:(on|off)", low)
            if matched:
                mode[matched.group(1)] += 1
                continue
            matched = re.match(r"heartbeat\.plan:(start|done|empty)", low)
            if matched:
                plan[matched.group(1)] += 1
                continue
            matched = re.match(r"heartbeat\.prefetch:(ok|failed)", low)
            if matched:
                prefetch[matched.group(1)] += 1
                continue
            if low.startswith("heartbeat.dislike:"):
                dislike_events += 1
                continue
            matched = re.match(r"heartbeat\.restore:count=(\d+)", low)
            if matched:
                restore_events += 1
                restore_counts.append(int(matched.group(1)))
                continue
        if len(samples) < 120 and entry.get("body"):
            samples.append(f"{entry.get('time', '')} {entry['body'][:90]}")
    picks = _dedupe_picks(picks)
    channel_counts: dict[str, int] = {}
    reason_counts: dict[str, int] = {}
    for pick in picks:
        channel_counts[pick["channel"]] = channel_counts.get(pick["channel"], 0) + 1
        reason_counts[pick["reason"]] = reason_counts.get(pick["reason"], 0) + 1
    return {
        "kind": "diag-ocr",
        "captured_at": _iso_now(),
        "entries": len(entries),
        "picks": picks,
        "picks_order": "observed（真实使用：诊断页新的在上 → 截图从上到下 = 新→旧；证据侧翻成时间顺序）",
        "picks_total": len(picks),
        "pick_counts": channel_counts,
        "reason_counts": reason_counts,
        "fallbacks": fallbacks,
        "fallback_total": sum(fallbacks.values()),
        "coldstart": coldstart,
        "mode": mode,
        "plan": plan,
        "prefetch": prefetch,
        "dislike": dislike_events,
        "restore": {"events": restore_events, "counts": restore_counts,
                    "count_total": sum(restore_counts)},
        "entry_samples": samples,
    }


def _dedupe_picks(picks: list[dict]) -> list[dict]:
    """按语义去重 pick：重叠屏/屏边截断会让同一事件以「完整条 + 残缺条」或重复完整条出现。

    - 完整条（有 track）：同 (time, channel, reason, track) 只留第一条；
    - 残缺条（无 track）：若同 (time, channel, reason) 已有完整条，视为同一条的 OCR 截断，丢弃；
      否则保留（容忍 OCR 丢 track 的噪声，不误删真实事件）。
    """
    complete = {(p.get("time", ""), p["channel"], p["reason"], p["track"])
                for p in picks if p.get("track")}
    complete_time_channel = {(p.get("time", ""), p["channel"]) for p in picks if p.get("track")}
    seen_complete: set[tuple] = set()
    seen_partial: set[tuple] = set()
    out: list[dict] = []
    for pick in picks:
        if pick.get("track"):
            key = (pick.get("time", ""), pick["channel"], pick["reason"], pick["track"])
            if key in seen_complete:
                continue
            seen_complete.add(key)
            out.append(pick)
            continue
        partial = (pick.get("time", ""), pick["channel"], pick["reason"])
        # 同时间+同 channel 已有完整条：残缺条是它的 OCR 截断（reason 也可能被读成 unknown）。
        if pick.get("time") and (pick.get("time", ""), pick["channel"]) in complete_time_channel:
            continue
        if partial in seen_partial:
            continue
        seen_partial.add(partial)
        out.append(pick)
    return out


def _parse_pick(chunk: str, time: str) -> dict | None:
    """`heartbeat.pick:channel=…,reason=…,score=…,track=…`（容忍 OCR 丢字段/大小写）。"""
    low = chunk.lower()
    if "channel=" not in low:
        return None
    channel_match = re.search(r"channel=([a-z]+)", low)
    reason_match = re.search(r"reason=([a-z]+)", low)
    score_match = re.search(r"score=([0-9]+(?:\.[0-9]+)?)", low)
    track_match = re.search(r"track=([a-z0-9_\-]+)", low)
    raw_channel = channel_match.group(1) if channel_match else "unknown"
    channel = CHANNEL_CANONICAL.get(raw_channel, "unknown")
    reason = reason_match.group(1) if reason_match else "unknown"
    if reason not in HEARTBEAT_REASONS:
        reason = "unknown"
    score = float(score_match.group(1)) if score_match else None
    track = track_match.group(1) if track_match else None
    return {"time": time, "channel": channel, "reason": reason, "score": score, "track": track}


# ── 录屏音频能量 → gap（h5 锁屏连听；纯函数分析与 ffmpeg 抽取分离） ─────────────────────

def rms_rows_from_samples(samples, rate: int, hop_seconds: float = 0.1) -> list[tuple[float, float]]:
    """int16 单声道采样 → [(时间, RMS dBFS)]（-180 = 数字静音）。"""
    import numpy as np

    data = np.frombuffer(samples, dtype=np.int16).astype(np.float64) / 32768.0
    hop = max(1, int(round(rate * hop_seconds)))
    rows: list[tuple[float, float]] = []
    for start in range(0, max(1, len(data)), hop):
        chunk = data[start:start + hop]
        if chunk.size == 0:
            break
        rms = float(np.sqrt(np.mean(chunk ** 2)))
        rms_db = 20.0 * math.log10(rms) if rms > 0 else -180.0
        rows.append((round(start / rate, 3), round(rms_db, 2)))
    return rows


def analyze_rms(rows: list[tuple[float, float]], *, audible_dbfs: float = -55.0,
                min_gap: float = 0.4, hop: float = 0.1) -> dict:
    """RMS 序列 → 有声段 / 曲间静音 gap。`gap` = 相邻有声段之间的静音时长（**含** hop 精化）。

    口径：`audible = rms_db > audible_dbfs`；短于 `min_gap` 的停顿算曲内停顿（合并进有声段），
    不当作曲间 gap；相邻有声段间隔 ≥ `min_gap` 记为 gap；首尾静音不计 gap。
    """
    rows = [(float(t), float(db)) for t, db in rows]
    if not rows:
        return {"ok": False, "reason": "empty-rms-series", "audible_segments": 0,
                "gaps": [], "gaps_count": 0, "max_gap_seconds": None,
                "audible_total_seconds": 0.0, "duration_seconds": 0.0,
                "audible_dbfs": audible_dbfs, "min_gap_seconds": min_gap, "hop_seconds": hop}
    audible = [db > audible_dbfs for _, db in rows]
    raw_segments: list[dict] = []
    index = 0
    while index < len(rows):
        if not audible[index]:
            index += 1
            continue
        start = index
        while index + 1 < len(rows) and audible[index + 1]:
            index += 1
        raw_segments.append({"start": rows[start][0], "end": round(rows[index][0] + hop, 3)})
        index += 1
    merged: list[dict] = []
    for segment in raw_segments:
        if merged and segment["start"] - merged[-1]["end"] < min_gap - 1e-9:
            merged[-1]["end"] = segment["end"]
        else:
            merged.append(dict(segment))
    gaps: list[dict] = []
    for left, right in zip(merged, merged[1:]):
        duration = round(right["start"] - left["end"], 3)
        if duration >= min_gap - 1e-9:
            gaps.append({"start": round(left["end"], 2), "end": round(right["start"], 2),
                         "duration": round(duration, 2)})
    audible_total = round(sum(seg["end"] - seg["start"] for seg in merged), 2)
    duration = round(rows[-1][0] + hop, 2)
    max_gap = max((gap["duration"] for gap in gaps), default=None)
    return {
        "ok": True,
        "audible_segments": len(merged),
        "gaps": gaps,
        "gaps_count": len(gaps),
        "max_gap_seconds": max_gap,
        "audible_total_seconds": audible_total,
        "duration_seconds": duration,
        "audible_dbfs": audible_dbfs,
        "min_gap_seconds": min_gap,
        "hop_seconds": hop,
        "segments": [{"start": round(seg["start"], 2), "end": round(seg["end"], 2)}
                     for seg in merged],
    }


def _ffmpeg() -> str:
    import imageio_ffmpeg

    return imageio_ffmpeg.get_ffmpeg_exe()


def extract_mono_wav(video: Path, wav: Path, rate: int = 8000) -> None:
    proc = subprocess.run(
        [_ffmpeg(), "-hide_banner", "-loglevel", "error", "-y", "-i", str(video),
         "-ac", "1", "-ar", str(rate), "-vn", str(wav)],
        capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg 抽音频失败：{proc.stderr[-400:]}")


def gap_report(video: Path, *, audible_dbfs: float = -55.0, min_gap: float = 0.4,
               hop: float = 0.1, envelope_txt: Path | None = None) -> dict:
    """录屏 → 音频能量 gap 报告（本机处理，不连手机）。"""
    import wave
    import numpy as np

    video = Path(video).resolve()
    if not video.is_file():
        raise FileNotFoundError(f"录屏不存在：{video}")
    with tempfile.TemporaryDirectory() as raw:
        wav = Path(raw) / "audio.wav"
        extract_mono_wav(video, wav)
        with wave.open(str(wav), "rb") as handle:
            rate = handle.getframerate()
            frames = handle.readframes(handle.getnframes())
    samples = np.frombuffer(frames, dtype=np.int16)
    rows = rms_rows_from_samples(samples, rate, hop)
    result = analyze_rms(rows, audible_dbfs=audible_dbfs, min_gap=min_gap, hop=hop)
    if envelope_txt is not None:
        envelope_txt = Path(envelope_txt)
        envelope_txt.parent.mkdir(parents=True, exist_ok=True)
        with envelope_txt.open("w", encoding="utf-8") as handle:
            for stamp, rms_db in rows:
                handle.write(f"{stamp:7.2f}  rms={rms_db:7.2f}\n")
    return {
        "kind": "gap-report",
        "captured_at": _iso_now(),
        "tool": "device_heartbeat_evidence.py",
        "video": str(video),
        "video_sha256": _sha256(video.read_bytes()),
        "video_bytes": video.stat().st_size,
        **result,
    }


# ── 清理清单（只读提示；不自动删） ────────────────────────────────────────────────────

CLEANUP_HINTS = [
    "1) 外观：设置 → 外观 → 跟随系统（若 temp 深色）。",
    "2) 不感兴趣：设置 → 心动模式 → 点「恢复被减少推荐的歌」→ 确认显示「0 首」。",
    "3) 熟悉度：设置 → 心动模式 → 滑杆拖到「约 3 首里 1 首旧」（0.35 档；步进 0.05 无法精确回到 1/3；与默认文案/前 12 首图案一致）。",
    "4) 播放模式：播放页 → 模式按钮点到「列表循环」。",
    "5) 数据：设置 → 数据 → 清空 搜索历史 / 最近播放 / 识曲历史（各点「清空」→「确认清空」）。",
    "6) 播放缓存：设置 → 播放缓存 → 清空播放缓存 → 确认清空。",
    "7) 下载：下载页 → 删掉 prep 下载的 3 首（左滑 → 删除，或编辑批量删除）；保留旧版 688 首不动。",
    "8) 收藏：收藏页 → 取消 prep 多加的收藏（保留 `你比从前快乐`，与 pre 基线一致）。",
    "9) 发现页缓存：`py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json <round>/cleanup/clean-cache.json`。",
    "10) 保留不动：旧版 `Documents/downloads.json`、`Download/*` 既有文件、`Data/HeartbeatState.json`（播放事件是 App 自身行为日志，cleanup 不清；post 只要求 disliked 清空且文件可解析）。",
    "11) 若用过 demo（JZ_DEMO=1）→ 真机用例不涉及；无 demo 清理。",
    "12) 杀 App（`device_kill_app.py`）→ 拍 post 快照（`--snapshot-json .../post/snapshot.json`）。",
    "只读提示：本命令只打印清单，**不连手机、不自动删**、不修改任何文件；以上步骤由操作者走 App 设置或既有工具执行。",
]


# ── 自测（纯函数；不连手机、不写仓库） ─────────────────────────────────────────────────

def _selftest() -> int:
    failures: list[str] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        print(f"  {'PASS' if cond else 'FAIL'} {name}{(' — ' + detail) if detail else ''}")
        if not cond:
            failures.append(name)

    print("device_heartbeat_evidence --selftest")

    # 1) 设置：heartbeatOldShare / playMode / recognizeSeconds / appearance
    settings = summarize_settings(json.dumps({"payload": {
        "playMode": {"kind": "string", "string": "heartbeat"},
        "heartbeatOldShare": {"kind": "double", "double": 0.35},
        "recognizeSeconds": {"kind": "int", "int": 12},
        "appearance": {"kind": "string", "string": "system"},
    }}).encode())
    check("settings-heartbeat-values",
          settings["play_mode"] == "heartbeat" and settings["heartbeat_old_share"] == 0.35
          and settings["recognize_seconds"] == 12 and settings["appearance"] == "system"
          and settings["parse_error"] is None,
          f"play_mode={settings['play_mode']} share={settings['heartbeat_old_share']}")
    corrupt_settings = summarize_settings(b"{not json")
    check("settings-corrupt", corrupt_settings["present"] is True
          and corrupt_settings["parse_error"] is not None
          and corrupt_settings["play_mode"] is None)

    # 2) HeartbeatState：信封 + Date 数字解码 + events/dislikes
    def event(track_id: str, title: str, artist: str, started: float, listened: float, completed: bool) -> dict:
        return {"track": {"id": track_id, "title": title, "artists": [artist], "album": "",
                          "duration": 240.0, "coverURL": None, "platform": "qq"},
                "startedAt": started, "listenedSeconds": listened, "completed": completed}

    state_payload = {
        "events": [event("qq_a", "晴天", "周杰伦", 788918400.0, 241.5, True),
                   event("qq_b", "十年", "陈奕迅", 788919000.0, 42.0, False)],
        "dislikedSongs": ["qq_b", "qq_c"],
        "dislikedArtists": ["陈奕迅", "薛之谦"],
    }
    state_raw = json.dumps({"schema": 1, "savedAt": 788919100.0, "payload": state_payload}).encode()
    hb = summarize_heartbeat(state_raw)
    check("heartbeat-envelope-counts",
          hb["present"] is True and hb["events_count"] == 2 and hb["disliked_songs_count"] == 2
          and hb["disliked_artists_count"] == 2 and hb["parse_error"] is None,
          f"events={hb['events_count']} songs={hb['disliked_songs_count']} artists={hb['disliked_artists_count']}")
    check("heartbeat-event-fields",
          hb["events"][0]["title"] == "晴天" and hb["events"][0]["track_id"] == "qq_a"
          and hb["events"][0]["completed"] is True and hb["events"][1]["completed"] is False
          and hb["events"][0]["started_at"] == "2026-01-01T00:00:00+00:00",
          f"started_at={hb['events'][0]['started_at']} completed={hb['events_completed_count']}/{hb['events_incomplete_count']}")
    hb_missing = summarize_heartbeat(None)
    check("heartbeat-missing-explicit",
          hb_missing["present"] is False and hb_missing["events_count"] == 0
          and hb_missing["disliked_songs_count"] == 0 and hb_missing["parse_error"] is None)
    hb_corrupt = summarize_heartbeat(b"{oops")
    check("heartbeat-corrupt", hb_corrupt["present"] is True
          and hb_corrupt["events_count"] is None and hb_corrupt["parse_error"] is not None)
    hb_pull_fail = summarize_heartbeat(None, read_error="pull-failed")
    check("heartbeat-pull-failed-not-silent", hb_pull_fail["present"] is False
          and hb_pull_fail["events_count"] is None and hb_pull_fail["parse_error"] == "pull-failed")
    hb_bad_shape = summarize_heartbeat(json.dumps({"payload": {"events": "nope"}}).encode())
    check("heartbeat-bad-shape", hb_bad_shape["events_count"] is None
          and hb_bad_shape["parse_error"] == "events-not-list")
    # 真实容器形状：TrackID 是 {"platform","raw"} 对象 → 归一成 platform_raw（与诊断 track= 同口径）
    dict_state = summarize_heartbeat(json.dumps({"payload": {
        "events": [{"track": {"id": {"platform": "qq", "raw": "0039MnYb0qxYhV"}, "title": "晴天",
                               "artists": ["周杰伦"]}, "startedAt": 788918400.0,
                    "listenedSeconds": 200.0, "completed": True}],
        "dislikedSongs": [{"platform": "qq", "raw": "abc"}], "dislikedArtists": []}}).encode())
    check("trackid-dict-normalized",
          dict_state["events"][0]["track_id"] == "qq_0039MnYb0qxYhV"
          and dict_state["disliked_songs"] == ["qq_abc"],
          f"track_id={dict_state['events'][0]['track_id']} disliked={dict_state['disliked_songs']}")
    dict_fav = summarize_favorites(json.dumps({"payload": [
        {"track": {"id": {"platform": "kuwo", "raw": "493526477"}, "title": "晴天 (伴奏)",
                   "artists": ["周杰伦"]}, "addedAt": 788918400.0}]}).encode())
    check("favorites-trackid-dict-normalized",
          dict_fav["items"][0]["id"] == "kuwo_493526477")

    # 3) 收藏 / 下载 / 搜索 / 最近 / 导入 / 断点快照
    favs = summarize_favorites(json.dumps({"payload": [
        {"track": {"id": "qq_f1", "title": "你比从前快乐", "artists": ["程小实"]}, "addedAt": 788918400.0},
        {"track": {"id": "qq_f2", "title": "晴天", "artists": ["周杰伦"]}, "addedAt": 788919000.0},
    ]}).encode())
    check("favorites-items-titles",
          favs["count"] == 2 and favs["titles"] == ["你比从前快乐", "晴天"]
          and favs["items"][0]["id"] == "qq_f1" and favs["items"][0]["added_at"] is not None)
    downloads = summarize_downloads(json.dumps({"payload": [
        {"id": "d1", "displayTrack": {"id": "qq_d1", "title": "晴天", "artists": ["周杰伦"]},
         "status": "completed", "createdAt": 788918400.0, "finishedAt": 788918500.0, "fileName": "a.m4a"},
        {"id": "d2", "displayTrack": {"id": "qq_d2", "title": "十年", "artists": ["陈奕迅"]},
         "status": "completed", "createdAt": 788918600.0, "finishedAt": 788918700.0, "fileName": "b.m4a"},
        {"id": "d3", "song": {"platform": "qq", "platformID": "s3", "name": "演员", "singer": "薛之谦"},
         "status": "failed", "createdAt": 788918800.0, "fileName": ""},
    ]}).encode())
    check("downloads-completed-and-fallback-title",
          downloads["count"] == 3 and downloads["completed_count"] == 2
          and downloads["completed_titles"] == ["晴天", "十年"]
          and downloads["items"][2]["title"] == "演员" and downloads["items"][2]["status"] == "failed",
          f"completed={downloads['completed_titles']}")
    search = summarize_search(json.dumps({"payload": [
        {"keyword": "晴天", "recordedAt": 788918400.0}, {"keyword": "钢琴", "recordedAt": 788919000.0},
    ]}).encode())
    check("search-modern-and-legacy",
          search["count"] == 2 and search["keywords"] == ["晴天", "钢琴"]
          and search["items"][0]["recorded_at"] is not None
          and summarize_search(json.dumps({"payload": ["旧词"]}).encode())["keywords"] == ["旧词"])
    recent = summarize_recent(json.dumps({"payload": [
        {"id": "qq_r1", "title": "晴天", "artists": ["周杰伦"]},
    ]}).encode())
    check("recent-titles-items", recent["count"] == 1 and recent["titles"] == ["晴天"]
          and recent["items"][0]["id"] == "qq_r1")
    imports = summarize_imports(None)
    check("imports-absent-empty", imports["present"] is False and imports["count"] == 0
          and imports["song_count"] == 0)
    playback = summarize_playback_snapshot(json.dumps({"payload": {
        "items": [{"id": "qq_1", "title": "你比从前快乐", "artists": ["程小实"]},
                  {"id": "qq_2", "title": "晴天", "artists": ["周杰伦"]},
                  {"id": "qq_3", "title": "十年", "artists": ["陈奕迅"]}],
        "origin": "favorites", "index": 2, "position": 240.0, "duration": 240.0,
        "mode": "heartbeat", "savedAt": 788919000.0, "completedNaturally": False,
    }}).encode())
    check("playback-snapshot-shape",
          playback["mode"] == "heartbeat" and playback["origin"] == "favorites"
          and playback["index"] == 2 and playback["item_count"] == 3
          and playback["titles"] == ["你比从前快乐", "晴天", "十年"] and playback["parse_error"] is None,
          f"index={playback['index']} items={playback['item_count']}")

    # 4) 诊断 OCR：多屏拼接去重 + 事件计数（含重叠屏、冷启动 on/off、fallback、dislike/restore）
    def pick_line(clock: str, channel: str, reason: str, score: str, track: str) -> str:
        return f"{clock} [info] heartbeat.pick:channel={channel},reason={reason},score={score},track={track}\n"

    screen_a = (
        "23:10:01 [info] heartbeat.mode:on\n"
        "23:10:03 [info] heartbeat.plan:start\n"
        "23:10:04 [info] heartbeat.coldstart:off\n"
        + pick_line("23:10:04", "recall", "artist", "71.23", "qq_aaa")
        + "23:10:05 [info] heartbeat.prefetch:ok\n"
        + pick_line("23:10:05", "recall", "explore", "60.00", "qq_bbb")
        + "23:10:05 [info] heartbeat.plan:done\n"
    )
    screen_b = (
        # 与 screen_a 末尾重叠 2 条（prefetch:ok 不重叠；pick qq_bbb + plan:done 重叠）
        "23:10:05 [info] heartbeat.prefetch:ok\n"
        + pick_line("23:10:05", "recall", "explore", "60.00", "qq_bbb")
        + "23:10:05 [info] heartbeat.plan:done\n"
        + pick_line("23:10:12", "oldLove", "download", "88.10", "qq_ccc")
        + pick_line("23:10:12", "oldLove", "favorite", "84.50", "qq_ddd")
        + "23:10:13 [info] heartbeat.fallback:end\n"
    )
    parsed = parse_diag_texts([screen_a, screen_b])
    # >6 条重叠（整屏重复/大段歌词）：重叠上限不能固定 6 条，否则同一屏会被反复计入。
    wide_a = ("23:40:01 [info] heartbeat.mode:on\n"
              "23:40:02 [info] heartbeat.coldstart:off\n"
              "23:40:03 [info] heartbeat.plan:start\n"
              "23:40:04 [info] heartbeat.coldstart:off\n"
              "23:40:05 [info] heartbeat.plan:done\n"
              "23:40:06 [info] heartbeat.coldstart:off\n"
              "23:40:07 [info] heartbeat.plan:start\n"
              + pick_line("23:40:08", "recall", "artist", "50.00", "qq_w1")
              + "23:40:09 [info] heartbeat.plan:done\n")
    wide_b = wide_a + pick_line("23:40:10", "oldLove", "download", "60.00", "qq_w2")
    wide = parse_diag_texts([wide_a, wide_b])
    # 重叠屏/屏边截断：同一 pick 的完整条重复两次 + 一条缺 track 的残缺条 → 只算 1 条；
    # 同时间另一条完整 pick（oldLove）不能被误去重。
    dedup_text = (
        "23:50:01 [info] heartbeat.coldstart:off\n"
        + pick_line("23:50:01", "recall", "artist", "71.00", "qq_dup")
        + pick_line("23:50:01", "recall", "artist", "71.00", "qq_dup")
        + "23:50:02 [info] heartbeat.pick:channel=oldLove,reason=download\n"
        + pick_line("23:50:02", "oldLove", "download", "88.00", "qq_old")
    )
    dedup = parse_diag_texts([dedup_text])
    check("diag-stitch-dedupe", parsed["picks_total"] == 4 and parsed["entries"] >= 8
          and wide["picks_total"] == 2 and wide["entries"] == 10
          and dedup["picks_total"] == 2 and dedup["pick_counts"].get("oldLove") == 1,
          f"picks={parsed['picks_total']} entries={parsed['entries']} wide={wide['picks_total']}/{wide['entries']} dedup={dedup['picks_total']}")
    check("diag-pick-counts",
          parsed["pick_counts"].get("recall") == 2 and parsed["pick_counts"].get("oldLove") == 2
          and parsed["reason_counts"].get("download") == 1,
          f"channels={parsed['pick_counts']} reasons={parsed['reason_counts']}")
    check("diag-tracks-picked",
          [pick["track"] for pick in parsed["picks"]] == ["qq_aaa", "qq_bbb", "qq_ccc", "qq_ddd"],
          str([pick["track"] for pick in parsed["picks"]]))
    check("diag-other-events",
          parsed["fallbacks"]["end"] == 1 and parsed["fallback_total"] == 1
          and parsed["coldstart"]["off"] == 1 and parsed["mode"]["on"] == 1
          and parsed["plan"] == {"start": 1, "done": 1, "empty": 0}
          and parsed["prefetch"] == {"ok": 1, "failed": 0},
          f"fallbacks={parsed['fallbacks']} coldstart={parsed['coldstart']}")
    cold_screen = (
        "23:20:01 [info] heartbeat.mode:on\n"
        "23:20:03 [info] heartbeat.coldstart:on\n"
        + pick_line("23:20:03", "hot", "hot", "100.00", "kuwo_h1")
        + "23:20:03 [info] heartbeat.coldstart:on\n"
        + pick_line("23:20:03", "hot", "hot", "99.00", "kuwo_h2")
        + "23:20:15 [info] heartbeat.coldstart:off\n"
        + pick_line("23:20:15", "recall", "artist", "72.00", "qq_r1")
        + "23:20:30 [info] heartbeat.dislike:track=qq_r1\n"
        + "23:20:31 [info] heartbeat.restore:count=3\n"
        + "23:20:32 [info] heartbeat.fallback:list\n"
        + "23:20:32 [info] heartbeat.fallback:none\n"
    )
    cold = parse_diag_texts([cold_screen])
    check("diag-coldstart-and-dislike",
          cold["coldstart"] == {"on": 2, "off": 1} and cold["dislike"] == 1
          and cold["restore"]["count_total"] == 3 and cold["fallbacks"]["list"] == 1
          and cold["fallbacks"]["none"] == 1,
          f"coldstart={cold['coldstart']} dislike={cold['dislike']} restore={cold['restore']}")
    # OCR 噪声/无时间戳：不崩，能捡到多少算多少（缺字段 channel=unknown 计入总数不崩）
    noisy = parse_diag_texts(["［info］heartbeat.pick:channel=recall,reason=explore",
                              "23:30:00 ［warning］ heartbeat.plan:empty",
                              "发现 收藏 识曲 下载 设置"])
    check("diag-noise-tolerant",
          noisy["picks_total"] == 1 and noisy["picks"][0]["channel"] == "recall"
          and noisy["plan"]["empty"] == 1 and noisy["picks"][0]["track"] is None,
          f"picks={noisy['picks']} plan={noisy['plan']}")

    # 5) gap 分析（合成 RMS 序列：段间静音 0.5 / 2.0 / 0.3(合并) / 10.2）
    def feed(rows: list[tuple[float, float]], segments: list[tuple[float, float]],
             level: float = -20.0, total: float = 0.0) -> list[tuple[float, float]]:
        rows = []
        hop = 0.1
        count = int(round(total / hop))
        for index in range(count):
            t = round(index * hop, 3)
            on = any(start <= t < end for start, end in segments)
            rows.append((t, level if on else -90.0))
        return rows

    rows = feed([], [(0.0, 5.0), (5.5, 10.0), (12.0, 17.0), (17.3, 22.0), (32.2, 37.0)], total=37.0)
    gap = analyze_rms(rows, audible_dbfs=-55.0, min_gap=0.4, hop=0.1)
    durations = [item["duration"] for item in gap["gaps"]]
    check("gap-durations", gap["ok"] is True and gap["audible_segments"] == 4
          and durations == [0.5, 2.0, 10.2] and gap["max_gap_seconds"] == 10.2,
          f"segments={gap['audible_segments']} gaps={durations} max={gap['max_gap_seconds']}")
    # 0.3s 曲内停顿被合并进有声段（算有声）；0.5/2.0/10.2 为 gap
    check("gap-audible-total", abs(gap["audible_total_seconds"] - 24.3) < 0.21,
          f"total={gap['audible_total_seconds']}")
    quiet = analyze_rms([(round(i * 0.1, 3), -90.0) for i in range(50)])
    check("gap-all-silent", quiet["ok"] is True and quiet["audible_segments"] == 0
          and quiet["gaps_count"] == 0 and quiet["max_gap_seconds"] is None)
    blank = analyze_rms([])
    check("gap-empty-series", blank["ok"] is False and blank["gaps_count"] == 0)
    # 正常路径 6 首：5 个 gap 全部 ≤2s；降级：一个 gap 10.2s
    normal = analyze_rms(feed([], [(0, 60), (60.8, 120), (121.2, 180), (181.5, 240),
                                   (240.4, 300), (301.2, 360)], total=361.0))
    check("gap-normal-six-tracks",
          normal["gaps_count"] == 5 and normal["audible_segments"] == 6
          and normal["max_gap_seconds"] is not None and normal["max_gap_seconds"] <= 2.0,
          f"gaps={[g['duration'] for g in normal['gaps']]} max={normal['max_gap_seconds']}")
    slow = analyze_rms(feed([], [(0, 60), (60.8, 120), (130.4, 190)], total=191.0))
    check("gap-degraded-detected",
          slow["gaps_count"] == 2 and slow["max_gap_seconds"] == 10.4
          and slow["max_gap_seconds"] > 2.0 and slow["max_gap_seconds"] <= 10.0 + 0.5,
          f"max={slow['max_gap_seconds']}")

    # 6) 清理提示只读（文本含关键步骤，不自动删）
    hints = "\n".join(CLEANUP_HINTS)
    check("cleanup-hints-readonly",
          "恢复被减少推荐的歌" in hints and "清空播放缓存" in hints
          and "clean-cache" in hints and "不自动删" in hints)
    print(f"selftest: {'OK' if not failures else 'FAIL'}（{len(failures)} 项失败）")
    return 0 if not failures else 1


# ── CLI ─────────────────────────────────────────────────────────────────────────────

def _write(path: str, payload) -> None:
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}")


def _load_shots(raw: str) -> list[Path]:
    return [Path(part.strip()) for part in raw.split(",") if part.strip()]


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.snapshot_json:
            _write(args.snapshot_json, await snapshot(svc))
        if args.audio_scan_json:
            _write(args.audio_scan_json, await audio_scan_only(svc))
        return 0
    finally:
        await svc.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="M7-S2 心动真机只读取证 + 录屏/诊断后处理")
    parser.add_argument("--snapshot-json", help="完整快照：设置/心动状态/收藏/下载/搜索/最近/识曲/导入/断点/旧版/音频/缓存")
    parser.add_argument("--audio-scan-json", help="只跑音频文件扫描 + 旧版摘要")
    parser.add_argument("--diag-ocr-json", help="播放诊断截图 OCR → heartbeat.* 计数（不连手机）")
    parser.add_argument("--shots", default="", help="诊断截图路径，逗号分隔（按从上到下的滚动顺序）")
    parser.add_argument("--diag-text-json", help="播放诊断「复制全部」精确文本 → heartbeat.* 计数（不连手机）")
    parser.add_argument("--diag-text", default="", help="与 --diag-text-json 配套：剪贴板文本文件路径")
    parser.add_argument("--gap-json", help="录屏音频能量 gap 报告（h5 锁屏连听；不连手机）")
    parser.add_argument("--video", default="", help="h5 录屏 .mov/.mp4 路径")
    parser.add_argument("--envelope-txt", default="", help="可选：逐行写 RMS 包络（0.1s）供复核")
    parser.add_argument("--audible-dbfs", type=float, default=-55.0, help="有声阈值 dBFS（默认 -55）")
    parser.add_argument("--min-gap", type=float, default=0.4, help="计为曲间 gap 的最短静音秒数（默认 0.4）")
    parser.add_argument("--hop", type=float, default=0.1, help="RMS 窗口秒数（默认 0.1）")
    parser.add_argument("--cleanup", action="store_true", help="只读打印清理清单（不连手机、不删任何东西）")
    parser.add_argument("--cleanup-json", help="把清理清单写成 JSON（只读提示）")
    parser.add_argument("--selftest", action="store_true", help="纯函数自测（不连手机）")
    args = parser.parse_args()

    if args.selftest:
        return _selftest()

    if args.cleanup or args.cleanup_json:
        payload = {"kind": "cleanup-hints", "captured_at": _iso_now(),
                   "readonly": True, "steps": CLEANUP_HINTS,
                   "note": "只读提示：不连手机、不自动删；清理走 App 设置 / device_discover_evidence.py --clean-cache"}
        if args.cleanup_json:
            _write(args.cleanup_json, payload)
        else:
            for line in CLEANUP_HINTS:
                print(line)
        return 0

    if args.diag_text_json:
        if not args.diag_text:
            print("--diag-text-json 需要 --diag-text <复制全部文本>", file=sys.stderr)
            return 2
        copy_path = Path(args.diag_text)
        if not copy_path.is_file():
            print(f"✘ 诊断复制文本缺失：{copy_path}", file=sys.stderr)
            return 2
        text = copy_path.read_text(encoding="utf-8")
        payload = parse_diag_texts([text])
        # App「复制全部」按内部最早→最新顺序输出；证据侧所有 diag（截图 OCR）约定 picks 为
        # 「新→旧」并在 device_heartbeat_entry 里 reversed 成时间顺序。这里统一成同一口径，
        # 否则 h4a 等按 picks[:6] 取“前 6 已播”的判据会取到最新 6 条（顺序反了）。
        payload["picks"] = list(reversed(payload["picks"]))
        payload["picks_order"] = ("clipboard(复制全部，App 内部 oldest→newest) → 规范化为 "
                                  "newest→oldest（与截图 OCR 口径一致；证据侧再翻成时间顺序）")
        payload["shots"] = []
        payload["missing_shots"] = []
        payload["source"] = "clipboard(播放诊断·复制全部，精确文本)"
        payload["copy_text_file"] = str(copy_path)
        payload["copy_text_chars"] = len(text)
        _write(args.diag_text_json, payload)
        print(f"  picks_total={payload['picks_total']} pick_counts={payload['pick_counts']} "
              f"fallbacks={payload['fallbacks']} coldstart={payload['coldstart']}")
        return 0

    if args.diag_ocr_json:
        shots = _load_shots(args.shots)
        if not shots:
            print("--diag-ocr-json 需要 --shots a.png,b.png,...", file=sys.stderr)
            return 2
        import mtc_probe

        texts: list[str] = []
        missing: list[str] = []
        for shot in shots:
            if not shot.is_file():
                missing.append(str(shot))
                continue
            items = mtc_probe.ocr_items(shot)
            ordered = sorted(items, key=lambda it: (it["center"][1], it["center"][0]))
            texts.append("\n".join(item["text"] for item in ordered))
        if missing or not texts:
            print(f"✘ 诊断截图缺失/为空：{missing}", file=sys.stderr)
            return 2
        payload = parse_diag_texts(texts)
        payload["shots"] = [str(shot) for shot in shots]
        payload["missing_shots"] = missing
        payload["source"] = "mtc_probe.ocr_items（有序拼接）"
        _write(args.diag_ocr_json, payload)
        print(f"  picks_total={payload['picks_total']} pick_counts={payload['pick_counts']} "
              f"fallbacks={payload['fallbacks']} coldstart={payload['coldstart']}")
        return 0

    if args.gap_json:
        if not args.video:
            print("--gap-json 需要 --video <录屏>", file=sys.stderr)
            return 2
        try:
            payload = gap_report(Path(args.video), audible_dbfs=args.audible_dbfs,
                                 min_gap=args.min_gap, hop=args.hop,
                                 envelope_txt=Path(args.envelope_txt) if args.envelope_txt else None)
        except (FileNotFoundError, RuntimeError) as exc:
            print(f"✘ {exc}", file=sys.stderr)
            return 2
        _write(args.gap_json, payload)
        print(f"  gaps={payload['gaps_count']} max_gap={payload['max_gap_seconds']} "
              f"segments={payload['audible_segments']} audible_total={payload['audible_total_seconds']}s")
        return 0

    if not (args.snapshot_json or args.audio_scan_json):
        parser.print_help()
        return 2
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
