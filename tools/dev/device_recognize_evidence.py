#!/usr/bin/env python3
"""M7-S1 识曲真机走查的只读取证（HouseArrest；不写设备、不联网、不跑真机）。

给 `evidence_v3.device_recognize_entry` 提供机器事实：
- `--snapshot-json`：设置（recognizeSeconds/appearance 等）、识曲历史、搜索历史、收藏、最近播放、
  旧版 `downloads.json`/`Download/Music` 摘要、**音频文件扫描**（证明录音不落盘）、缓存摘要；
- `--audio-scan-json`：只跑音频文件扫描（单独留证/复核用）；
- `--ui-diff-json`：两张截图的区域差分（r7 的 MiniPlayer 播放/暂停图标态：OCR 认不出图标，
  用图标区像素变化 + 截图人工核对）；
- `--selftest`：纯函数自测（不连手机）。

只读保证：只调用 `listdir` / `stat` / `pull`，**不写、不删、不改名**设备上的任何文件。

音频扫描口径（NFR-PRIV-002 / FR-REC-002：采集 PCM 只在内存、录音不落盘）：
- 扫描根：`/Documents`、`/tmp`、`/Library/Caches`（递归，深度 ≤6）。
- 已知合法音频目录（**不是识曲录音**）从「意外音频」里排除，并单列 `known_audio`：
  `Documents/Download/Music`（下载/导入）、`Documents/Music`（旧版）、`Documents/Cache/ImportStaging`
  （导入暂存）、`Library/Caches/Media`（播放缓存；播放后会增长，是正常缓存不是录音）、
  `Library/Caches/Heartbeat` 与 `Library/Caches/SleepSounds`（旧版 v2 心动/助眠遗留缓存；
  容器内 mtime 2026-11-25 / 2026-12-12，早于 v3 识曲代码，非识曲录音）。
- 已知缓存/数据目录跳过递归：`Library/Caches/{Discover,Images,com.jz.musichelper}`、
  `Documents/{Data,诊断,Diagnostics,.Trash,Cache/Audio,Cache/Cover,Cache/Lyrics,Download/Cover,Download/Lyrics}`。
- 音频扩展名：`.pcm/.wav/.caf/.m4a/.mp3/.flac/.aac/.aif/.aiff/.opus/.ogg/.ape`。
- 录音专属扩展名（`.pcm/.caf/.aif/.aiff`）：即使出现在已知合法音频目录里也单列
  `recording_only_in_known`（用户曲库不会有；播放缓存容器也不会写这些）。
- `audio_files.present` = 是否存在**意外音频**（显式布尔，不靠 dict 真值）；读失败写 `scan_errors`，不静默。
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import inspect
import json
import sys
import tempfile
from datetime import date, datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from device_settings_evidence import (  # noqa: E402
    favorite_titles,
    flatten_settings,
    track_titles,
)

BUNDLE = "com.jz.musichelper"

# 音频 / 录音扩展名（小写，带点）
AUDIO_EXTENSIONS = (".pcm", ".wav", ".caf", ".m4a", ".mp3", ".flac", ".aac",
                    ".aif", ".aiff", ".opus", ".ogg", ".ape")
RECORDING_ONLY_EXTENSIONS = (".pcm", ".caf", ".aif", ".aiff")

# 扫描根（HouseArrest 容器根 = App 容器根；与 device_discover_evidence 访问 /Library/Caches 同口径）
SCAN_ROOTS = ("/Documents", "/tmp", "/Library/Caches")
# 已知合法音频目录（从意外音频里排除；单列 known_audio）
# legacy_heartbeat_cache / legacy_sleep_cache：旧版 v2 集成遗留的「心动/助眠」缓存
# （容器内 mtime 2026-11-25 / 2026-12-12，早于 v3 识曲代码；不是识曲录音）。
KNOWN_AUDIO_DIRS = {
    "download_music": "/Documents/Download/Music",
    "legacy_music": "/Documents/Music",
    "import_staging": "/Documents/Cache/ImportStaging",
    "playback_cache_media": "/Library/Caches/Media",
    "legacy_heartbeat_cache": "/Library/Caches/Heartbeat",
    "legacy_sleep_cache": "/Library/Caches/SleepSounds",
}
# 已知非录音目录/缓存：跳过递归（不当作「意外音频」来源；也不当录音扫描盲区，见 known_audio 单列）
EXCLUDED_PREFIXES = (
    "/Documents/Download/Music",
    "/Documents/Download/Cover",
    "/Documents/Download/Lyrics",
    "/Documents/Music",
    "/Documents/Cache/Audio",
    "/Documents/Cache/Cover",
    "/Documents/Cache/Lyrics",
    "/Documents/Cache/ImportStaging",
    "/Documents/Data",
    "/Documents/诊断",
    "/Documents/Diagnostics",
    "/Documents/.Trash",
    "/Library/Caches/Media",
    "/Library/Caches/Heartbeat",
    "/Library/Caches/SleepSounds",
    "/Library/Caches/Discover",
    "/Library/Caches/Images",
    f"/Library/Caches/{BUNDLE}",
)
MAX_SCAN_DEPTH = 6
MAX_SCAN_FILES = 5000
MAX_UNEXPECTED_ROWS = 200


def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


async def _call(value):
    if inspect.isawaitable(value):
        return await value
    return value


async def pull_bytes(svc, absolute_path: str) -> bytes | None:
    dst = Path(tempfile.gettempdir()) / ("rec_ev_" + hashlib.sha1(absolute_path.encode()).hexdigest())
    try:
        await svc.pull(absolute_path, str(dst))
        return dst.read_bytes()
    except Exception:
        return None
    finally:
        try:
            dst.unlink()
        except OSError:
            pass


async def listdir(svc, absolute_path: str) -> list[str] | None:
    try:
        names = await _call(svc.listdir(absolute_path))
        return sorted(str(n) for n in names)
    except Exception:
        return None


def _decode_payload(raw: bytes | None) -> tuple[object | None, str | None]:
    """解 JSON 信封（`{"schema":…,"savedAt":…,"payload":…}`）或裸 payload；解析失败返回错误字符串。"""
    if raw is None:
        return None, None
    try:
        obj = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        return None, f"json: {exc}"
    if isinstance(obj, dict) and "payload" in obj:
        return obj["payload"], None
    return obj, None


def _track_items(payload) -> list[dict]:
    """DisplayedTrack / FavoriteEntry 列表摘要（id/title/artists/album/duration/platform）。"""
    out: list[dict] = []
    for item in payload or []:
        if not isinstance(item, dict):
            continue
        track = item.get("track") if isinstance(item.get("track"), dict) else item
        artists = track.get("artists")
        out.append({
            "id": str(track.get("id", "")),
            "title": str(track.get("title", "")),
            "artists": [str(a) for a in artists] if isinstance(artists, list) else [],
            "album": str(track.get("album", "")),
            "duration": track.get("duration"),
            "platform": track.get("platform"),
        })
    return out


def summarize_settings(raw: bytes | None, read_error: str | None = None) -> dict:
    base = {
        "present": raw is not None,
        "exists": raw is not None,
        "path": "Data/Settings.json",
        "raw_bytes": None if raw is None else len(raw),
        "raw_sha256": None if raw is None else _sha256(raw),
    }
    if raw is None:
        return {**base, "values": {}, "recognize_seconds": None, "appearance": None,
                "parse_error": read_error}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, dict):
        err = "payload-not-object"
    values = flatten_settings(payload) if err is None else {}
    return {
        **base,
        "values": values,
        "recognize_seconds": values.get("recognizeSeconds"),
        "appearance": values.get("appearance"),
        "parse_error": err,
    }


def _section_base(raw: bytes | None, path: str) -> dict:
    return {
        "present": raw is not None,
        "exists": raw is not None,
        "path": path,
        "raw_bytes": None if raw is None else len(raw),
        "sha256": None if raw is None else _sha256(raw),
    }


def summarize_track_section(raw: bytes | None, path: str, read_error: str | None = None) -> dict:
    base = _section_base(raw, path)
    if raw is None:
        if read_error:
            # 文件存在但拉取失败：不静默；present=false + parse_error 显式记因（count=None 不可当 0）
            return {**base, "count": None, "titles": [], "items": [], "parse_error": read_error}
        return {**base, "count": 0, "titles": [], "items": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "titles": [], "items": [], "parse_error": err}
    return {
        **base,
        "count": len(payload),
        "titles": track_titles(payload),
        "items": _track_items(payload),
        "parse_error": None,
    }


def summarize_search_section(raw: bytes | None, read_error: str | None = None) -> dict:
    base = _section_base(raw, "Data/SearchHistory.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "keywords": [], "parse_error": read_error}
        return {**base, "count": 0, "keywords": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "keywords": [], "parse_error": err}
    return {
        **base,
        "count": len(payload),
        "keywords": [str(item) for item in payload],
        "parse_error": None,
    }


def summarize_favorites_section(raw: bytes | None, read_error: str | None = None) -> dict:
    base = _section_base(raw, "Data/Favorites.json")
    if raw is None:
        if read_error:
            return {**base, "count": None, "titles": [], "parse_error": read_error}
        return {**base, "count": 0, "titles": [], "parse_error": None}
    payload, err = _decode_payload(raw)
    if err is None and not isinstance(payload, list):
        err = "payload-not-list"
    if err is not None:
        return {**base, "count": None, "titles": [], "parse_error": err}
    return {
        **base,
        "count": len(payload),
        "titles": favorite_titles(payload),
        "parse_error": None,
    }


async def legacy_section(svc) -> dict:
    raw = await pull_bytes(svc, "/Documents/downloads.json")
    counts: dict[str, int | None] = {}
    for name in ("Download/Music", "Download/Cover", "Download/Lyrics"):
        listing = await listdir(svc, "/Documents/" + name)
        counts[name] = None if listing is None else len(listing)
    legacy_count = None
    parse_error = None
    if raw is not None:
        try:
            payload = json.loads(raw.decode("utf-8"))
            legacy_count = len(payload) if isinstance(payload, list) else None
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            parse_error = f"json: {exc}"
    elif "downloads.json" in (await listdir(svc, "/Documents") or []):
        parse_error = "pull-failed"  # 文件在但拉取失败：不静默当「没有旧版数据」
    return {
        "downloads_present": raw is not None,
        "downloads_bytes": None if raw is None else len(raw),
        "downloads_sha256": None if raw is None else _sha256(raw),
        "legacy_record_count": legacy_count,
        "file_counts": counts,
        "parse_error": parse_error,
    }


def _is_excluded(path: str) -> bool:
    for prefix in EXCLUDED_PREFIXES:
        if path == prefix or path.startswith(prefix + "/"):
            return True
    return False


def _is_under_known_audio(path: str) -> bool:
    for prefix in KNOWN_AUDIO_DIRS.values():
        if path == prefix or path.startswith(prefix + "/"):
            return True
    return False


async def _known_audio_section(svc) -> tuple[dict, list[dict], list[dict]]:
    """已知合法音频目录：计数 + 录音专属扩展名单列；返回 (known_audio, recording_only, scan_errors)。"""
    known: dict = {}
    recording_only: list[dict] = []
    errors: list[dict] = []
    for key, path in KNOWN_AUDIO_DIRS.items():
        listing = await listdir(svc, path)
        names = listing or []
        audio_names = [n for n in names if Path(n).suffix.lower() in AUDIO_EXTENSIONS]
        ext_hist: dict[str, int] = {}
        for name in audio_names:
            ext = Path(name).suffix.lower()
            ext_hist[ext] = ext_hist.get(ext, 0) + 1
        for name in names:
            ext = Path(name).suffix.lower()
            if ext in RECORDING_ONLY_EXTENSIONS:
                recording_only.append({"path": f"{path}/{name}", "ext": ext})
        entry = {
            "path": path,
            "present": listing is not None,
            "readable": listing is not None,
            "count": None if listing is None else len(names),
            "audio_count": None if listing is None else len(audio_names),
        }
        if key == "playback_cache_media":
            entry["extensions"] = dict(sorted(ext_hist.items()))
        known[key] = entry
    return known, recording_only, errors


async def scan_audio(svc) -> dict:
    """扫描 `/Documents`、`/tmp`、`/Library/Caches` 下的意外音频 + 已知合法音频目录摘要。"""
    unexpected: list[dict] = []
    scan_errors: list[dict] = []
    scanned_files = 0
    truncated = False
    dirs_visited = 0

    async def walk(root: str, depth: int) -> None:
        nonlocal scanned_files, truncated, dirs_visited
        dirs_visited += 1
        listing = await listdir(svc, root)
        if listing is None:
            scan_errors.append({"root": root, "error": "listdir-failed"})
            return
        for name in listing:
            path = f"{root}/{name}"
            if _is_excluded(path):
                continue
            if scanned_files >= MAX_SCAN_FILES:
                truncated = True
                scan_errors.append({"root": root, "error": f"scan-cap-{MAX_SCAN_FILES}"})
                return
            try:
                stat = await _call(svc.stat(path))
            except Exception as exc:  # noqa: BLE001 - 只读探针：把失败写进证据，不伪造
                scan_errors.append({"path": path, "error": f"stat: {exc}"})
                continue
            if stat.get("st_ifmt") == "S_IFDIR":
                if depth + 1 > MAX_SCAN_DEPTH:
                    scan_errors.append({"path": path, "error": f"depth-cap-{MAX_SCAN_DEPTH}"})
                    continue
                await walk(path, depth + 1)
                continue
            scanned_files += 1
            ext = Path(name).suffix.lower()
            if ext not in AUDIO_EXTENSIONS:
                continue
            if len(unexpected) < MAX_UNEXPECTED_ROWS:
                unexpected.append({"path": path, "bytes": int(stat.get("st_size") or 0), "ext": ext})
            else:
                truncated = True

    for root in SCAN_ROOTS:
        await walk(root, 0)

    known, recording_only, known_errors = await _known_audio_section(svc)
    scan_errors.extend(known_errors)
    return {
        "extensions": list(AUDIO_EXTENSIONS),
        "recording_only_extensions": list(RECORDING_ONLY_EXTENSIONS),
        "scanned_roots": list(SCAN_ROOTS),
        "excluded_prefixes": list(EXCLUDED_PREFIXES),
        "scan_errors": scan_errors,
        "unexpected": unexpected,
        "unexpected_count": len(unexpected) + (1 if truncated else 0),
        "present": bool(unexpected),
        "truncated": truncated,
        "recording_only_in_known": recording_only,
        "known_audio": known,
        "scanned_files": scanned_files,
        "dirs_visited": dirs_visited,
    }


async def caches_section(svc) -> dict:
    out: dict = {}
    for key, path in (("discover", "/Library/Caches/Discover"),
                      ("images", "/Library/Caches/Images"),
                      ("media", "/Library/Caches/Media")):
        listing = await listdir(svc, path)
        out[key] = {"path": path, "present": bool(listing), "file_count": len(listing or [])}
    url_dir = f"/Library/Caches/{BUNDLE}"
    url_names = await listdir(svc, url_dir) or []
    db_files = [n for n in url_names if n == "Cache.db" or n.startswith("Cache.db-")]
    data_names = await listdir(svc, url_dir + "/fsCachedData") or []
    out["url_cache"] = {
        "path": url_dir,
        "present": bool(db_files or data_names),
        "db_files": db_files,
        "data_file_count": len(data_names),
    }
    return out


async def snapshot(svc) -> dict:
    data_listing = await listdir(svc, "/Documents/Data") or []

    def read_error(name: str, raw: bytes | None) -> str | None:
        """文件在 Data/ 清单里但 pull 失败 → 显式 `pull-failed`（不静默当「不存在」）。"""
        return "pull-failed" if raw is None and name in data_listing else None

    settings_raw = await pull_bytes(svc, "/Documents/Data/Settings.json")
    recognize_raw = await pull_bytes(svc, "/Documents/Data/RecognizeHistory.json")
    favorites_raw = await pull_bytes(svc, "/Documents/Data/Favorites.json")
    recent_raw = await pull_bytes(svc, "/Documents/Data/RecentPlays.json")
    search_raw = await pull_bytes(svc, "/Documents/Data/SearchHistory.json")
    return {
        "captured_at": _iso_now(),
        "tool": "device_recognize_evidence.py",
        "bundle": BUNDLE,
        "host_today": date.today().isoformat(),
        "settings": summarize_settings(settings_raw, read_error("Settings.json", settings_raw)),
        "recognize_history": summarize_track_section(
            recognize_raw, "Data/RecognizeHistory.json",
            read_error("RecognizeHistory.json", recognize_raw)),
        "search_history": summarize_search_section(search_raw, read_error("SearchHistory.json", search_raw)),
        "favorites": summarize_favorites_section(favorites_raw, read_error("Favorites.json", favorites_raw)),
        "recent_plays": summarize_track_section(
            recent_raw, "Data/RecentPlays.json", read_error("RecentPlays.json", recent_raw)),
        "legacy": await legacy_section(svc),
        "audio_files": await scan_audio(svc),
        "caches": await caches_section(svc),
    }


async def audio_scan_only(svc) -> dict:
    return {
        "captured_at": _iso_now(),
        "tool": "device_recognize_evidence.py",
        "bundle": BUNDLE,
        "audio_files": await scan_audio(svc),
        "legacy": await legacy_section(svc),
    }


def compare_ui_region(shot_a: str | Path, shot_b: str | Path, region: tuple[float, float, float, float],
                      threshold: float = 0.02, note: str = "") -> dict:
    """两张同尺寸截图的区域像素差分（r7 图标态等 OCR 认不出的可见变化）。

    `changed_ratio` = 区域内「任一通道差 > 24」的像素占比；`ok = changed_ratio >= threshold`。
    只回答「这个区域变没变」；**变的是不是目标图标态**由截图人工核对（清单 §1 r7 口径）。
    默认 region 0.76,0.84,0.87,0.92 = MiniPlayer 右侧播放/暂停按钮（不含顶部进度条与最右下一首）。
    """
    from PIL import Image
    import numpy as np

    img_a = Image.open(shot_a).convert("RGB")
    img_b = Image.open(shot_b).convert("RGB")
    if img_a.size != img_b.size:
        raise ValueError(f"截图尺寸不一致：{img_a.size} vs {img_b.size}")
    if len(region) != 4:
        raise ValueError("region 需要 x1,y1,x2,y2（0..1）")
    x1, y1, x2, y2 = region
    if not (0 <= x1 < x2 <= 1 and 0 <= y1 < y2 <= 1):
        raise ValueError(f"region 越界：{region}")
    w, h = img_a.size
    box = (int(round(w * x1)), int(round(h * y1)), int(round(w * x2)), int(round(h * y2)))
    arr_a = np.asarray(img_a.crop(box), dtype=np.int16)
    arr_b = np.asarray(img_b.crop(box), dtype=np.int16)
    diff = np.abs(arr_a - arr_b).max(axis=2)
    changed_pixels = int((diff > 24).sum())
    total_pixels = int(diff.size)
    ratio = (changed_pixels / total_pixels) if total_pixels else 0.0
    return {
        "kind": "ui-diff",
        "ok": bool(ratio >= threshold),
        "changed": bool(ratio >= threshold),
        "changed_ratio": round(ratio, 6),
        "changed_pixels": changed_pixels,
        "total_pixels": total_pixels,
        "mean_abs_diff": round(float(diff.mean()) if total_pixels else 0.0, 3),
        "threshold": threshold,
        "region": [x1, y1, x2, y2],
        "shot_a": str(shot_a),
        "shot_b": str(shot_b),
        "size": [w, h],
        "note": note,
        "captured_at": _iso_now(),
    }


def audio_new_paths(baseline: dict, current: dict) -> list[str]:
    """当前快照 `audio_files` 里相对基线**新增**的意外音频路径（纯函数，供证据/自测）。"""
    def paths(snapshot: dict) -> set[str]:
        audio = snapshot.get("audio_files") or {}
        return {str(item.get("path")) for item in (audio.get("unexpected") or [])
                if isinstance(item, dict) and item.get("path")}
    return sorted(paths(current) - paths(baseline))


def _selftest() -> int:
    """纯函数自测：信封解析/显式 present/音频 diff/UI 区域差分（不连手机）。"""
    from PIL import Image

    failures: list[str] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        print(f"  {'PASS' if cond else 'FAIL'} {name}{(' — ' + detail) if detail else ''}")
        if not cond:
            failures.append(name)

    print("device_recognize_evidence --selftest")
    # 1) 信封 / 裸 payload / 缺失 / 损坏（显式 present 与 parse_error）
    env = json.dumps({"schema": 1, "savedAt": 0, "payload": [{"id": "t1", "title": "晴天", "artists": ["周杰伦"], "album": "叶惠美", "duration": 269, "platform": "kugou"}]}).encode()
    sec = summarize_track_section(env, "Data/RecognizeHistory.json")
    check("envelope-track", sec["present"] is True and sec["count"] == 1 and sec["titles"] == ["晴天"] and sec["parse_error"] is None)
    bare = json.dumps(["晴天", "稻香"]).encode()
    search = summarize_search_section(bare)
    check("bare-search", search["present"] is True and search["count"] == 2 and search["keywords"] == ["晴天", "稻香"])
    missing = summarize_track_section(None, "Data/RecognizeHistory.json")
    check("missing-explicit", missing["present"] is False and missing["count"] == 0 and missing["parse_error"] is None)
    corrupt = summarize_settings(b"{not json")
    check("corrupt-settings", corrupt["present"] is True and corrupt["parse_error"] is not None and corrupt["recognize_seconds"] is None)
    pull_fail = summarize_track_section(None, "Data/RecognizeHistory.json", read_error="pull-failed")
    check("pull-failed-not-silent", pull_fail["present"] is False and pull_fail["count"] is None
          and pull_fail["parse_error"] == "pull-failed", "文件在但拉取失败 → present:false + parse_error + count:null")
    settings = summarize_settings(json.dumps({"payload": {"appearance": {"kind": "string", "string": "system"}, "recognizeSeconds": {"kind": "int", "int": 12}}}).encode())
    check("settings-flatten", settings["recognize_seconds"] == 12 and settings["appearance"] == "system")
    favs = summarize_favorites_section(json.dumps({"payload": [{"track": {"id": "f1", "title": "你比从前快乐"}, "addedAt": 0}]}).encode())
    check("favorites-track-wrap", favs["count"] == 1 and favs["titles"] == ["你比从前快乐"])

    # 2) 音频 diff（present:false 真实形状；新增路径；scan_errors 不静默）
    def audio_payload(paths: list[str], errors: list[dict] | None = None) -> dict:
        return {"audio_files": {"present": bool(paths), "unexpected": [{"path": p, "bytes": 1, "ext": Path(p).suffix} for p in paths],
                                "scan_errors": errors or []}}
    pre = audio_payload([])
    clean = audio_payload([])
    dirty = audio_payload(["/tmp/rec.pcm"])
    check("audio-clean-no-new", audio_new_paths(pre, clean) == [] and clean["audio_files"]["present"] is False)
    check("audio-new-detected", audio_new_paths(pre, dirty) == ["/tmp/rec.pcm"] and dirty["audio_files"]["present"] is True)
    check("audio-new-dedup", audio_new_paths(dirty, dirty) == [])
    noisy = audio_payload([], [{"root": "/tmp", "error": "listdir-failed"}])
    check("audio-scan-errors-visible", noisy["audio_files"]["scan_errors"] != [])
    check("legacy-cache-known",
          _is_under_known_audio("/Library/Caches/Heartbeat/hb_kuwo118983.flac")
          and _is_under_known_audio("/Library/Caches/SleepSounds/white-noise.mp3")
          and "legacy_heartbeat_cache" in KNOWN_AUDIO_DIRS
          and "legacy_sleep_cache" in KNOWN_AUDIO_DIRS,
          "旧版 v2 心动/助眠缓存单列 known_audio，不算识曲录音")
    check("legacy-cache-excluded",
          _is_excluded("/Library/Caches/Heartbeat")
          and _is_excluded("/Library/Caches/Heartbeat/hb_kuwo118983.flac")
          and _is_excluded("/Library/Caches/SleepSounds/white-noise.mp3"),
          "扫描递归跳过旧版缓存；其余未知音频仍归 unexpected")

    # 3) UI 区域差分（合成的两块图：区域内变 / 不变 / 区域外变不算）
    with tempfile.TemporaryDirectory() as raw:
        tmp = Path(raw)
        a = Image.new("RGB", (200, 400), (10, 10, 10))
        b = Image.new("RGB", (200, 400), (10, 10, 10))
        c = Image.new("RGB", (200, 400), (10, 10, 10))
        for x in range(20, 80):  # 区域中心块：a 暗、b 亮（图标换态）
            for y in range(20, 80):
                b.putpixel((x, y), (230, 200, 30))
        for x in range(150, 180):  # 区域外变化（x≥0.75、y<0.25；两个被测 region 都不覆盖）
            for y in range(0, 100):
                c.putpixel((x, y), (255, 255, 255))
        pa, pb, pc = tmp / "a.png", tmp / "b.png", tmp / "c.png"
        a.save(pa); b.save(pb); c.save(pc)
        reg = (0.0, 0.0, 0.5, 0.5)  # 区域 = 左上 100x200；中心块 60x60 在内
        changed = compare_ui_region(pa, pb, reg, threshold=0.02)
        same = compare_ui_region(pa, pc, reg, threshold=0.02)
        check("ui-diff-changed", changed["ok"] is True and changed["changed"] is True and changed["changed_ratio"] > 0.02,
              f"ratio={changed['changed_ratio']}")
        check("ui-diff-same", same["ok"] is False and same["changed"] is False, f"ratio={same['changed_ratio']}")
        outside = compare_ui_region(pa, pc, (0.5, 0.5, 1.0, 1.0), threshold=0.02)
        check("ui-diff-region-isolated", outside["changed_ratio"] == 0.0)
        pd = tmp / "d.png"
        Image.new("RGB", (100, 100)).save(pd)
        try:
            compare_ui_region(pa, pd, reg)
            check("ui-diff-size-mismatch", False, "应抛 ValueError")
        except ValueError:
            check("ui-diff-size-mismatch", True)

    print(f"selftest: {'OK' if not failures else 'FAIL'}（{len(failures)} 项失败）")
    return 0 if not failures else 1


async def main_async(args) -> int:
    if args.ui_diff_json:
        if not (args.shot_a and args.shot_b):
            print("--ui-diff-json 需要 --shot-a/--shot-b", file=sys.stderr)
            return 2
        region = tuple(float(part) for part in args.region.split(","))
        if len(region) != 4:
            print("--region 需要 x1,y1,x2,y2（0..1）", file=sys.stderr)
            return 2
        try:
            result = compare_ui_region(args.shot_a, args.shot_b, region,
                                       threshold=args.threshold, note=args.note or "")
        except ValueError as exc:
            print(f"✘ {exc}", file=sys.stderr)
            return 2
        _write(args.ui_diff_json, result)
        return 0 if result["ok"] else 1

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


def _write(path: str, payload) -> None:
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}")


def main() -> int:
    parser = argparse.ArgumentParser(description="M7-S1 识曲真机只读取证（HouseArrest）")
    parser.add_argument("--snapshot-json", help="完整快照：设置/识曲历史/搜索/收藏/最近/旧版/音频扫描/缓存")
    parser.add_argument("--audio-scan-json", help="只跑音频文件扫描 + 旧版摘要")
    parser.add_argument("--ui-diff-json", help="两张截图的区域差分（r7 MiniPlayer 图标态）")
    parser.add_argument("--shot-a")
    parser.add_argument("--shot-b")
    parser.add_argument("--region", default="0.756,0.846,0.790,0.874", help="UI 差分区域 x1,y1,x2,y2（0..1；默认 MiniPlayer 播放/暂停按钮，PROBE 校准：图标 x≈0.765–0.778,y≈0.855；旧宽松区 0.76,0.84,0.87,0.92 的 changed_ratio 仅 0.0184 < 0.02）")
    parser.add_argument("--threshold", type=float, default=0.02, help="UI 差分判定阈值（changed_ratio ≥ 阈值）")
    parser.add_argument("--note", default="", help="写进 ui-diff JSON 的说明（如：MiniPlayer 播放→采集暂停）")
    parser.add_argument("--selftest", action="store_true", help="纯函数自测（不连手机）")
    args = parser.parse_args()
    if args.selftest:
        return _selftest()
    if not (args.snapshot_json or args.audio_scan_json or args.ui_diff_json):
        parser.print_help()
        return 2
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
