#!/usr/bin/env python3
"""真机存储自检取证：造垃圾 → 清理前后快照（FR-DATA-004）。

只动三类明确命名的测试垃圾（zz-自检-*-可删.*）与 App 自己的「清理」按钮；
绝不手工删老板的歌曲。快照会核对：旧版 downloads.json 引用的 688 首是否都在、
新版下载记录是否不变、测试歌曲文件是否还在。

用法：
    py -3.14 tools/dev/device_storage_audit.py --seed
    py -3.14 tools/dev/device_storage_audit.py --snapshot evidence/v3-M5/device/import/i/storage-before.json
    # ... App 内点「存储自检 → 清理 → 确认」...
    py -3.14 tools/dev/device_storage_audit.py --snapshot evidence/v3-M5/device/import/i/storage-after.json
    py -3.14 tools/dev/device_storage_audit.py --remove-seeds    # 清理失败时兜底
"""
from __future__ import annotations

import argparse
import asyncio
import datetime
import json
import os
import sys
from pathlib import Path

BUNDLE = "com.jz.musichelper"
AUDITED = ["Download/Music", "Download/Cover", "Download/Lyrics", "Cache/Audio",
           "Cache/Cover", "Cache/Lyrics", "Cache/ImportStaging", "Data/Backup", ".Trash"]
SEEDS = {
    "Download/Music/zz-自检孤儿-可删.mp3": 2 * 1024 * 1024,
    "Cache/ImportStaging/zz-自检暂存-可删.mp3": 128 * 1024,
    "Cache/Audio/zz-自检临时-可删.tmp": 64 * 1024,
    ".Trash/zz-自检废纸篓-可删.txt": 128 * 1024,
}
TEST_MARKERS = ("jzimp", "导入测试", "无损测试", "旁车测试", "zz-自检")


async def walk(svc, root: str, rel: str, out: list[tuple[str, int]]) -> None:
    try:
        names = await svc.listdir(root)
    except Exception:
        return
    for name in names:
        path = root + "/" + name
        rel_path = (rel + "/" + name) if rel else name
        try:
            st = await svc.stat(path)
        except Exception:
            continue
        if st.get("st_ifmt") == "S_IFDIR":
            await walk(svc, path, rel_path, out)
        else:
            out.append((rel_path, int(st.get("st_size") or 0)))


async def snapshot(svc, out_path: Path | None) -> dict:
    contents: dict[str, list[tuple[str, int]]] = {}
    for directory in AUDITED:
        rows: list[tuple[str, int]] = []
        await walk(svc, f"/Documents/{directory}", "", rows)
        contents[directory] = rows

    music = contents["Download/Music"]
    music_names = {name for name, _ in music}
    trash = contents[".Trash"]

    # 旧版未迁移记录（688 首）：必须全部还在，否则就是误删
    legacy_count = 0
    legacy_present = 0
    try:
        dst = Path(os.environ.get("TEMP", "/tmp")) / "audit_legacy_downloads.json"
        await svc.pull("/Documents/downloads.json", str(dst))
        legacy = json.loads(dst.read_text(encoding="utf-8"))
        legacy_count = len(legacy)
        for record in legacy:
            name = os.path.basename(str(record.get("localPath") or record.get("fileName") or ""))
            if name in music_names:
                legacy_present += 1
    except Exception as exc:  # noqa: BLE001
        print(f"warn: legacy read failed: {exc}", file=sys.stderr)

    # 新版记录（列表唯一真值源）
    new_records: list[str] = []
    try:
        dst = Path(os.environ.get("TEMP", "/tmp")) / "audit_new_downloads.json"
        await svc.pull("/Documents/Data/Downloads.json", str(dst))
        payload = json.loads(dst.read_text(encoding="utf-8")).get("payload", [])
        new_records = [str((item.get("displayTrack") or {}).get("title") or item.get("fileName") or "?")
                       for item in payload]
    except Exception as exc:  # noqa: BLE001
        print(f"warn: new records read failed: {exc}", file=sys.stderr)

    all_paths = {f"{d}/{name}": size for d, rows in contents.items() for name, size in rows}
    report = {
        "captured_at": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
        "directory_files": {k: len(v) for k, v in contents.items()},
        "directory_bytes": {k: sum(s for _, s in v) for k, v in contents.items()},
        "music_file_count": len(music),
        "test_marked_files": sorted(n for n in music_names if any(m in n for m in TEST_MARKERS)),
        "seeds_present": {path: path in all_paths for path in SEEDS},
        "trash_entries": sorted(name for name, _ in trash),
        "trash_bytes": sum(s for _, s in trash),
        "legacy_record_count": legacy_count,
        "legacy_files_present": legacy_present,
        "new_record_count": len(new_records),
        "new_record_titles": new_records,
    }
    if out_path:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"snapshot -> {out_path}")
    print(json.dumps({k: report[k] for k in
                      ("music_file_count", "seeds_present", "trash_bytes", "legacy_record_count",
                       "legacy_files_present", "new_record_count")}, ensure_ascii=False))
    return report


async def seed(svc, remove: bool) -> None:
    for path, size in SEEDS.items():
        remote = f"/Documents/{path}"
        if remove:
            try:
                await svc.rm(remote)
            except Exception:
                pass
            continue
        parent = remote.rsplit("/", 1)[0]
        await svc.makedirs(parent)
        payload = (b"ID3\x04\x00\x00\x00\x00\x00\x00" + b"\x00" * (size - 10)) if size >= 10 else b"\x00" * size
        local = Path(os.environ.get("TEMP", "/tmp")) / os.path.basename(path)
        local.write_bytes(payload)
        await svc.push(str(local), remote)
        print(f"seeded {remote} ({size} B)")


async def main_async(args) -> int:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        if args.seed:
            await seed(svc, remove=False)
        if args.remove_seeds:
            await seed(svc, remove=True)
        if args.snapshot:
            await snapshot(svc, Path(args.snapshot))
        if not (args.seed or args.remove_seeds or args.snapshot):
            await snapshot(svc, None)
        return 0
    finally:
        await svc.close()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed", action="store_true", help="造三类测试垃圾（孤儿/暂存/临时）")
    parser.add_argument("--remove-seeds", action="store_true", help="兜底删掉测试垃圾")
    parser.add_argument("--snapshot", default=None, help="写清理前后快照 JSON")
    args = parser.parse_args()
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    raise SystemExit(main())
