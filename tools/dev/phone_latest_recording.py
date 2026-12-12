"""Pull the newest screen recording from the iPhone photo library.

Lists /DCIM recursively with stat() and pulls the newest .MOV that is large
enough to be a screen recording.
"""
from __future__ import annotations

import asyncio
import sys
from pathlib import Path

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.afc import AfcService


async def main() -> None:
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else ".tmp_video_1212/device_rec")
    out_dir.mkdir(parents=True, exist_ok=True)
    lock = await create_using_usbmux(serial="00008120-0014286E36C2601E")
    async with AfcService(lockdown=lock) as afc:
        rows = []
        pending = ["/DCIM"]
        paths: list[str] = []
        while pending:
            current = pending.pop()
            for name in await afc.listdir(current):
                entry = name if name.startswith("/") else f"{current.rstrip('/')}/{name}"
                if await afc.isdir(entry):
                    pending.append(entry)
                elif entry.lower().endswith(".mov"):
                    paths.append(entry)
        for path in paths:
            try:
                st = await afc.stat(path)
            except Exception:  # noqa: BLE001
                continue
            size = st.get("st_size", 0)
            mtime = st.get("st_mtime", 0)
            if size > 1_000_000:
                rows.append((mtime, size, path))
        rows.sort(reverse=True)
        for mtime, size, path in rows[:8]:
            print(f"{mtime}  {size/1e6:8.1f}MB  {path}")
        if not rows:
            print("no recordings found")
            return
        mtime, size, path = rows[0]
        dst = out_dir / Path(path).name
        print(f"pulling {path} -> {dst}")
        await afc.pull(path, str(dst))
        print(f"done {dst} {dst.stat().st_size} bytes")


if __name__ == "__main__":
    asyncio.run(main())
