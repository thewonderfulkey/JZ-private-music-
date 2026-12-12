#!/usr/bin/env python3
"""把真机 App 内下载的音乐文件整目录拷到电脑（只读设备、断点续传、逐个校验大小）。

只读保证：本工具只调用 listdir / stat / pull / get_file_hash，**不写入、不删除、不改名**设备上的任何文件。

用法：
    python tools/dev/device_copy_music.py --dest D:\\Projects\\Private_music\\Download_backup --plan
    python tools/dev/device_copy_music.py --dest D:\\Projects\\Private_music\\Download_backup
    python tools/dev/device_copy_music.py --dest ... --verify-sample 5

说明：
- 先拉到 `*.part`，校验远端大小一致后才改名成正式文件，避免半截文件冒充成品。
- 目标已存在且大小一致 = 视为已拷完（断点续传）；大小不一致会重新拉。
- `--verify-sample N`：随机抽 N 个文件比对远端 SHA1（AFC 只提供 SHA1）。
- 清单写到 `<dest>/copy-manifest.json`，每 20 个文件落一次盘，程序中断也能续。
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import os
import random
import re
import shutil
import sys
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

BUNDLE = "com.jz.musichelper"
REMOTE_ROOT = "Documents/Download/Music"

_INVALID = re.compile(r'[<>:"\\|?*\x00-\x1f]')
_RESERVED = {"CON", "PRN", "AUX", "NUL"} | {f"COM{i}" for i in range(1, 10)} | {
    f"LPT{i}" for i in range(1, 10)
}
MAX_NAME = 180


def safe_component(name: str) -> str:
    """把单个路径分量转成 Windows 合法名（尽量保留原名，只改不合法处）。"""
    cleaned = _INVALID.sub("_", name).rstrip(" .") or "_"
    stem, dot, ext = cleaned.rpartition(".")
    if not dot:
        stem, ext = cleaned, ""
    if stem.upper() in _RESERVED:
        stem = "_" + stem
    if len(stem) + len(ext) + (1 if dot else 0) > MAX_NAME:
        stem = stem[: MAX_NAME - len(ext) - (1 if dot else 0)]
    return f"{stem}.{ext}" if dot else stem


def sha1_file(path: Path) -> str:
    digest = hashlib.sha1()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def iso_now() -> str:
    return datetime.now(timezone.utc).isoformat()


class DeviceLink:
    """AFC 连接；断了就重连（USB 抖动/服务重启）。"""

    def __init__(self) -> None:
        self.lockdown = None
        self.service = None

    async def open(self) -> None:
        from pymobiledevice3.lockdown import create_using_usbmux
        from pymobiledevice3.services.house_arrest import HouseArrestService

        self.lockdown = await create_using_usbmux()
        self.service = await HouseArrestService.create(self.lockdown, BUNDLE)

    async def reconnect(self, attempt: int) -> None:
        self.service = None
        await asyncio.sleep(min(30, 5 * attempt))
        await self.open()


async def list_files(link: DeviceLink, root: str) -> list[dict]:
    """递归列出远端文件（相对路径 + 大小）。"""
    service = link.service
    out: list[dict] = []
    stack: list[tuple[str, str]] = [(root, "")]
    while stack:
        remote_dir, rel_dir = stack.pop()
        names = await service.listdir(remote_dir)
        for name in sorted(names):
            if name in (".", ".."):
                continue
            remote = f"{remote_dir}/{name}"
            rel = f"{rel_dir}/{name}" if rel_dir else name
            if await service.isdir(remote):
                stack.append((remote, rel))
            else:
                st = await service.stat(remote)
                out.append({"remote": remote, "rel": rel, "size": int(st.get("st_size", 0))})
    out.sort(key=lambda item: item["remote"])
    return out


def plan_local_names(entries: list[dict]) -> None:
    """给每个远端文件算一个本机文件名；重名冲突加后缀。"""
    used: dict[str, str] = {}
    for entry in entries:
        parts = [safe_component(part) for part in PurePosixPath(entry["rel"]).parts]
        candidate = "/".join(parts)
        if candidate in used and used[candidate] != entry["remote"]:
            pure = PurePosixPath(candidate)
            suffix = pure.suffix
            stem = pure.stem
            index = 2
            while True:
                retry = str(pure.with_name(f"{stem} ({index}){suffix}"))
                if retry not in used:
                    candidate = retry
                    break
                index += 1
        used[candidate] = entry["remote"]
        entry["local_rel"] = candidate


def load_manifest(path: Path) -> dict:
    if path.is_file():
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {}


def write_manifest(path: Path, manifest: dict) -> None:
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


async def pull_one(link: DeviceLink, remote: str, local: Path, expected: int,
                   retries: int = 3) -> None:
    tmp = local.with_name(local.name + ".part")
    tmp.parent.mkdir(parents=True, exist_ok=True)
    last_error: Exception | None = None
    for attempt in range(1, retries + 1):
        try:
            await link.service.pull(remote, str(tmp), progress_bar=False)
            actual = tmp.stat().st_size
            if actual != expected:
                raise IOError(f"大小不符：本地 {actual} != 远端 {expected}")
            os.replace(tmp, local)
            return
        except Exception as error:  # noqa: BLE001 - 记录后重试
            last_error = error
            try:
                tmp.unlink()
            except FileNotFoundError:
                pass
            if attempt < retries:
                print(f"  · 重试 {attempt}/{retries}：{remote}（{error}）", flush=True)
                await link.reconnect(attempt)
    raise IOError(f"拉取失败：{last_error}")


async def main_async(args) -> int:
    dest = Path(args.dest).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    manifest_path = dest / "copy-manifest.json"

    link = DeviceLink()
    await link.open()
    info = link.lockdown.short_info
    entries = await list_files(link, REMOTE_ROOT)
    plan_local_names(entries)

    total_bytes = sum(item["size"] for item in entries)
    collisions = sum(1 for item in entries if item["rel"] != item["local_rel"])
    print(
        json.dumps(
            {
                "device": info.get("DeviceName"),
                "os": info.get("ProductVersion"),
                "files": len(entries),
                "bytes": total_bytes,
                "gb": round(total_bytes / 1024**3, 2),
                "renamed_for_windows": collisions,
                "dest_free_gb": round(shutil.disk_usage(dest).free / 1024**3, 1),
            },
            ensure_ascii=False,
        ),
        flush=True,
    )
    if args.plan:
        for item in entries[:3]:
            print(f"  示例：{item['remote']}  ->  {item['local_rel']}", flush=True)
        return 0

    free = shutil.disk_usage(dest).free
    if free < total_bytes * 1.02:
        print(f"✘ 磁盘空间不足：需要 {total_bytes/1024**3:.1f}GB，剩余 {free/1024**3:.1f}GB", flush=True)
        return 2

    previous = load_manifest(manifest_path)
    done_map = {
        item["remote"]: item
        for item in previous.get("entries", [])
        if item.get("status") in ("copied", "present")
    }

    manifest = {
        "generated_at": iso_now(),
        "bundle_id": BUNDLE,
        "source": REMOTE_ROOT,
        "dest": str(dest),
        "device": {
            "udid": getattr(link.lockdown, "udid", None),
            "name": info.get("DeviceName"),
            "os": info.get("ProductVersion"),
        },
        "totals": {"files": len(entries), "bytes": total_bytes},
        "entries": [],
    }

    copied = present = failed = 0
    done_bytes = 0
    failures: list[dict] = []
    started = asyncio.get_event_loop().time()
    last_report = started

    for index, item in enumerate(entries, start=1):
        local = dest / item["local_rel"]
        local.parent.mkdir(parents=True, exist_ok=True)
        entry = {"remote": item["remote"], "local": item["local_rel"], "size": item["size"]}
        try:
            if local.is_file() and local.stat().st_size == item["size"]:
                entry["status"] = "present"
                present += 1
            elif args.force:
                await pull_one(link, item["remote"], local, item["size"])
                entry["status"] = "copied"
                copied += 1
            else:
                await pull_one(link, item["remote"], local, item["size"])
                entry["status"] = "copied"
                copied += 1
            done_bytes += item["size"]
        except Exception as error:  # noqa: BLE001 - 单个失败不拖垮整批
            entry["status"] = "failed"
            entry["error"] = str(error)
            failed += 1
            failures.append(entry)
        manifest["entries"].append(entry)
        manifest["summary"] = {"copied": copied, "present": present, "failed": failed}
        if index % 20 == 0 or index == len(entries):
            write_manifest(manifest_path, manifest)
        now = asyncio.get_event_loop().time()
        if index % 10 == 0 or now - last_report > 20:
            elapsed = max(now - started, 0.001)
            rate = done_bytes / elapsed / 1024**2
            print(
                f"[{index}/{len(entries)}] {done_bytes/1024**3:.2f}/{total_bytes/1024**3:.2f} GB "
                f"{rate:.1f} MB/s  复制{copied} 已有{present} 失败{failed}",
                flush=True,
            )
            last_report = now

    if args.verify_sample > 0 and (copied or present):
        candidates = [item for item in entries if (dest / item["local_rel"]).is_file()]
        sample = random.sample(candidates, min(args.verify_sample, len(candidates)))
        verified = 0
        for item in sample:
            local = dest / item["local_rel"]
            remote_hash = await link.service.get_file_hash(item["remote"])
            remote_hex = remote_hash.hex() if isinstance(remote_hash, (bytes, bytearray)) else str(remote_hash)
            local_hex = sha1_file(local)
            if remote_hex == local_hex:
                verified += 1
            else:
                failed += 1
                failures.append({"remote": item["remote"], "status": "hash-mismatch"})
        manifest["verified_sha1"] = {"sampled": len(sample), "matched": verified}
        print(f"抽样校验 SHA1：{verified}/{len(sample)} 一致", flush=True)

    manifest["summary"] = {"copied": copied, "present": present, "failed": failed}
    manifest["failures"] = failures
    manifest["finished_at"] = iso_now()
    write_manifest(manifest_path, manifest)
    print(json.dumps(manifest["summary"], ensure_ascii=False), flush=True)
    return 0 if failed == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dest", required=True)
    parser.add_argument("--plan", action="store_true")
    parser.add_argument("--force", action="store_true", help="已存在也重拷")
    parser.add_argument("--verify-sample", type=int, default=5)
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    sys.exit(main())
