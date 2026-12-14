#!/usr/bin/env python3
"""M5 片 3 真机走查的只读取证：从 App 容器拉记录 / 队列 / 文件哈希，写成证据 JSON。

只读（HouseArrest pull / listdir），不改设备任何文件。

用法：
    py -3.14 tools/dev/device_import_evidence.py --queue-json out.json
    py -3.14 tools/dev/device_import_evidence.py --records-json out.json
    py -3.14 tools/dev/device_import_evidence.py --record-json out.json --title 导入测试一X
    py -3.14 tools/dev/device_import_evidence.py --file-hashes-json out.json \
        --paths "Download/Music/a.mp3" "Download/Lyrics/a.lrc"
    py -3.14 tools/dev/device_import_evidence.py --text-json out.json \
        --path "Download/Lyrics/a.lrc"
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

BUNDLE = "com.jz.musichelper"


async def pull_bytes(svc, relative_path: str) -> bytes | None:
    dst = Path(tempfile.gettempdir()) / ("imp_ev_" + hashlib.sha1(relative_path.encode()).hexdigest())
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


async def new_records(svc) -> list[dict]:
    raw = await pull_bytes(svc, "Data/Downloads.json")
    if not raw:
        return []
    payload = json.loads(raw.decode("utf-8")).get("payload") or []
    out: list[dict] = []
    for item in payload:
        track = item.get("displayTrack") or {}
        meta = (item.get("song") or {}).get("meta") or {}
        out.append({
            "id": item.get("id"),
            "title": track.get("title"),
            "artists": track.get("artists"),
            "album": track.get("album"),
            "duration": track.get("duration"),
            "coverURL": track.get("coverURL"),
            "fileName": item.get("fileName"),
            "localPath": item.get("localPath"),
            "origin": item.get("origin"),
            "status": item.get("status"),
            "locked": meta.get("locked") or [],
            "source": meta.get("source"),
            "matchedPlatform": meta.get("matchedPlatform"),
            "matchedID": meta.get("matchedID"),
        })
    return out


async def queue_tasks(svc) -> list[dict]:
    raw = await pull_bytes(svc, "Data/MetadataQueue.json")
    if not raw:
        return []
    return json.loads(raw.decode("utf-8")).get("payload") or []


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.queue_json:
            tasks = await queue_tasks(svc)
            _write(args.queue_json, tasks)
        if args.records_json:
            records = await new_records(svc)
            result = {"count": len(records),
                      "titles": [r["title"] for r in records],
                      "network_origin_titles": [r["title"] for r in records
                                                if r.get("origin") == "network"],
                      "records": records}
            _write(args.records_json, result)
        if args.record_json:
            records = await new_records(svc)
            if args.title is not None:
                hit = next((r for r in records if args.title in (r.get("title") or "")), None)
            else:
                hit = next((r for r in records if r.get("fileName") == args.file_name), None)
            if hit is None:
                print(f"record not found (title={args.title} file={args.file_name})",
                      file=sys.stderr)
                return 1
            _write(args.record_json, hit)
        if args.file_hashes_json:
            out = {}
            for path in args.paths or []:
                data = await pull_bytes(svc, path)
                out[path] = (None if data is None else
                             {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)})
            _write(args.file_hashes_json, out)
        if args.text_json:
            data = await pull_bytes(svc, args.path)
            if data is None:
                print(f"missing remote path {args.path}", file=sys.stderr)
                return 1
            _write(args.text_json, {"path": args.path,
                                    "sha256": hashlib.sha256(data).hexdigest(),
                                    "text": data.decode("utf-8", errors="replace")})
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
    parser.add_argument("--queue-json")
    parser.add_argument("--records-json")
    parser.add_argument("--record-json")
    parser.add_argument("--title")
    parser.add_argument("--file-name")
    parser.add_argument("--file-hashes-json")
    parser.add_argument("--paths", nargs="*")
    parser.add_argument("--text-json")
    parser.add_argument("--path")
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
