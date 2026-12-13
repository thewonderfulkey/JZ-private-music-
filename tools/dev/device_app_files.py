"""看设备上某个 App 的容器文件（HouseArrest，documents_only=False）。

用法：
    python tools/dev/device_app_files.py com.jz.musichelper ls Documents/Data
    python tools/dev/device_app_files.py com.jz.musichelper cat Documents/Data/Favorites.json
    python tools/dev/device_app_files.py com.jz.musichelper stat Documents/Data/Favorites.json

只做只读查看；不提供写操作。
"""
from __future__ import annotations

import asyncio
import inspect
import sys

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.house_arrest import HouseArrestService


async def _call(value):
    if inspect.isawaitable(value):
        return await value
    return value


async def main_async() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    bundle = sys.argv[1]
    cmd = sys.argv[2]
    lockdown = await create_using_usbmux()
    service = await HouseArrestService.create(lockdown=lockdown, bundle_id=bundle,
                                              documents_only=False)
    try:
        if cmd == "ls":
            path = sys.argv[3] if len(sys.argv) > 3 else "Documents"
            for name in await _call(service.listdir(path)):
                print(name)
        elif cmd == "cat":
            data = await _call(service.get_file_contents(sys.argv[3]))
            sys.stdout.buffer.write(data)
        elif cmd == "stat":
            print(await _call(service.stat(sys.argv[3])))
        else:
            print(f"未知命令：{cmd}")
            return 2
    finally:
        await service.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main_async()))
