#!/usr/bin/env python3
"""Read-only device container snapshot for v3-M8-10 install verification."""
from __future__ import annotations

import asyncio
import datetime
import inspect
import json
import sys
from pathlib import Path

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.house_arrest import HouseArrestService

BUNDLE = "com.jz.musichelper"


async def call(value):
    if inspect.isawaitable(value):
        return await value
    return value


async def walk(svc, root: str, rel: str = "") -> tuple[int, int]:
    count = 0
    total = 0
    try:
        names = await call(svc.listdir(root))
    except Exception:
        return 0, 0
    for name in names:
        path = root + "/" + name
        try:
            st = await call(svc.stat(path))
        except Exception:
            continue
        if st.get("st_ifmt") == "S_IFDIR":
            c, b = await walk(svc, path, rel + "/" + name)
            count += c
            total += b
        else:
            count += 1
            total += int(st.get("st_size") or 0)
    return count, total


async def main() -> int:
    out = Path(sys.argv[1])
    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE, documents_only=False)
    try:
        dirs = {}
        total_files = 0
        total_bytes = 0
        for path in ["Documents/Download/Music", "Documents/Download/Cover",
                     "Documents/Download/Lyrics", "Documents/Download_backup"]:
            count, size = await walk(svc, "/" + path)
            dirs[path] = {"count": count, "bytes": size}
            total_files += count
            total_bytes += size

        records = None
        try:
            raw = await call(svc.get_file_contents("/Documents/Data/Downloads.json"))
            payload = json.loads(raw.decode("utf-8")).get("payload", [])
            records = len(payload)
        except Exception as exc:  # noqa: BLE001
            records = f"error: {exc}"

        backup_entries = []
        try:
            backup_entries = await call(svc.listdir("/Documents/Download_backup"))
        except Exception:
            pass

        report = {
            "captured_at": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
            "bundle": BUNDLE,
            "directories": dirs,
            "total_files": total_files,
            "total_bytes": total_bytes,
            "download_records": records,
            "backup_entries": len(backup_entries),
            "note": "read-only pre/post install snapshot; no device data modified",
        }
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(report, ensure_ascii=False, indent=2))
    finally:
        await svc.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
