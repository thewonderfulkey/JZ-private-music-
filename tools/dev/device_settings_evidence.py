#!/usr/bin/env python3
"""M5 片 4 设置页真机走查的只读取证：从 App 容器拉设置/启动阶段/数据计数/导出文件。

只读（HouseArrest pull / listdir），不改设备任何文件。

用法：
    py -3.14 tools/dev/device_settings_evidence.py --snapshot-json out.json
    py -3.14 tools/dev/device_settings_evidence.py --export-proof-json out.json \
        --export-name "favorites-2026-12-15T00-30-00Z.json"
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import inspect
import json
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

BUNDLE = "com.jz.musichelper"


def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


async def _call(value):
    if inspect.isawaitable(value):
        return await value
    return value


async def pull_bytes(svc, relative_path: str) -> bytes | None:
    dst = Path(tempfile.gettempdir()) / ("set_ev_" + hashlib.sha1(relative_path.encode()).hexdigest())
    try:
        await svc.pull("/Documents/" + relative_path, str(dst))
        return dst.read_bytes()
    except Exception:
        return None
    finally:
        try:
            dst.unlink()
        except OSError:
            pass


def payload_of(raw: bytes | None):
    if raw is None:
        return None
    try:
        obj = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return {"_raw_bytes": len(raw)}
    if isinstance(obj, dict) and "payload" in obj:
        return obj["payload"]
    return obj


def flatten_settings(payload) -> dict:
    out: dict = {}
    if not isinstance(payload, dict):
        return out
    for key, value in payload.items():
        if isinstance(value, dict) and "kind" in value:
            kind = value["kind"]
            if kind == "data":
                out[key] = {"kind": "data", "base64_bytes_len": len(value.get("data") or "")}
            else:
                out[key] = value.get(kind)
        else:
            out[key] = value
    return out


def favorite_titles(payload) -> list[str]:
    titles: list[str] = []
    for item in payload or []:
        if not isinstance(item, dict):
            continue
        track = item.get("track") if isinstance(item.get("track"), dict) else item
        titles.append(str(track.get("title", "")))
    return titles


def track_titles(items) -> list[str]:
    titles: list[str] = []
    for item in items or []:
        if isinstance(item, dict):
            track = item.get("track") if isinstance(item.get("track"), dict) else item
            titles.append(str(track.get("title", "")))
        elif isinstance(item, str):
            titles.append(item)
    return titles


async def legacy_state(svc) -> dict:
    """旧版数据只读核对：旧 downloads.json 的哈希 + 旧版三个目录的文件数（走查不得动它们）。"""
    raw = await pull_bytes(svc, "downloads.json")
    counts: dict[str, int | None] = {}
    for name in ("Download/Music", "Download/Cover", "Download/Lyrics"):
        try:
            counts[name] = len(list(await _call(svc.listdir("/Documents/" + name))))
        except Exception:  # noqa: BLE001 - 目录不可读就记 None，不伪造
            counts[name] = None
    legacy_count = None
    if raw is not None:
        try:
            payload = json.loads(raw.decode("utf-8"))
            legacy_count = len(payload) if isinstance(payload, list) else None
        except (UnicodeDecodeError, json.JSONDecodeError):
            legacy_count = None
    return {
        "downloads_bytes": None if raw is None else len(raw),
        "downloads_sha256": None if raw is None else hashlib.sha256(raw).hexdigest(),
        "legacy_record_count": legacy_count,
        "file_counts": counts,
    }


async def media_cache_listing(svc) -> dict:
    try:
        names = sorted(str(n) for n in await _call(svc.listdir("/Library/Caches/Media")))
    except Exception as exc:  # noqa: BLE001 - 只读探针：把失败写进证据，不伪造
        return {"exists": False, "error": f"listdir failed: {exc}", "files": []}
    return {"exists": True, "files": names}


async def export_files(svc) -> tuple[list[dict], str | None]:
    try:
        names = await _call(svc.listdir("/Documents/诊断"))
    except Exception as exc:  # noqa: BLE001 - 只读探针：把失败写进证据，不伪造
        return [], f"listdir failed: {exc}"
    files: list[dict] = []
    for name in sorted(str(n) for n in names):
        if not name.lower().endswith(".json"):
            continue
        data = await pull_bytes(svc, "诊断/" + name)
        if data is None:
            files.append({"name": name, "missing": True})
            continue
        files.append({"name": name, "bytes": len(data),
                      "sha256": hashlib.sha256(data).hexdigest()})
    return files, None


async def snapshot(svc) -> dict:
    settings_raw = await pull_bytes(svc, "Data/Settings.json")
    launch_raw = await pull_bytes(svc, "Data/LaunchState.json")
    favorites_raw = await pull_bytes(svc, "Data/Favorites.json")
    search_raw = await pull_bytes(svc, "Data/SearchHistory.json")
    recent_raw = await pull_bytes(svc, "Data/RecentPlays.json")
    recognize_raw = await pull_bytes(svc, "Data/RecognizeHistory.json")
    lyrics_cache_raw = await pull_bytes(svc, "Data/LyricsCache.json")
    exports, export_error = await export_files(svc)
    media_cache = await media_cache_listing(svc)
    legacy = await legacy_state(svc)

    search_payload = payload_of(search_raw)
    recent_payload = payload_of(recent_raw)
    recognize_payload = payload_of(recognize_raw)
    favorites_payload = payload_of(favorites_raw)
    lyrics_payload = payload_of(lyrics_cache_raw)

    return {
        "captured_at": _iso_now(),
        "settings": {
            "exists": settings_raw is not None,
            "raw_bytes": None if settings_raw is None else len(settings_raw),
            "raw_sha256": None if settings_raw is None else hashlib.sha256(settings_raw).hexdigest(),
            "values": flatten_settings(payload_of(settings_raw)),
        },
        "launch_state": {
            "exists": launch_raw is not None,
            "payload": payload_of(launch_raw),
        },
        "favorites": {
            "exists": favorites_raw is not None,
            "bytes": None if favorites_raw is None else len(favorites_raw),
            "sha256": None if favorites_raw is None else hashlib.sha256(favorites_raw).hexdigest(),
            "count": len(favorites_payload) if isinstance(favorites_payload, list) else None,
            "titles": favorite_titles(favorites_payload),
        },
        "search_history": {
            "count": len(search_payload) if isinstance(search_payload, list) else None,
            "items": search_payload if isinstance(search_payload, list) else [],
        },
        "recent_plays": {
            "count": len(recent_payload) if isinstance(recent_payload, list) else None,
            "titles": track_titles(recent_payload if isinstance(recent_payload, list) else []),
        },
        "recognize_history": {
            "count": len(recognize_payload) if isinstance(recognize_payload, list) else None,
            "titles": track_titles(recognize_payload if isinstance(recognize_payload, list) else []),
        },
        "lyrics_cache": {
            "exists": lyrics_cache_raw is not None,
            "count": len(lyrics_payload) if isinstance(lyrics_payload, dict) else None,
        },
        "playback_cache": media_cache,
        "legacy": legacy,
        "exports": exports,
        "exports_error": export_error,
    }


async def clean_exports(svc) -> list[str]:
    """只清掉本次走查导出的 favorites-*.json（测试产物）；`诊断` 里其它文件不动。"""
    try:
        names = sorted(str(n) for n in await _call(svc.listdir("/Documents/诊断")))
    except Exception:  # noqa: BLE001 - 目录不存在/不可读都按无导出处理
        return []
    removed: list[str] = []
    for name in names:
        if name.startswith("favorites-") and name.lower().endswith(".json"):
            try:
                await _call(svc.rm("/Documents/诊断/" + name))
                removed.append(name)
            except Exception:  # noqa: BLE001 - 单文件删失败不影响其余
                pass
    return removed


async def export_proof(svc, export_name: str) -> dict:
    favorites_raw = await pull_bytes(svc, "Data/Favorites.json")
    export_raw = await pull_bytes(svc, "诊断/" + export_name)
    result: dict = {
        "captured_at": _iso_now(),
        "export_name": export_name,
        "source_exists": favorites_raw is not None,
        "export_exists": export_raw is not None,
    }
    if favorites_raw is not None:
        result["source"] = {"bytes": len(favorites_raw),
                            "sha256": hashlib.sha256(favorites_raw).hexdigest()}
    if export_raw is not None:
        result["export"] = {"bytes": len(export_raw),
                            "sha256": hashlib.sha256(export_raw).hexdigest()}
    result["bytes_equal"] = favorites_raw is not None and export_raw is not None \
        and len(favorites_raw) == len(export_raw)
    result["sha256_equal"] = favorites_raw is not None and export_raw is not None \
        and hashlib.sha256(favorites_raw).hexdigest() == hashlib.sha256(export_raw).hexdigest()
    result["ok"] = bool(result["bytes_equal"] and result["sha256_equal"])
    return result


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.snapshot_json:
            _write(args.snapshot_json, await snapshot(svc))
        if args.export_proof_json:
            if not args.export_name:
                print("--export-proof-json 需要 --export-name", file=sys.stderr)
                return 2
            proof = await export_proof(svc, args.export_name)
            _write(args.export_proof_json, proof)
            return 0 if proof["ok"] else 1
        if args.clean_exports:
            removed = await clean_exports(svc)
            _write(args.clean_exports, {"removed": removed})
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
    parser.add_argument("--export-proof-json")
    parser.add_argument("--export-name")
    parser.add_argument("--clean-exports", help="清掉诊断目录里本次导出的 favorites-*.json，写入清理报告 JSON")
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
