#!/usr/bin/env python3
"""M6-S1 发现页真机走查的只读取证 / 受控夹具操作（HouseArrest）。

只读快照（默认）：拉 `Library/Caches/Discover/*.json`、`Library/Caches/Images` 清单、
`Data/Favorites.json` / `RecentPlays.json` / `SearchHistory.json` / `Downloads.json` / `Settings.json`、
旧版 `downloads.json` 与旧版目录文件数 —— 用于证明「缓存日键/条目数/条目数不虚、旧数据未动」。

写操作只有两类（都是**测试缓存**，不碰用户数据）：
  --rewrite-cache-day YYYY-MM-DD  只把 `Library/Caches/Discover/section-*.json` 的 `day` 改成指定值
                                  （跨天注入；payload/savedAt 不变；用于 D5 跨天重取）；
  --clean-cache                   删除 `Library/Caches/Discover/*.json`、`Library/Caches/Images/*`，
                                  以及 URLSession/URLCache 的 `Cache.db*` + `fsCachedData/*`
                                  （D1 前清缓存 / 走查收尾复原；写 report 列出删了哪些）。
                                  缺了最后一项时，断网首启仍可能由 HTTP 缓存回放接口响应。

另提供 `--order-compare-json`（本机文件对比，不碰设备）：把源接口原始响应与 App 缓存里的
顺序逐项比较（酷我热歌官方名次 / 最新单曲发行日稳定排序），输出 expected/actual/mismatch。

用法：
    py -3.14 tools/dev/device_discover_evidence.py --snapshot-json out.json
    py -3.14 tools/dev/device_discover_evidence.py --rewrite-cache-day 2026-12-14 --report-json out.json
    py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json out.json
    py -3.14 tools/dev/device_discover_evidence.py --order-compare-json out.json \
        --kind kuwoHot --source-raw raw-kuwo.json --cache-file section-kuwoHot.json
"""
from __future__ import annotations

import argparse
import asyncio
import base64
import hashlib
import inspect
import json
import sys
import tempfile
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

BUNDLE = "com.jz.musichelper"
CACHE_DIR = "/Library/Caches/Discover"
IMAGE_DIR = "/Library/Caches/Images"
# URLSession.shared（AppContainer.network）的 HTTP 响应缓存：CFNetwork 的 URLCache。
# 只清 Discover 不会清掉这里，断网启动仍可能从该处回放接口响应并重新写出 Discover 缓存。
URL_CACHE_DIR = f"/Library/Caches/{BUNDLE}"
URL_CACHE_DATA_DIR = f"{URL_CACHE_DIR}/fsCachedData"
SECTION_KEYS = ("artists", "newReleases", "kuwoHot", "playlistSquare")
SECTION_FILES = {
    "artists": "section-artists.json",
    "newReleases": "section-newReleases.json",
    "kuwoHot": "section-kuwoHot.json",
    "playlistSquare": "section-playlistSquare.json",
}


def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


async def _call(value):
    if inspect.isawaitable(value):
        return await value
    return value


async def pull_bytes(svc, absolute_path: str) -> bytes | None:
    dst = Path(tempfile.gettempdir()) / ("disc_ev_" + hashlib.sha1(absolute_path.encode()).hexdigest())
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


def strip_documents(path: str) -> str:
    return path[len("/Documents/"):] if path.startswith("/Documents/") else path


def decode_saved_at(raw):
    if isinstance(raw, (int, float)):
        # JSONEncoder 默认 Date 编码：2001-01-01 起的秒数
        base = datetime(2001, 1, 1, tzinfo=timezone.utc)
        return (base + timedelta(seconds=float(raw))).isoformat(timespec="seconds")
    return raw


def payload_shape(name: str, envelope: dict) -> dict:
    """从缓存信封里解析 day / kind / 条目数与总数（不依赖具体 payload 之外的结构）。"""
    out = {
        "day": envelope.get("day"),
        "schema": envelope.get("schema"),
        "saved_at": decode_saved_at(envelope.get("savedAt")),
        "kind": None,
        "count": None,
        "total": None,
    }
    payload = envelope.get("payload")
    if isinstance(payload, dict):
        if "kind" in payload and "payload" in payload:
            out["kind"] = payload.get("kind")
            body = payload.get("payload")
        else:
            body = payload
        # section 信封是 {kind: "...", payload: {<kind>: 内容}}；把 kind 那一层也拆开。
        if isinstance(body, dict):
            kind = out["kind"]
            if kind and isinstance(body.get(kind), (dict, list)):
                body = body[kind]
            else:
                wrappers = [key for key, value in body.items()
                            if isinstance(value, (dict, list))
                            and key not in ("publishedDate", "total", "totalSongCount")]
                if len(wrappers) == 1:
                    body = body[wrappers[0]]
        if isinstance(body, dict):
            items = body.get("items")
            if not isinstance(items, list):
                items = body.get("songs")
            if isinstance(items, list):
                out["count"] = len(items)
            total = body.get("total")
            if total is None:
                total = body.get("totalSongCount")
            out["total"] = total
        elif isinstance(body, list):
            out["count"] = len(body)
    return out


async def snapshot(svc) -> dict:
    files: list[dict] = []
    names = await listdir(svc, CACHE_DIR) or []
    for name in names:
        if not name.endswith(".json"):
            continue
        raw = await pull_bytes(svc, f"{CACHE_DIR}/{name}")
        entry = {"name": name, "bytes": None, "sha256": None, "parse_error": None,
                 "day": None, "schema": None, "saved_at": None, "kind": None,
                 "count": None, "total": None}
        if raw is None:
            entry["parse_error"] = "pull-failed"
            files.append(entry)
            continue
        entry["bytes"] = len(raw)
        entry["sha256"] = _sha256(raw)
        try:
            envelope = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            entry["parse_error"] = f"json: {exc}"
            files.append(entry)
            continue
        if isinstance(envelope, dict):
            entry.update(payload_shape(name, envelope))
        files.append(entry)

    section_map = {item["name"]: item for item in files if item["name"].startswith("section-")}
    sections = {}
    for key, filename in SECTION_FILES.items():
        item = section_map.get(filename)
        if item is None:
            sections[key] = {"present": False}
        else:
            sections[key] = {
                "present": True,
                "day": item["day"],
                "count": item["count"],
                "total": item["total"],
                "bytes": item["bytes"],
                "sha256": item["sha256"],
                "saved_at": item["saved_at"],
            }

    image_names = await listdir(svc, IMAGE_DIR)
    image_bytes = 0
    if image_names:
        for name in image_names:
            try:
                stat = await _call(svc.stat(f"{IMAGE_DIR}/{name}"))
                image_bytes += int(stat.get("st_size", 0))
            except Exception:
                pass

    url_cache_dir_names = await listdir(svc, URL_CACHE_DIR) or []
    url_cache_db_names = [n for n in url_cache_dir_names
                          if n == "Cache.db" or n.startswith("Cache.db-")]
    url_cache_data_names = await listdir(svc, URL_CACHE_DATA_DIR) or []
    url_cache_exists = bool(url_cache_db_names or url_cache_data_names)

    settings_raw = await pull_bytes(svc, "/Documents/Data/Settings.json")
    settings_payload = None
    if settings_raw is not None:
        try:
            settings_payload = json.loads(settings_raw.decode("utf-8")).get("payload")
        except (UnicodeDecodeError, json.JSONDecodeError, AttributeError):
            settings_payload = None
    appearance = None
    if isinstance(settings_payload, dict):
        entry = settings_payload.get("appearance")
        if isinstance(entry, dict):
            appearance = entry.get("string")

    favorites_raw = await pull_bytes(svc, "/Documents/Data/Favorites.json")
    recent_raw = await pull_bytes(svc, "/Documents/Data/RecentPlays.json")
    search_raw = await pull_bytes(svc, "/Documents/Data/SearchHistory.json")
    downloads_raw = await pull_bytes(svc, "/Documents/Data/Downloads.json")
    legacy_downloads_raw = await pull_bytes(svc, "/Documents/downloads.json")

    def payload_of(raw):
        if raw is None:
            return None
        try:
            obj = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return None
        return obj.get("payload") if isinstance(obj, dict) and "payload" in obj else obj

    def titles(items) -> list[str]:
        out: list[str] = []
        for item in items or []:
            if isinstance(item, dict):
                track = item.get("track") if isinstance(item.get("track"), dict) else item
                out.append(str(track.get("title", "")))
        return out

    favorites_payload = payload_of(favorites_raw)
    recent_payload = payload_of(recent_raw)
    search_payload = payload_of(search_raw)
    downloads_payload = payload_of(downloads_raw)

    legacy_counts: dict[str, int | None] = {}
    for name in ("Download/Music", "Download/Cover", "Download/Lyrics"):
        listing = await listdir(svc, "/Documents/" + name)
        legacy_counts[name] = None if listing is None else len(listing)

    legacy_count = None
    if legacy_downloads_raw is not None:
        try:
            obj = json.loads(legacy_downloads_raw.decode("utf-8"))
            legacy_count = len(obj) if isinstance(obj, list) else None
        except (UnicodeDecodeError, json.JSONDecodeError):
            legacy_count = None

    today = date.today().isoformat()
    section_days = {key: info.get("day") for key, info in sections.items() if info.get("present")}
    return {
        "captured_at": _iso_now(),
        "host_today": today,
        "discover_cache": {
            "directory": CACHE_DIR,
            "exists": bool(names),
            "files": files,
            "section_days": section_days,
            "all_sections_present": all(info.get("present") for info in sections.values()),
            "all_sections_today": all(
                info.get("present") and info.get("day") == today for info in sections.values()),
            "total_bytes": sum(item["bytes"] or 0 for item in files),
        },
        "sections": sections,
        "images_cache": {
            "directory": IMAGE_DIR,
            "exists": bool(image_names),
            "file_count": len(image_names or []),
            "total_bytes": image_bytes,
        },
        "url_cache": {
            "directory": URL_CACHE_DIR,
            "exists": url_cache_exists,
            "db_files": url_cache_db_names,
            "data_directory": URL_CACHE_DATA_DIR,
            "data_file_count": len(url_cache_data_names),
        },
        "data": {
            "favorites": {"exists": favorites_raw is not None,
                          "count": len(favorites_payload) if isinstance(favorites_payload, list) else None,
                          "titles": titles(favorites_payload if isinstance(favorites_payload, list) else [])},
            "recent_plays": {"exists": recent_raw is not None,
                             "count": len(recent_payload) if isinstance(recent_payload, list) else None,
                             "titles": titles(recent_payload if isinstance(recent_payload, list) else [])},
            "search_history": {"exists": search_raw is not None,
                               "count": len(search_payload) if isinstance(search_payload, list) else None},
            "downloads": {"exists": downloads_raw is not None,
                          "count": len(downloads_payload) if isinstance(downloads_payload, list) else None},
            "appearance": appearance,
        },
        "legacy": {
            "downloads_bytes": None if legacy_downloads_raw is None else len(legacy_downloads_raw),
            "downloads_sha256": None if legacy_downloads_raw is None else _sha256(legacy_downloads_raw),
            "legacy_record_count": legacy_count,
            "file_counts": legacy_counts,
        },
    }


async def rewrite_cache_day(svc, new_day: str) -> dict:
    """把 section-*.json 的 day 改成指定值（跨天注入；只写发现页 section 缓存）。"""
    names = [n for n in (await listdir(svc, CACHE_DIR) or []) if n.startswith("section-") and n.endswith(".json")]
    report: list[dict] = []
    for name in names:
        raw = await pull_bytes(svc, f"{CACHE_DIR}/{name}")
        entry = {"name": name, "ok": False}
        if raw is None:
            entry["error"] = "pull-failed"
            report.append(entry)
            continue
        try:
            envelope = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            entry["error"] = f"json: {exc}"
            report.append(entry)
            continue
        entry["old_day"] = envelope.get("day")
        envelope["day"] = new_day
        data = (json.dumps(envelope, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
        local = Path(tempfile.gettempdir()) / ("disc_rw_" + name)
        local.write_bytes(data)
        try:
            await _call(svc.push(str(local), f"{CACHE_DIR}/{name}"))
            entry["ok"] = True
            entry["new_day"] = new_day
            entry["new_sha256"] = _sha256(data)
            entry["bytes"] = len(data)
        except Exception as exc:  # noqa: BLE001 - 写失败写进报告，不假装成功
            entry["error"] = f"push-failed: {exc}"
        finally:
            try:
                local.unlink()
            except OSError:
                pass
        report.append(entry)
    return {"captured_at": _iso_now(), "new_day": new_day, "files": report,
            "ok": bool(report) and all(item["ok"] for item in report)}


async def clean_cache(svc) -> dict:
    """只删发现页测试缓存（Discover/*.json、Images/*、URLSession 的 Cache.db* 与
    fsCachedData/*）；不碰 Documents/Data 与旧版数据。"""
    removed: list[str] = []
    for directory, suffix in ((CACHE_DIR, ".json"), (IMAGE_DIR, "")):
        names = await listdir(svc, directory) or []
        for name in names:
            if suffix and not name.endswith(suffix):
                continue
            try:
                await _call(svc.rm(f"{directory}/{name}"))
                removed.append(f"{directory}/{name}")
            except Exception as exc:  # noqa: BLE001 - 单个失败写入报告
                removed.append(f"!failed {directory}/{name}: {exc}")
    for name in (await listdir(svc, URL_CACHE_DIR) or []):
        if not (name == "Cache.db" or name.startswith("Cache.db-")):
            continue
        try:
            await _call(svc.rm(f"{URL_CACHE_DIR}/{name}"))
            removed.append(f"{URL_CACHE_DIR}/{name}")
        except Exception as exc:  # noqa: BLE001
            removed.append(f"!failed {URL_CACHE_DIR}/{name}: {exc}")
    for name in (await listdir(svc, URL_CACHE_DATA_DIR) or []):
        try:
            await _call(svc.rm(f"{URL_CACHE_DATA_DIR}/{name}"))
            removed.append(f"{URL_CACHE_DATA_DIR}/{name}")
        except Exception as exc:  # noqa: BLE001
            removed.append(f"!failed {URL_CACHE_DATA_DIR}/{name}: {exc}")
    return {"captured_at": _iso_now(), "removed": removed,
            "ok": all(not item.startswith("!failed") for item in removed)}


# ── 源快照 vs App 缓存顺序对比（本机文件；不碰设备） ──────────────────────────────

def _raw_text(value) -> str:
    if isinstance(value, str):
        return value.strip()
    if isinstance(value, (int, float)):
        return str(int(value))
    return ""


def compare_order(kind: str, source_raw: bytes, cache_raw: bytes) -> dict:
    source = json.loads(source_raw.decode("utf-8"))
    cache = json.loads(cache_raw.decode("utf-8"))
    cache_body = ((cache.get("payload") or {}).get("payload") or {})
    if kind == "kuwoHot":
        cache_songs = ((cache_body.get("kuwoHot") or {}).get("songs") or [])
    else:
        cache_songs = (cache_body.get("newReleases") or [])

    def cache_ids(songs):
        out = []
        for song in songs:
            item = song if isinstance(song, dict) else {}
            if kind == "latest" and isinstance(item.get("track"), dict):
                item = item["track"]
            tid = item.get("id")
            out.append(_raw_text(tid.get("raw") if isinstance(tid, dict) else tid))
        return out

    actual = cache_ids(cache_songs)
    if kind == "kuwoHot":
        raw_items = source.get("musiclist") or []
        expected = [_raw_text(item.get("id")) for item in raw_items if isinstance(item, dict)]
        expected = [item for item in expected if item]
    elif kind == "latest":
        raw_items = ((source.get("data") or {}).get("musicList")) or []
        records = []
        for index, item in enumerate(raw_items):
            if not isinstance(item, dict):
                continue
            rid = _raw_text(item.get("rid"))
            if not rid or rid == "0":
                continue
            records.append({"id": rid, "date": _raw_text(item.get("releaseDate")), "index": index})
        seen: set[str] = set()
        unique = []
        for record in records:
            if record["id"] in seen:
                continue
            seen.add(record["id"])
            unique.append(record)
        # 稳定排序：有日期在前按日期降序（同日保源序）；无日期在后保源序
        dated = [r for r in unique if r["date"]]
        undated = [r for r in unique if not r["date"]]
        dated_sorted = sorted(dated, key=lambda r: r["date"], reverse=True)
        expected = [r["id"] for r in dated_sorted + undated]
    else:
        raise ValueError(f"unknown kind: {kind}")

    common = min(len(expected), len(actual))
    mismatches = [
        {"index": i, "expected": expected[i], "actual": actual[i]}
        for i in range(common) if expected[i] != actual[i]
    ]
    return {
        "kind": kind,
        "captured_at": _iso_now(),
        "source_sha256": _sha256(source_raw),
        "cache_sha256": _sha256(cache_raw),
        "expected_count": len(expected),
        "actual_count": len(actual),
        "compared": common,
        "order_equal": not mismatches and len(expected) == len(actual),
        "first_mismatch": mismatches[0] if mismatches else None,
        "mismatch_count": len(mismatches),
        "expected_head": expected[:10],
        "actual_head": actual[:10],
    }


async def main_async(args) -> int:
    if args.order_compare_json:
        if not (args.kind and args.source_raw and args.cache_file):
            print("--order-compare-json 需要 --kind/--source-raw/--cache-file", file=sys.stderr)
            return 2
        result = compare_order(args.kind, Path(args.source_raw).read_bytes(),
                               Path(args.cache_file).read_bytes())
        _write(args.order_compare_json, result)
        return 0 if result["order_equal"] else 1

    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.snapshot_json:
            _write(args.snapshot_json, await snapshot(svc))
        if args.rewrite_cache_day:
            report = await rewrite_cache_day(svc, args.rewrite_cache_day)
            if args.report_json:
                _write(args.report_json, report)
            if not report["ok"]:
                return 1
        if args.clean_cache:
            report = await clean_cache(svc)
            if args.report_json:
                _write(args.report_json, report)
            if not report["ok"]:
                return 1
        return 0
    finally:
        await svc.close()


def _write(path: str, payload) -> None:
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--snapshot-json")
    parser.add_argument("--rewrite-cache-day", help="YYYY-MM-DD：只改 section-*.json 的 day（跨天注入）")
    parser.add_argument("--clean-cache", action="store_true",
                        help="清 Discover/*.json、Images/* 与 URLSession 的 Cache.db*/fsCachedData（测试缓存）")
    parser.add_argument("--report-json", help="--rewrite-cache-day / --clean-cache 的报告输出")
    parser.add_argument("--order-compare-json", help="源顺序 vs 缓存顺序对比输出")
    parser.add_argument("--kind", choices=("kuwoHot", "latest"))
    parser.add_argument("--source-raw")
    parser.add_argument("--cache-file")
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
