"""全量对账：真机每个音乐文件的 SHA1（AFC 计算）与电脑落盘文件的 SHA1 逐个比对。

只读设备：只调用 get_file_hash / listdir，不写入设备。
产出：Download_backup/hash-verify-report.json
"""
from __future__ import annotations

import asyncio
import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

BUNDLE = "com.jz.musichelper"
REMOTE_ROOT = "Documents/Download/Music"
DEST = Path("Download_backup")


def sha1_file(path: Path) -> str:
    digest = hashlib.sha1()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


async def main() -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    service = await HouseArrestService.create(lockdown, BUNDLE)

    entries: list[tuple[str, str]] = []
    stack = [(REMOTE_ROOT, "")]
    while stack:
        remote_dir, rel_dir = stack.pop()
        for name in sorted(await service.listdir(remote_dir)):
            if name in (".", ".."):
                continue
            remote = f"{remote_dir}/{name}"
            rel = f"{rel_dir}/{name}" if rel_dir else name
            if await service.isdir(remote):
                stack.append((remote, rel))
            else:
                entries.append((remote, rel))

    mismatches: list[dict] = []
    checked = 0
    total_bytes = 0
    for index, (remote, rel) in enumerate(sorted(entries, key=lambda item: item[1]), start=1):
        local = DEST / rel
        if not local.is_file():
            mismatches.append({"file": rel, "reason": "missing-local"})
            continue
        remote_hash = await service.get_file_hash(remote)
        remote_hex = remote_hash.hex() if isinstance(remote_hash, (bytes, bytearray)) else str(remote_hash)
        local_hex = sha1_file(local)
        checked += 1
        total_bytes += local.stat().st_size
        if remote_hex != local_hex:
            mismatches.append({"file": rel, "reason": "sha1", "remote": remote_hex, "local": local_hex})
        if index % 25 == 0 or index == len(entries):
            print(f"[{index}/{len(entries)}] 已核 {checked}，不一致 {len(mismatches)}", flush=True)

    report = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "device": {"udid": getattr(lockdown, "udid", None)},
        "checked": checked,
        "total_files": len(entries),
        "total_bytes": total_bytes,
        "mismatches": mismatches,
    }
    (DEST / "hash-verify-report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(json.dumps({"checked": checked, "mismatches": len(mismatches), "bytes": total_bytes}), flush=True)
    return 0 if not mismatches else 1


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
