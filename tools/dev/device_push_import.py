#!/usr/bin/env python3
"""把本地音频文件推进真机 App 的「JZ 音乐」目录（Documents），供 App 内「从 App 目录导入」用。

写入范围：只写 Documents 下你点名的文件（默认带 `jzimp-` 前缀），不碰其它目录。
用法：
    py -3.14 tools/dev/device_push_import.py --list
    py -3.14 tools/dev/device_push_import.py --push tools/dev/import-fixtures/*.mp3
    py -3.14 tools/dev/device_push_import.py --clean        # 只删 jzimp- 前缀的
"""
from __future__ import annotations

import argparse
import asyncio
import sys
from pathlib import Path

BUNDLE = "com.jz.musichelper"
PREFIX = "jzimp-"


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.clean:
            removed = 0
            for name in await svc.listdir("/Documents"):
                if name.startswith(PREFIX):
                    await svc.rm(f"/Documents/{name}")
                    removed += 1
            print(f"removed={removed}")
            return 0
        if args.list:
            names = sorted(await svc.listdir("/Documents"))
            for name in names:
                print(name)
            return 0
        pushed = 0
        for raw in args.push:
            local = Path(raw)
            if not local.is_file():
                print(f"skip missing: {local}", file=sys.stderr)
                continue
            remote = f"/Documents/{PREFIX}{local.name}"
            await svc.push(str(local), remote)
            size = (await svc.stat(remote)).get("st_size")
            print(f"pushed {remote} bytes={size}")
            pushed += 1
        print(f"pushed={pushed}")
        return 0
    finally:
        await svc.close()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--clean", action="store_true")
    parser.add_argument("--push", nargs="*", default=[])
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
