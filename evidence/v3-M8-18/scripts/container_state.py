#!/usr/bin/env python3
"""只读抓 App 容器计数 / Downloads.json 记录数 / import.log 行数与尾部（M8-18 证据用）。

用法：python evidence/v3-M8-18/scripts/container_state.py <out.json>
只读：HouseArrest listdir / get_file_contents，不改设备文件。
"""
from __future__ import annotations

import asyncio
import json
import sys
from pathlib import Path

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.house_arrest import HouseArrestService

BUNDLE = "com.jz.musichelper"
DIRS = [
    "Documents/Download/Music",
    "Documents/Download/Cover",
    "Documents/Download/Lyrics",
    "Documents/Download_backup",
    "Documents/Cache",
    "tmp/com.jz.musichelper-Inbox",
]


async def _call(value):
    import inspect
    return await value if inspect.isawaitable(value) else value


async def main_async(out_path: str) -> int:
    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown=lockdown, bundle_id=BUNDLE, documents_only=False)
    result: dict = {}
    try:
        for d in DIRS:
            try:
                entries = await _call(svc.listdir(d))
                result[d] = len(entries)
            except Exception as exc:  # noqa: BLE001
                result[d] = f"error: {type(exc).__name__}"
        try:
            data = await _call(svc.get_file_contents("Documents/Data/Downloads.json"))
            parsed = json.loads(data.decode("utf-8", "replace"))
            if isinstance(parsed, dict):
                recs = parsed.get("payload") or parsed.get("records") or parsed.get("items") or parsed.get("downloads")
            else:
                recs = parsed
            result["Documents/Data/Downloads.json"] = "parsed"
            result["Downloads.json.records"] = len(recs) if isinstance(recs, list) else "unknown"
        except Exception as exc:  # noqa: BLE001
            result["Documents/Data/Downloads.json"] = f"error: {type(exc).__name__}"
        try:
            log = (await _call(svc.get_file_contents("Documents/诊断/import.log"))).decode("utf-8", "replace")
            lines = log.splitlines()
            result["import.log.lines"] = len(lines)
            result["import.log.tail"] = lines[-12:]
        except Exception as exc:  # noqa: BLE001
            result["import.log"] = f"error: {type(exc).__name__}"
    finally:
        await svc.close()
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    Path(out_path).write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        raise SystemExit(2)
    raise SystemExit(asyncio.run(main_async(sys.argv[1])))
