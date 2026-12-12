#!/usr/bin/env python3
"""只读拉取真机上旧版 App 容器的清单与小文件（迁移演练原料）。

只读保证：本工具只调用 listdir / stat / pull，**不写入、不删除、不改名**设备上的任何文件。

用法：
    python tools/dev/device_pull_legacy.py --out .tmp_v3_device/snapshot
    python tools/dev/device_pull_legacy.py --list-only
    python tools/dev/device_pull_legacy.py --max-bytes 4194304 --max-depth 6

产出：
    <out>/manifest.json     远端路径、大小、mtime、sha256（已拉取的）、跳过原因
    <out>/files/...         按需拉取的小文件（路径做 Windows 合法化）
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

# 只拉「记录/索引/配置」类文件；媒体与图片不值得占空间，清单里记大小即可。
PULL_SUFFIXES = {
    ".json", ".jsonl", ".plist", ".txt", ".log", ".state", ".marker", ".db",
}
SKIP_DIRS = {
    "Library/Caches/cover-images",
    "Library/Caches/SleepSounds",
    "Library/Application Support/SleepSounds",
}

_INVALID = re.compile(r'[<>:"\\|?*\x00-\x1f]')


def safe_name(remote: str) -> str:
    """把远端相对路径转成 Windows 合法相对路径（冒号/竖线等替换成 _）。"""
    parts = []
    for part in PurePosixPath(remote).parts:
        if part in ("/", "."):
            continue
        cleaned = _INVALID.sub("_", part).rstrip(" .")
        if not cleaned:
            cleaned = "_"
        parts.append(cleaned)
    return str(Path(*parts)) if parts else "_"


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


async def walk(svc, root: str, max_depth: int):
    """按深度优先返回 (相对路径, 是否目录)；不跟随符号链接。"""
    stack = [(root, 0)]
    while stack:
        current, depth = stack.pop()
        try:
            names = await svc.listdir(current)
        except Exception as error:  # 无权限/特殊目录：记录后继续
            yield current, "error", str(error)
            continue
        for name in names:
            if name in (".", ".."):
                continue
            remote = f"{current}/{name}" if current not in (".", "") else name
            try:
                is_dir = await svc.isdir(remote)
            except Exception:
                is_dir = False
            if is_dir:
                yield remote, "dir", None
                rel = remote.lstrip("./")
                if depth + 1 < max_depth and not any(rel.startswith(d) for d in SKIP_DIRS):
                    stack.append((remote, depth + 1))
            else:
                yield remote, "file", None


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    info = lockdown.short_info
    svc = await HouseArrestService.create(lockdown, BUNDLE)

    out = Path(args.out).resolve()
    files_dir = out / "files"
    if not args.list_only:
        files_dir.mkdir(parents=True, exist_ok=True)

    entries: list[dict] = []
    counts = {"dir": 0, "file": 0, "pulled": 0, "skipped_big": 0, "skipped_type": 0, "error": 0}

    async for remote, kind, detail in walk(svc, ".", args.max_depth):
        rel = remote.lstrip("./")
        if kind == "error":
            counts["error"] += 1
            entries.append({"remote": rel, "kind": "error", "error": detail})
            continue
        if kind == "dir":
            counts["dir"] += 1
            entries.append({"remote": rel, "kind": "dir"})
            continue

        counts["file"] += 1
        entry = {"remote": rel, "kind": "file"}
        try:
            st = await svc.stat(remote)
            size = int(st.get("st_size", 0))
            entry["size"] = size
            mtime = st.get("st_mtime")
            if hasattr(mtime, "isoformat"):
                mtime = mtime.isoformat()
            entry["mtime"] = mtime if isinstance(mtime, (int, float, str)) else str(mtime)
        except Exception as error:
            entry["error"] = str(error)
            size = 0

        suffix = PurePosixPath(rel).suffix.lower()
        if args.list_only:
            entry["skipped"] = "list-only"
            counts["skipped_type"] += 1
        elif size > args.max_bytes:
            entry["skipped"] = f"size>{args.max_bytes}"
            counts["skipped_big"] += 1
        elif suffix not in PULL_SUFFIXES:
            entry["skipped"] = f"suffix:{suffix or '-'}"
            counts["skipped_type"] += 1
        else:
            local = files_dir / safe_name(rel)
            local.parent.mkdir(parents=True, exist_ok=True)
            try:
                await svc.pull(remote, str(local), progress_bar=False)
                entry["local"] = str(local.relative_to(out))
                entry["sha256"] = sha256_of(local)
                counts["pulled"] += 1
            except Exception as error:
                entry["error"] = str(error)
        entries.append(entry)

    manifest = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "bundle_id": BUNDLE,
        "device": {
            "udid": getattr(lockdown, "udid", None) or info.get("UniqueDeviceID"),
            "name": info.get("DeviceName"),
            "product": info.get("ProductType"),
            "os": info.get("ProductVersion"),
        },
        "mode": "list-only" if args.list_only else "pull",
        "max_bytes": args.max_bytes,
        "counts": counts,
        "entries": entries,
    }
    out.mkdir(parents=True, exist_ok=True)
    (out / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(json.dumps({"counts": counts, "out": str(out)}, ensure_ascii=False))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=".tmp_v3_device/snapshot")
    parser.add_argument("--list-only", action="store_true")
    parser.add_argument("--max-bytes", type=int, default=4 * 1024 * 1024)
    parser.add_argument("--max-depth", type=int, default=6)
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    sys.exit(main())
