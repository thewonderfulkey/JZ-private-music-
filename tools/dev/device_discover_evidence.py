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
import re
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
SECTION_KEYS = ("banner", "artists", "newReleases", "kuwoHot", "neteaseHot",
                "bilibiliChart", "playlistSquare")
SECTION_FILES = {
    "banner": "section-banner.json",
    "artists": "section-artists.json",
    "newReleases": "section-newReleases.json",
    "kuwoHot": "section-kuwoHot.json",
    "neteaseHot": "section-neteaseHot.json",
    "bilibiliChart": "section-bilibiliChart.json",
    "playlistSquare": "section-playlistSquare.json",
}
# S2 非 section 缓存（用于 s2_files 摘要 / D15c/D15d 定向清理）
S2_FILE_PREFIXES = ("square-netease-p", "netease-playlist-", "bili-periods-", "bili-chart-")
S2_SECTION_NAMES = ("section-banner.json", "section-neteaseHot.json", "section-bilibiliChart.json")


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
    """从缓存信封里解析 day / kind / 条目数 / 总数 / S2 关键字段（不依赖具体 payload 之外的结构）。

    S2 字段：`list_id` / `period` / `chart_kind`（BiliChartPage 的 1|3）/ `update_time`（网易 ms）/
    `playlist_id`（网易详情）/ `latest_period` + `latest_list_id`（bili-periods-* 最新一期）。
    旧 S1 文件的 `count` / `total` / `kind` 口径保持等价（`square-new-p1` 的 `total` 现在能读出来，
    S1 检查未使用它）。
    """
    out = {
        "day": envelope.get("day"),
        "schema": envelope.get("schema"),
        "saved_at": decode_saved_at(envelope.get("savedAt")),
        "kind": None,
        "count": None,
        "total": None,
        "list_id": None,
        "period": None,
        "chart_kind": None,
        "update_time": None,
        "playlist_id": None,
        "latest_period": None,
        "latest_list_id": None,
    }
    payload = envelope.get("payload")
    # section 信封：{kind:"<section>", payload:{<section>: 内容}}
    if isinstance(payload, dict) and "kind" in payload and "payload" in payload:
        out["kind"] = payload.get("kind")
        body = payload.get("payload")
        kind = out["kind"]
        if isinstance(body, dict) and kind and isinstance(body.get(kind), (dict, list)):
            body = body[kind]
    else:
        body = payload

    if isinstance(body, list):
        out["count"] = len(body)
        if name.startswith("bili-chart-"):
            match = re.match(r"bili-chart-(\d+)\.json$", name)
            if match:
                out["list_id"] = int(match.group(1))
        if name.startswith("bili-periods-"):
            entries = [item for item in body if isinstance(item, dict)]
            if entries:
                latest = max(entries, key=lambda item: int(item.get("period") or 0))
                out["latest_period"] = latest.get("period")
                out["latest_list_id"] = latest.get("listID")
        return out

    if isinstance(body, dict):
        if name.startswith("bili-chart-"):
            match = re.match(r"bili-chart-(\d+)\.json$", name)
            if match:
                out["list_id"] = int(match.group(1))
        if name.startswith("netease-playlist-") and isinstance(body.get("id"), str):
            out["playlist_id"] = body.get("id")
        if isinstance(body.get("id"), str) and out["playlist_id"] is None:
            out["playlist_id"] = body.get("id")
        if body.get("listID") is not None:
            out["list_id"] = body.get("listID")
        if body.get("period") is not None:
            out["period"] = body.get("period")
        if "updateTime" in body:
            out["update_time"] = body.get("updateTime")
        # BiliChartPage: kind 是 1|3（BiliChartKind）；section 外层 kind 是 "bilibiliChart"。
        if out["kind"] == "bilibiliChart" or ("listID" in body and "items" in body):
            if body.get("kind") is not None:
                out["chart_kind"] = body.get("kind")
        items = body.get("items")
        if not isinstance(items, list):
            items = body.get("songs")
        if isinstance(items, list):
            out["count"] = len(items)
        total = body.get("total")
        if total is None:
            total = body.get("totalSongCount")
        out["total"] = total
        # 兜底：单层 wrapper（旧 S1 形状）
        if out["count"] is None:
            wrappers = [key for key, value in body.items()
                        if isinstance(value, (dict, list))
                        and key not in ("publishedDate", "total", "totalSongCount")]
            if len(wrappers) == 1:
                inner = body[wrappers[0]]
                if isinstance(inner, list):
                    out["count"] = len(inner)
                elif isinstance(inner, dict):
                    nested = inner.get("items")
                    if not isinstance(nested, list):
                        nested = inner.get("songs")
                    if isinstance(nested, list):
                        out["count"] = len(nested)
                    if out["total"] is None:
                        out["total"] = inner.get("total", inner.get("totalSongCount"))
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
                 "count": None, "total": None,
                 "list_id": None, "period": None, "chart_kind": None,
                 "update_time": None, "playlist_id": None,
                 "latest_period": None, "latest_list_id": None}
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
                "list_id": item.get("list_id"),
                "period": item.get("period"),
                "chart_kind": item.get("chart_kind"),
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
    s2_file_entries = [
        item for item in files
        if item["name"] in S2_SECTION_NAMES
        or any(item["name"].startswith(prefix) for prefix in S2_FILE_PREFIXES)
    ]
    return {
        "captured_at": _iso_now(),
        "host_today": today,
        "s2_files": [item["name"] for item in s2_file_entries],
        "s2_cache": {
            "bili_periods": {
                "hot": {
                    "latest_period": next((item.get("latest_period") for item in s2_file_entries
                                           if item["name"] == "bili-periods-hot.json"), None),
                    "latest_list_id": next((item.get("latest_list_id") for item in s2_file_entries
                                            if item["name"] == "bili-periods-hot.json"), None),
                },
                "creation": {
                    "latest_period": next((item.get("latest_period") for item in s2_file_entries
                                           if item["name"] == "bili-periods-creation.json"), None),
                    "latest_list_id": next((item.get("latest_list_id") for item in s2_file_entries
                                            if item["name"] == "bili-periods-creation.json"), None),
                },
            },
            "bili_charts": [
                {"name": item["name"], "list_id": item.get("list_id"),
                 "count": item.get("count"), "day": item.get("day")}
                for item in s2_file_entries if item["name"].startswith("bili-chart-")
            ],
            "netease_playlists": {
                "count": next((item.get("count") for item in s2_file_entries
                               if item["name"] == "square-netease-p1.json"), None),
                "total": next((item.get("total") for item in s2_file_entries
                               if item["name"] == "square-netease-p1.json"), None),
                "day": next((item.get("day") for item in s2_file_entries
                             if item["name"] == "square-netease-p1.json"), None),
            },
        },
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


async def remove_cache_prefix(svc, prefixes: list[str]) -> dict:
    """只删 `Library/Caches/Discover/` 下文件名以任一 prefix 开头的测试缓存。

    D15c/D15d 用（断网 + 定向清该源缓存模拟单源失败；保留 `section-bilibiliChart.json` 等）；
    不碰 Images / URL cache / Documents/Data / 旧版数据。
    """
    names = await listdir(svc, CACHE_DIR) or []
    removed: list[str] = []
    for name in names:
        if not any(name.startswith(prefix) for prefix in prefixes):
            continue
        try:
            await _call(svc.rm(f"{CACHE_DIR}/{name}"))
            removed.append(f"{CACHE_DIR}/{name}")
        except Exception as exc:  # noqa: BLE001 - 单个失败写入报告
            removed.append(f"!failed {CACHE_DIR}/{name}: {exc}")
    return {"captured_at": _iso_now(), "prefixes": prefixes, "removed": removed,
            "ok": all(not item.startswith("!failed") for item in removed)}


# ── 源快照 vs App 缓存对照（本机文件；不碰设备） ──────────────────────────────────

def _raw_text(value) -> str:
    if isinstance(value, str):
        return value.strip()
    if isinstance(value, (int, float)):
        return str(int(value))
    return ""


def _upgrade_url(value) -> str:
    """近似 `ImagePolicy.upgradedURLString`：只接受 http(s) URL，http 升 https；其它 → 空。"""
    text = _raw_text(value)
    if not text:
        return ""
    if text.startswith("http://"):
        return "https://" + text[len("http://"):]
    if text.startswith("https://"):
        return text
    return ""


def _decode_unicode_escapes(text: str) -> str:
    def repl(match: re.Match[str]) -> str:
        try:
            code = int(match.group(1), 16)
        except ValueError:
            return match.group(0)
        if 0xD800 <= code <= 0xDBFF:
            return match.group(0)
        return chr(code)
    return re.sub(r"\\u([0-9a-fA-F]{4})", repl, text)


def _clean_text(value) -> str:
    """近似 `DiscoverText.clean`：`DiscoverJSON.text` → `\\uXXXX` 解码 → 实体解码 → 首尾 trim。"""
    text = _raw_text(value)
    if not text:
        return ""
    if "\\u" in text:
        text = _decode_unicode_escapes(text)
    for source, target in (
        ("&nbsp;", " "), ("&amp;", "&"), ("&quot;", '"'), ("&#39;", "'"),
        ("&lt;", "<"), ("&gt;", ">"), ("\u00a0", " "), ("\u200b", ""), ("\ufeff", ""),
    ):
        if source in text:
            text = text.replace(source, target)
    return text.strip()


def _section_body(cache: dict, key: str):
    """取 `DiscoverSectionContent` 信封里的 section 内容（`payload.payload.<key>`）。"""
    payload = cache.get("payload")
    if isinstance(payload, dict) and isinstance(payload.get("payload"), dict):
        return payload["payload"].get(key)
    return None


def _unwrap_cache_payload(cache: dict):
    payload = cache.get("payload")
    if isinstance(payload, dict) and "payload" in payload:
        return payload.get("payload")
    return payload


def _track_ids(items) -> list[str]:
    out: list[str] = []
    for item in items or []:
        if not isinstance(item, dict):
            continue
        tid = item.get("id")
        out.append(_raw_text(tid.get("raw") if isinstance(tid, dict) else tid))
    return out


def _netease_tracks(source: dict) -> list:
    for container_key in ("playlist", "result"):
        container = source.get(container_key)
        if isinstance(container, dict) and isinstance(container.get("tracks"), list):
            return container["tracks"]
    if isinstance(source.get("tracks"), list):
        return source["tracks"]
    return []


def _bili_source_rows(source: dict) -> list[dict]:
    """B 站 `music_list` 原始响应 → 与 parser 同口径的期望行（rank/heat 缺省按接口规则）。"""
    raw_items = ((source.get("data") or {}).get("list")) or []
    rows: list[dict] = []
    for item in raw_items:
        if not isinstance(item, dict):
            continue
        music_id = _raw_text(item.get("music_id"))
        if not music_id:
            continue
        title = _clean_text(item.get("music_title"))
        if not title:
            continue
        raw_rank = item.get("rank")
        try:
            parsed_rank = int(raw_rank)
        except (TypeError, ValueError):
            parsed_rank = 0
        rank = parsed_rank if parsed_rank > 0 else len(rows) + 1
        try:
            heat = max(0, int(item.get("heat")))
        except (TypeError, ValueError):
            heat = 0
        rows.append({
            "musicID": music_id,
            "title": title,
            "singer": _clean_text(item.get("singer")),
            "album": _clean_text(item.get("album")),
            "heat": heat,
            "rank": rank,
            "coverURL": _upgrade_url(item.get("mv_cover")),
        })
    return rows


def _bili_cache_items(cache: dict) -> list:
    """从 `bili-chart-<id>.json`（payload 是 `[BiliChartItem]`）或 `section-bilibiliChart.json`
    （payload 是 `{kind:"bilibiliChart", payload:{bilibiliChart:{items:[...]}}}`）里找行数组。"""
    payload = cache.get("payload")
    if isinstance(payload, list):
        return [item for item in payload if isinstance(item, dict)]
    if isinstance(payload, dict):
        if "payload" in payload:
            return _bili_cache_items({"payload": payload.get("payload")})
        chart = payload.get("bilibiliChart")
        if isinstance(chart, dict) and isinstance(chart.get("items"), list):
            return [item for item in chart["items"] if isinstance(item, dict)]
        if isinstance(payload.get("items"), list):
            return [item for item in payload["items"] if isinstance(item, dict)]
    return []


def _bili_cache_rows(items: list) -> list[dict]:
    rows: list[dict] = []
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            continue
        raw_rank = item.get("rank")
        try:
            rank = int(raw_rank)
        except (TypeError, ValueError):
            rank = index + 1
        raw_heat = item.get("heat")
        try:
            heat = int(raw_heat)
        except (TypeError, ValueError):
            heat = 0
        rows.append({
            "musicID": _raw_text(item.get("musicID")),
            "title": _raw_text(item.get("title")),
            "singer": _raw_text(item.get("singer")),
            "album": _raw_text(item.get("album")),
            "heat": heat,
            "rank": rank,
            "coverURL": _upgrade_url(item.get("coverURL")),
        })
    return rows


def _positive_id(value) -> str:
    """与 `NeteaseDiscoverParser.positiveID` 同口径：正向数字 Int/字符串；否则空。"""
    text = _raw_text(value)
    if not text:
        return ""
    try:
        number = int(text)
    except ValueError:
        return ""
    return text if number > 0 else ""


def _netease_source_ids(tracks: list) -> list[str]:
    """网易曲目原序 id（按解析器口径过滤：正向 id + 非空 name；标题/时长等字段不参与 order 对照）。"""
    out: list[str] = []
    for item in tracks or []:
        if not isinstance(item, dict):
            continue
        tid = _positive_id(item.get("id"))
        if not tid:
            continue
        if not _clean_text(item.get("name")):
            continue
        out.append(tid)
    return out


def _banner_source_items(source: dict) -> list[dict]:
    """按 BannerParser 口径，从 `homepage/block/page` 原始响应抽可用 Banner（与解析器同规则）。"""
    root = source.get("data") if isinstance(source.get("data"), dict) else source
    blocks = root.get("blocks") or []
    items: list[dict] = []
    for block in blocks:
        if not isinstance(block, dict) or block.get("blockCode") != "HOMEPAGE_BANNER":
            continue
        ext = block.get("extInfo") or {}
        if not isinstance(ext, dict):
            continue
        banners = ext.get("banners") or []
        if not isinstance(banners, list):
            continue
        for raw in banners:
            if not isinstance(raw, dict):
                continue
            pic = _upgrade_url(raw.get("pic"))
            if not pic.startswith("https://"):
                continue
            try:
                target_type = int(str(raw.get("targetType")))
            except (TypeError, ValueError):
                continue
            if target_type != 1000:
                continue
            target_id = _raw_text(raw.get("targetId"))
            if not target_id.isdigit() or int(target_id) <= 0:
                continue
            title = _clean_text(raw.get("typeTitle")) or _clean_text(raw.get("mainTitle"))
            items.append({"imageURL": pic, "title": title, "playlistID": target_id})
    return items


def _banner_cache_items(cache: dict) -> list[dict]:
    body = _section_body(cache, "banner")
    if body is None:
        body = _unwrap_cache_payload(cache)
    if not isinstance(body, list):
        return []
    out: list[dict] = []
    for item in body:
        if not isinstance(item, dict):
            continue
        out.append({
            "imageURL": _upgrade_url(item.get("imageURL")),
            "title": _raw_text(item.get("title")),
            "playlistID": _raw_text(item.get("playlistID")),
        })
    return out


def compare_order(kind: str, source_raw: bytes, cache_raw: bytes) -> dict:
    source = json.loads(source_raw.decode("utf-8"))
    cache = json.loads(cache_raw.decode("utf-8"))
    base = {
        "kind": kind,
        "captured_at": _iso_now(),
        "source_sha256": _sha256(source_raw),
        "cache_sha256": _sha256(cache_raw),
    }

    # ── S1：酷我热歌 / 最新单曲（保持原有口径） ─────────────────────────────
    if kind in ("kuwoHot", "latest"):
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
        else:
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
            dated = [r for r in unique if r["date"]]
            undated = [r for r in unique if not r["date"]]
            dated_sorted = sorted(dated, key=lambda r: r["date"], reverse=True)
            expected = [r["id"] for r in dated_sorted + undated]

        common = min(len(expected), len(actual))
        mismatches = [
            {"index": i, "expected": expected[i], "actual": actual[i]}
            for i in range(common) if expected[i] != actual[i]
        ]
        order_equal = not mismatches and len(expected) == len(actual)
        return {**base, "expected_count": len(expected), "actual_count": len(actual),
                "compared": common, "order_equal": order_equal,
                "first_mismatch": mismatches[0] if mismatches else None,
                "mismatch_count": len(mismatches),
                "expected_head": expected[:10], "actual_head": actual[:10],
                "ok": order_equal}

    # ── S2：Banner（cache vs 源可用项：count/title/imageURL/playlistID） ─────
    if kind == "banner":
        expected_items = _banner_source_items(source)
        actual_items = _banner_cache_items(cache)
        titles_match = [i["title"] for i in expected_items] == [i["title"] for i in actual_items]
        urls_match = [i["imageURL"] for i in expected_items] == [i["imageURL"] for i in actual_items]
        ids_match = [i["playlistID"] for i in expected_items] == [i["playlistID"] for i in actual_items]
        first_mismatch = None
        for index in range(min(len(expected_items), len(actual_items))):
            if expected_items[index] != actual_items[index]:
                first_mismatch = {"index": index, "expected": expected_items[index],
                                  "actual": actual_items[index]}
                break
        if first_mismatch is None and len(expected_items) != len(actual_items):
            first_mismatch = {"index": min(len(expected_items), len(actual_items)),
                              "expected": None if len(expected_items) < len(actual_items) else "row",
                              "actual": None if len(actual_items) < len(expected_items) else "row"}
        count_match = len(expected_items) == len(actual_items)
        ok = bool(actual_items) and count_match and titles_match and urls_match and ids_match
        return {**base,
                "cache_count": len(actual_items), "source_usable_count": len(expected_items),
                "count_match": count_match, "titles_match": titles_match,
                "image_urls_match": urls_match, "playlist_ids_match": ids_match,
                "first_mismatch": first_mismatch, "ok": ok,
                "cache_titles": [i["title"] for i in actual_items[:5]],
                "source_titles": [i["title"] for i in expected_items[:5]],
                "cache_head": actual_items[:5], "source_head": expected_items[:5]}

    # ── S2：网易热歌 / 歌单列表 / 详情（官方原序 id 对照） ─────────────────────
    if kind == "neteaseHot":
        expected = _netease_source_ids(_netease_tracks(source))
        body = _section_body(cache, "neteaseHot")
        if not isinstance(body, dict):
            body = _unwrap_cache_payload(cache) or {}
        actual = _track_ids(body.get("songs") or [])
        common = min(len(expected), len(actual))
        mismatches = [{"index": i, "expected": expected[i], "actual": actual[i]}
                      for i in range(common) if expected[i] != actual[i]]
        order_equal = not mismatches and len(expected) == len(actual) and bool(actual)
        return {**base, "expected_count": len(expected), "actual_count": len(actual),
                "compared": common, "order_equal": order_equal,
                "full_match": len(expected) == len(actual),
                "first_mismatch": mismatches[0] if mismatches else None,
                "mismatch_count": len(mismatches),
                "expected_head": expected[:10], "actual_head": actual[:10],
                "ok": order_equal}

    if kind == "neteasePlaylists":
        raw_items = source.get("playlists") or []
        expected = [_positive_id(item.get("id")) for item in raw_items
                    if isinstance(item, dict) and _positive_id(item.get("id"))
                    and _clean_text(item.get("name"))]
        body = _unwrap_cache_payload(cache) or {}
        items = body.get("items") if isinstance(body, dict) else body
        actual = [_raw_text(item.get("id")) for item in (items or [])
                  if isinstance(item, dict) and _raw_text(item.get("id"))]
        common = min(len(expected), len(actual))
        mismatches = [{"index": i, "expected": expected[i], "actual": actual[i]}
                      for i in range(common) if expected[i] != actual[i]]
        order_equal = not mismatches and len(expected) == len(actual) and bool(actual)
        return {**base, "expected_count": len(expected), "actual_count": len(actual),
                "compared": common, "order_equal": order_equal,
                "full_match": len(expected) == len(actual),
                "first_mismatch": mismatches[0] if mismatches else None,
                "mismatch_count": len(mismatches),
                "expected_head": expected[:10], "actual_head": actual[:10],
                "ok": order_equal}

    if kind == "neteaseDetail":
        expected = _netease_source_ids(_netease_tracks(source))
        body = _unwrap_cache_payload(cache) or {}
        actual = _track_ids(body.get("songs") or []) if isinstance(body, dict) else []
        # 详情页最多取 100 首（请求 n=100）；源曲目更多时按前缀对照。
        expected_prefix = expected[:max(len(actual), 100)] if expected else []
        compared_expected = expected_prefix[:len(actual)]
        mismatches = [{"index": i, "expected": compared_expected[i], "actual": actual[i]}
                      for i in range(len(compared_expected)) if compared_expected[i] != actual[i]]
        order_equal = bool(actual) and not mismatches and actual == compared_expected
        return {**base, "expected_count": len(expected), "actual_count": len(actual),
                "compared": len(compared_expected), "order_equal": order_equal,
                "full_match": actual == expected,
                "first_mismatch": mismatches[0] if mismatches else None,
                "mismatch_count": len(mismatches),
                "expected_head": expected[:10], "actual_head": actual[:10],
                "ok": order_equal}

    # ── S2：B 站榜单（musicID 顺序 + rank/title/singer/album/heat/cover 字段） ──
    if kind in ("biliHot", "biliCreation"):
        expected_rows = _bili_source_rows(source)
        actual_rows = _bili_cache_rows(_bili_cache_items(cache))
        fields = ("title", "singer", "album", "heat", "rank", "coverURL")
        mismatches: list[dict] = []
        common = min(len(expected_rows), len(actual_rows))
        for i in range(common):
            exp, act = expected_rows[i], actual_rows[i]
            if exp["musicID"] != act["musicID"]:
                mismatches.append({"index": i, "field": "musicID",
                                   "expected": exp["musicID"], "actual": act["musicID"]})
                continue
            for field in fields:
                if exp[field] != act[field]:
                    mismatches.append({"index": i, "field": field,
                                       "expected": exp[field], "actual": act[field]})
        order_mismatches = [m for m in mismatches if m["field"] == "musicID"]
        order_equal = not order_mismatches and len(actual_rows) <= len(expected_rows) and bool(actual_rows)
        fields_equal = not mismatches
        return {**base,
                "expected_count": len(expected_rows), "actual_count": len(actual_rows),
                "compared": common, "order_equal": order_equal, "fields_equal": fields_equal,
                "full_match": len(expected_rows) == len(actual_rows),
                "first_mismatch": mismatches[0] if mismatches else None,
                "mismatch_count": len(mismatches),
                "expected_head": [row["musicID"] for row in expected_rows[:10]],
                "actual_head": [row["musicID"] for row in actual_rows[:10]],
                "ok": order_equal and fields_equal}

    raise ValueError(f"unknown kind: {kind}")


# ── B 站展示身份对照（D14b：scan_rows manifest + 榜单缓存 → bili-identity.json） ─────

_SCAN_DETAIL = re.compile(
    r"^『(?P<title>.*?)』/『(?P<singer>.*?)』.*?打开=(?P<opened>True|False) "
    r"标题=(?P<title_ok>True|False) 歌手=(?P<singer_ok>True|False) 封面=(?P<cover>.*)$")
_SCORE = re.compile(r"(?P<score>\d+(?:\.\d+)?)@(?P<t>[\d.]+)s")
_FLIP_SUFFIX = " 先对后错!"


def _norm_text(text: str) -> str:
    return re.sub(r"[\s·・,，。.!！?？\-—_/]+", "", text or "").lower()


def _title_matches(ocr_title: str, chart_title: str) -> bool:
    ocr = _norm_text(ocr_title)
    chart = _norm_text(chart_title)
    if not ocr or not chart:
        return False
    return chart.startswith(ocr) or ocr.startswith(chart) or chart[:6] == ocr[:6]


def _singer_matches(ocr_singer: str, chart_singer: str) -> bool:
    first = (ocr_singer or "").split("·")[0].split("|")[0]
    ocr = _norm_text(first)
    chart = _norm_text(chart_singer)
    if not chart:
        return not ocr
    if not ocr:
        return False
    return chart.startswith(ocr[:4]) or ocr.startswith(chart[:4]) or chart[:2] in ocr


def compare_bili_identity(chart_cache_path: Path, manifest_path: Path, tag: str = "BILI",
                          cover_threshold: float = 0.75,
                          ids: dict | None = None) -> dict:
    """把 D14b 的 `scan_rows` / 队列 / MiniPlayer 结果与榜单缓存逐行对照，产出 `bili-identity.json`。

    - `scan_rows` 结果（`<tag>.<n>`）：解析 `『title』/『singer』 ... 打开=... 标题=... 歌手=... 封面=score@t/...`；
    - 与 `bili-chart-<id>.json`（或 `section-bilibiliChart.json`）的 B 站行按标题/歌手归一化对齐；
    - 封面分 `cover_series` 全 ≥ 阈值且无「先对后错」= 封面身份稳定；无封面分数的行不计入 cover_scored_rows；
    - 队列/播放页/MiniPlayer 结果取 manifest 里固定 id（可覆盖）：`queue_origin` 命中「来自榜单」、
      `queue_title`/`mini_title`/`player_title` 为 `expect_var` 命中、`tap_row` 为点中行。
    """
    chart_cache = json.loads(chart_cache_path.read_text(encoding="utf-8"))
    chart_rows = _bili_cache_rows(_bili_cache_items(chart_cache))
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    results = manifest.get("results") or []
    by_id = {str(row.get("id")): row for row in results if isinstance(row, dict)}
    ids = ids or {}
    queue_origin_id = ids.get("queue_origin_id") or "d14b-queue-origin"
    queue_title_id = ids.get("queue_title_id") or "d14b-queue-title"
    mini_title_id = ids.get("mini_title_id") or "d14b-mini-title"
    player_title_id = ids.get("player_title_id") or "d14b-player-title"
    tap_row_id = ids.get("tap_row_id") or "d14b-tap-row"
    scan_ids = sorted(
        (rid for rid in by_id if re.fullmatch(re.escape(tag) + r"\.\d+", rid)),
        key=lambda rid: int(rid.rsplit(".", 1)[1]))

    rows: list[dict] = []
    for rid in scan_ids:
        detail = str(by_id[rid].get("detail") or "")
        flip = detail.endswith(_FLIP_SUFFIX)
        if flip:
            detail = detail[:-len(_FLIP_SUFFIX)]
        match = _SCAN_DETAIL.match(detail)
        if not match:
            rows.append({"result_id": rid, "parsed": False, "detail": detail,
                         "opened": False, "title_ok": False, "singer_ok": False,
                         "cover_scores": [], "cover_ok": False, "flip": flip,
                         "title_match": False, "singer_match": False})
            continue
        ocr_title = match.group("title")
        ocr_singer = match.group("singer")
        scores = [{"t": float(m.group("t")), "score": float(m.group("score"))}
                  for m in _SCORE.finditer(match.group("cover"))]
        cover_scored = bool(scores)
        cover_ok = (not cover_scored) or (
            all(item["score"] >= cover_threshold for item in scores)
            and not (len(scores) >= 2 and scores[0]["score"] >= cover_threshold
                     and any(item["score"] < cover_threshold for item in scores[1:])))
        row_flip = flip or (len(scores) >= 2 and scores[0]["score"] >= cover_threshold
                            and any(item["score"] < cover_threshold for item in scores[1:]))
        # 与榜单缓存对齐：按标题匹配优先，否则按 OCR 顺序同下标做保守对照（仍要求标题/歌手匹配）。
        chart_row = None
        for candidate in chart_rows:
            if _title_matches(ocr_title, candidate["title"]):
                chart_row = candidate
                break
        if chart_row is None and len(rows) < len(chart_rows):
            chart_row = chart_rows[len(rows)]
        title_match = bool(chart_row) and _title_matches(ocr_title, chart_row["title"])
        singer_match = bool(chart_row) and _singer_matches(ocr_singer, chart_row["singer"])
        rows.append({
            "result_id": rid,
            "parsed": True,
            "ocr_title": ocr_title,
            "ocr_singer": ocr_singer,
            "chart_music_id": chart_row["musicID"] if chart_row else None,
            "chart_title": chart_row["title"] if chart_row else None,
            "chart_singer": chart_row["singer"] if chart_row else None,
            "chart_rank": chart_row["rank"] if chart_row else None,
            "chart_cover": chart_row["coverURL"] if chart_row else None,
            "title_match": title_match,
            "singer_match": singer_match,
            "opened": match.group("opened") == "True",
            "title_ok": match.group("title_ok") == "True",
            "singer_ok": match.group("singer_ok") == "True",
            "cover_scores": scores,
            "cover_scored": cover_scored,
            "cover_ok": cover_ok,
            "flip": row_flip,
        })

    def _result_ok(result_id: str, needle: str = "") -> bool:
        row = by_id.get(result_id)
        if not row or not row.get("ok"):
            return False
        detail = str(row.get("detail") or "")
        return (needle in detail) if needle else True

    queue_origin = by_id.get(queue_origin_id) or {}
    queue_title = by_id.get(queue_title_id) or {}
    mini_title = by_id.get(mini_title_id) or {}
    player_title = by_id.get(player_title_id) or {}
    tap_row = by_id.get(tap_row_id) or {}
    tap_match = re.search(r"『(.*?)』", str(tap_row.get("detail") or ""))
    queue = {
        "origin_ok": _result_ok(queue_origin_id, "来自榜单"),
        "origin_detail": str(queue_origin.get("detail") or ""),
        "current_title_ok": _result_ok(queue_title_id),
        "current_title_detail": str(queue_title.get("detail") or ""),
        "rows_include_current": _result_ok(queue_title_id),
        "tap_row_title": tap_match.group(1) if tap_match else None,
    }
    mini = {"title_ok": _result_ok(mini_title_id),
            "detail": str(mini_title.get("detail") or "")}
    player = {"title_ok": _result_ok(player_title_id),
              "detail": str(player_title.get("detail") or "")}
    preview_cover = (manifest.get("files") or [])
    row_cover_pngs = [path for path in preview_cover if re.search(rf"{re.escape(tag)}_r\d+_row\.png$", str(path))]

    rows_checked = len(rows)
    cover_scored_rows = sum(1 for row in rows if row.get("cover_scored"))
    all_opened = bool(rows) and all(row.get("opened") for row in rows)
    all_title_ok = bool(rows) and all(row.get("title_ok") for row in rows)
    all_singer_ok = bool(rows) and all(row.get("singer_ok") for row in rows)
    all_title_match = bool(rows) and all(row.get("title_match") for row in rows)
    all_singer_match = bool(rows) and all(row.get("singer_match") for row in rows)
    scored_rows = [row for row in rows if row.get("cover_scored")]
    all_cover_ok = all(row.get("cover_ok") for row in scored_rows) if scored_rows else False
    flip_count = sum(1 for row in rows if row.get("flip"))
    scanned_titles = [row.get("ocr_title") for row in rows]
    historical = any("雨爱" in str(title or "") for title in scanned_titles)
    ok = (rows_checked >= 1 and all_opened and all_title_ok and all_singer_ok
          and all_title_match and all_singer_match and cover_scored_rows >= 1
          and all_cover_ok and flip_count == 0
          and queue["origin_ok"] and queue["current_title_ok"] and mini["title_ok"])
    return {
        "ok": ok,
        "captured_at": _iso_now(),
        "tag": tag,
        "chart_cache": str(chart_cache_path),
        "chart_rows": len(chart_rows),
        "rows_checked": rows_checked,
        "cover_scored_rows": cover_scored_rows,
        "all_opened": all_opened,
        "all_title_ok": all_title_ok,
        "all_singer_ok": all_singer_ok,
        "all_title_match": all_title_match,
        "all_singer_match": all_singer_match,
        "all_cover_ok": all_cover_ok,
        "flip_count": flip_count,
        "historical_sample_present": historical,
        "scanned_titles": scanned_titles,
        "row_cover_pngs": row_cover_pngs,
        "rows": rows,
        "queue": queue,
        "mini": mini,
        "player": player,
        "manifest": str(manifest_path),
    }


# ── Banner 轮播/Reduce Motion 判定（两张同区域截图差分；cv2 延迟导入） ─────────────

def compare_banner_rotation(shot_a: Path, shot_b: Path, region: tuple[float, float, float, float],
                            banner_count: int | None, reduce_motion: bool) -> dict:
    try:
        import cv2  # type: ignore
    except Exception as exc:  # noqa: BLE001 - 依赖缺失要明说，不假装通过
        raise RuntimeError(f"需要 cv2 才能做 Banner 截图差分：{exc}") from exc
    image_a = cv2.imread(str(shot_a))
    image_b = cv2.imread(str(shot_b))
    if image_a is None or image_b is None:
        raise RuntimeError(f"读不到截图：{shot_a} / {shot_b}")
    height, width = image_a.shape[:2]
    x1 = max(0, min(width - 1, int(region[0] * width)))
    y1 = max(0, min(height - 1, int(region[1] * height)))
    x2 = max(x1 + 1, min(width, int(region[2] * width)))
    y2 = max(y1 + 1, min(height, int(region[3] * height)))
    crop_a = image_a[y1:y2, x1:x2]
    crop_b = image_b[y1:y2, x1:x2]
    if crop_a.shape != crop_b.shape:
        # 尺寸不同（不应发生）：缩到较小者再比
        h = min(crop_a.shape[0], crop_b.shape[0])
        w = min(crop_a.shape[1], crop_b.shape[1])
        crop_a = crop_a[:h, :w]
        crop_b = crop_b[:h, :w]
    diff = cv2.absdiff(crop_a, crop_b)
    gray = cv2.cvtColor(diff, cv2.COLOR_BGR2GRAY)
    changed_ratio = float((gray > 12).mean())
    mean_abs = float(gray.mean())
    changed = changed_ratio > 0.01 or mean_abs > 2.0
    expected_auto = bool(banner_count is None or banner_count >= 2) and not reduce_motion
    single_banner = banner_count == 1
    if single_banner:
        ok = not changed
    elif reduce_motion:
        ok = not changed
    else:
        ok = changed
    return {
        "ok": ok,
        "captured_at": _iso_now(),
        "shots": [str(shot_a), str(shot_b)],
        "region": list(region),
        "banner_count": banner_count,
        "reduce_motion": reduce_motion,
        "expected_auto_advance": expected_auto,
        "single_banner": single_banner,
        "changed": changed,
        "changed_pixel_ratio": round(changed_ratio, 4),
        "mean_abs_diff": round(mean_abs, 2),
    }


# ── 设备入口 ───────────────────────────────────────────────────────────────────

async def main_async(args) -> int:
    if args.order_compare_json:
        if not (args.kind and args.source_raw and args.cache_file):
            print("--order-compare-json 需要 --kind/--source-raw/--cache-file", file=sys.stderr)
            return 2
        result = compare_order(args.kind, Path(args.source_raw).read_bytes(),
                               Path(args.cache_file).read_bytes())
        _write(args.order_compare_json, result)
        return 0 if result.get("ok") else 1

    if args.bili_identity_json:
        if not (args.chart_cache and args.scan_manifest):
            print("--bili-identity-json 需要 --chart-cache/--scan-manifest", file=sys.stderr)
            return 2
        result = compare_bili_identity(
            Path(args.chart_cache), Path(args.scan_manifest), tag=args.tag,
            ids={
                "queue_origin_id": args.queue_origin_id,
                "queue_title_id": args.queue_title_id,
                "mini_title_id": args.mini_title_id,
                "player_title_id": args.player_title_id,
                "tap_row_id": args.tap_row_id,
            })
        _write(args.bili_identity_json, result)
        return 0 if result["ok"] else 1

    if args.banner_rotation_json:
        if not (args.shot_a and args.shot_b):
            print("--banner-rotation-json 需要 --shot-a/--shot-b", file=sys.stderr)
            return 2
        region = tuple(float(part) for part in args.region.split(","))
        if len(region) != 4:
            print("--region 需要 x1,y1,x2,y2（0..1）", file=sys.stderr)
            return 2
        try:
            result = compare_banner_rotation(
                Path(args.shot_a), Path(args.shot_b), region,
                args.banner_count, bool(args.reduce_motion))
        except RuntimeError as exc:
            print(f"✘ {exc}", file=sys.stderr)
            return 2
        _write(args.banner_rotation_json, result)
        return 0 if result["ok"] else 1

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
        if args.remove_cache_prefix:
            report = await remove_cache_prefix(svc, args.remove_cache_prefix)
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
    parser.add_argument("--remove-cache-prefix", action="append", default=[],
                        help="只删 Discover/ 下文件名以该前缀开头的测试缓存（可多次；D15c/D15d 用）")
    parser.add_argument("--report-json", help="--rewrite-cache-day / --clean-cache / --remove-cache-prefix 的报告输出")
    parser.add_argument("--order-compare-json", help="源顺序/字段 vs 缓存 对照输出")
    parser.add_argument("--kind", choices=("kuwoHot", "latest", "neteaseHot", "neteasePlaylists",
                                           "neteaseDetail", "banner", "biliHot", "biliCreation"))
    parser.add_argument("--source-raw")
    parser.add_argument("--cache-file")
    parser.add_argument("--bili-identity-json", help="D14b 展示身份对照输出（scan manifest + 榜单缓存）")
    parser.add_argument("--chart-cache", help="bili-chart-<id>.json 或 section-bilibiliChart.json")
    parser.add_argument("--scan-manifest", help="d14b/manifest.json")
    parser.add_argument("--tag", default="BILI", help="scan_rows 的 tag（结果 id <tag>.<n>）")
    parser.add_argument("--queue-origin-id", default="d14b-queue-origin")
    parser.add_argument("--queue-title-id", default="d14b-queue-title")
    parser.add_argument("--mini-title-id", default="d14b-mini-title")
    parser.add_argument("--player-title-id", default="d14b-player-title")
    parser.add_argument("--tap-row-id", default="d14b-tap-row")
    parser.add_argument("--banner-rotation-json", help="D16/D16b Banner 轮播/Reduce Motion 判定输出")
    parser.add_argument("--shot-a")
    parser.add_argument("--shot-b")
    parser.add_argument("--region", default="0.0,0.10,1.0,0.40", help="Banner 区域 x1,y1,x2,y2（0..1）")
    parser.add_argument("--banner-count", type=int, default=None)
    parser.add_argument("--reduce-motion", action="store_true")
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
