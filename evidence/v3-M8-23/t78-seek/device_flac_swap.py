# -*- coding: utf-8 -*-
"""真机 App 容器文件读写（受控验证用）：hash / pull / push。

用法：
    python device_flac_swap.py hash <remote>
    python device_flac_swap.py pull <remote> <local>
    python device_flac_swap.py push <local> <remote>
"""
from __future__ import annotations

import asyncio
import hashlib
import sys
from pathlib import Path

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.house_arrest import HouseArrestService

SERIAL = "00008120-0014286E36C2601E"
BUNDLE = "com.jz.musichelper"


async def main() -> int:
    cmd = sys.argv[1]
    lockdown = await create_using_usbmux(serial=SERIAL)
    svc = await HouseArrestService.create(lockdown=lockdown, bundle_id=BUNDLE,
                                          documents_only=False)
    try:
        if cmd == "hash":
            data = await svc.get_file_contents(sys.argv[2])
            print(len(data), hashlib.sha256(data).hexdigest())
        elif cmd == "pull":
            data = await svc.get_file_contents(sys.argv[2])
            Path(sys.argv[3]).write_bytes(data)
            print("pulled", len(data), hashlib.sha256(data).hexdigest())
        elif cmd == "push":
            data = Path(sys.argv[2]).read_bytes()
            await svc.set_file_contents(sys.argv[3], data)
            back = await svc.get_file_contents(sys.argv[3])
            print("pushed", len(data), "readback", len(back),
                  "equal", back == data,
                  "sha256", hashlib.sha256(back).hexdigest())
        else:
            return 2
    finally:
        await svc.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
