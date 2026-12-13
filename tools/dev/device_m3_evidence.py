#!/usr/bin/env python3
"""v3-M3 真机取证：只读拉取「播放快照 / 播放缓存 / 数据文件」清单与小文件。

只读保证：只调用 listdir / stat / pull，**不写入、不删除、不改名**设备上的任何文件。

用途：真机冒烟（点歌→出声、锁屏后台、断点恢复）之后跑一次，把「设备此时到底存了什么」
落成可核对的 JSON；截图证明界面，这个 JSON 证明内部状态。

用法：
    python tools/dev/device_m3_evidence.py --out evidence/v3-M3/device/pull
    python tools/dev/device_m3_evidence.py --list-only

产出：
    <out>/manifest.json      设备信息、每个路径的 kind/size/mtime、拉取结果与 sha256
    <out>/files/...          按需拉取的小文件（只拉 .json/.plist/.txt）
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

BUNDLE = "com.jz.musichelper"
UDID = "00008120-0014286E36C2601E"

ROOTS = ("Documents", "Library/Caches/Media")
PULL_SUFFIXES = {".json", ".plist", ".txt"}
MAX_DEPTH = 4
MAX_BYTES = 2 * 1024 * 1024

_INVALID = re.compile(r'[<>:"\\|?*\x00-\x1f]')


def safe_name(remote: str) -> str:
    parts = []
    for part in PurePosixPath(remote).parts:
        if part in ("/", "."):
            continue
        cleaned = _INVALID.sub("_", part).rstrip(" .")
        parts.append(cleaned or "_")
    return "/".join(parts)


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


async def walk(service, root: str, depth: int = 0):
    if depth > MAX_DEPTH:
        return
    try:
        names = await service.listdir(root)
    except Exception as error:  # 目录不存在是正常情况（还没播过就没有快照）
        yield root, "missing", str(error)
        return
    for name in sorted(names):
        if name in (".", "..", ".DS_Store"):
            continue
        remote = f"{root}/{name}"
        try:
            info = await service.stat(remote)
        except Exception as error:
            yield remote, "error", str(error)
            continue
        kind = info.get("st_ifmt", "")
        if kind == "S_IFDIR":
            yield remote, "dir", None
            async for item in walk(service, remote, depth + 1):
                yield item
        else:
            yield remote, "file", info


async def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="evidence/v3-M3/device/pull")
    parser.add_argument("--list-only", action="store_true")
    parser.add_argument("--udid", default=UDID)
    args = parser.parse_args()

    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    out = Path(args.out)
    files_dir = out / "files"
    if not args.list_only:
        files_dir.mkdir(parents=True, exist_ok=True)

    lockdown = await create_using_usbmux(serial=args.udid) if args.udid else await create_using_usbmux()
    service = await HouseArrestService.create(lockdown, BUNDLE)
    info = await lockdown.get_value(key=None)

    entries: list[dict] = []
    counts = {"dir": 0, "file": 0, "missing": 0, "pulled": 0, "skipped": 0, "error": 0}

    for root in ROOTS:
        async for remote, kind, detail in walk(service, root):
            rel = remote.lstrip("./")
            if kind == "dir":
                counts["dir"] += 1
                entries.append({"remote": rel, "kind": "dir"})
                continue
            if kind == "missing":
                counts["missing"] += 1
                entries.append({"remote": rel, "kind": "missing", "detail": detail})
                continue
            if kind == "error":
                counts["error"] += 1
                entries.append({"remote": rel, "kind": "error", "detail": detail})
                continue

            counts["file"] += 1
            entry = {"remote": rel, "kind": "file"}
            size = int(detail.get("st_size", 0))
            entry["size"] = size
            mtime = detail.get("st_mtime")
            entry["mtime"] = mtime.isoformat() if hasattr(mtime, "isoformat") else str(mtime)

            suffix = PurePosixPath(rel).suffix.lower()
            if args.list_only:
                entry["skipped"] = "list-only"
                counts["skipped"] += 1
            elif size > MAX_BYTES:
                entry["skipped"] = f"size>{MAX_BYTES}"
                counts["skipped"] += 1
            elif suffix not in PULL_SUFFIXES:
                entry["skipped"] = f"suffix:{suffix or '-'}"
                counts["skipped"] += 1
            else:
                local = files_dir / safe_name(rel)
                local.parent.mkdir(parents=True, exist_ok=True)
                try:
                    await service.pull(remote, str(local), progress_bar=False)
                    entry["local"] = str(local.relative_to(out))
                    entry["sha256"] = sha256_of(local)
                    counts["pulled"] += 1
                except Exception as error:
                    entry["error"] = str(error)
                    counts["error"] += 1
            entries.append(entry)

    manifest = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "bundle_id": BUNDLE,
        "device": {
            "udid": info.get("UniqueDeviceID"),
            "name": info.get("DeviceName"),
            "product": info.get("ProductType"),
            "os": info.get("ProductVersion"),
        },
        "mode": "list-only" if args.list_only else "pull",
        "roots": list(ROOTS),
        "counts": counts,
        "entries": entries,
    }
    out.mkdir(parents=True, exist_ok=True)
    (out / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(json.dumps(counts, ensure_ascii=False))
    print(f"写入 {out / 'manifest.json'}")
    return 0


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
