#!/usr/bin/env python3
"""写回取证（FR-LIB-005）：把真机上的音频文件拉回来，证明「标签写进了文件、音频体一个字节没改」。

两条取证：
  1. **音频体**：按容器切出音频数据区（mp3 去掉 ID3v2/ID3v1、flac 跳过 metadata 块链、m4a 取 mdat payload），
     与写回前原始 fixture 的音频体逐字节比 sha256；
  2. **标签**：用第三方解码器（ffmpeg）读回 title/artist/album + 时长，与期望值比
     —— 「写回后第三方工具可读」这条判据用的就是它。

用法：
    # 真机（默认）：从 App 容器拉回 Download/Music/<name>
    py -3.14 tools/dev/device_verify_writeback.py --remote-name "测试歌手甲 - 导入测试一.mp3" \
        --fixture tools/dev/import-fixtures/jzimp-01-导入测试一.mp3 \
        --expect-title 导入测试一 --expect-artist 测试歌手甲 \
        --out evidence/v3-M5/device/import/writeback-proof.json

    # 本地自测（不连设备）：直接读 --local-path
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

BUNDLE = "com.jz.musichelper"


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def find_ffmpeg() -> str:
    configured = os.environ.get("JZ_FFMPEG")
    if configured:
        return configured
    try:
        import imageio_ffmpeg  # type: ignore

        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        pass
    found = shutil.which("ffmpeg")
    if found:
        return found
    raise SystemExit("找不到 ffmpeg：设置 JZ_FFMPEG，或 pip install imageio-ffmpeg")


def third_party_tags(path: Path) -> dict:
    ffmpeg = find_ffmpeg()
    result = subprocess.run(
        [ffmpeg, "-hide_banner", "-i", str(path), "-f", "null", "-"],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
    text = result.stderr or ""
    tags: dict[str, str | None] = {}
    for line in text.splitlines():
        stripped = line.strip()
        for key in ("title", "artist", "album"):
            if stripped.lower().startswith(key) and ":" in stripped:
                tags[key] = stripped.split(":", 1)[1].strip() or None
    duration = None
    match = re.search(r"Duration: (\d+):(\d+):(\d+(?:\.\d+)?)", text)
    if match:
        duration = int(match.group(1)) * 3600 + int(match.group(2)) * 60 + float(match.group(3))
    return {
        "ok": "Input #0" in text,
        "tool": "ffmpeg",
        "duration": duration,
        "title": tags.get("title"),
        "artist": tags.get("artist"),
        "album": tags.get("album"),
    }


def audio_body(data: bytes) -> tuple[str, bytes] | None:
    """切音频体（与 S3-6 取证口径一致，见 docs/dev/v3-M5-plan.md §1.6.1）。"""
    if data[:3] == b"ID3":
        size = 0
        for byte in data[6:10]:
            size = (size << 7) | (byte & 0x7F)
        tag_end = 10 + size
        if data[5] & 0x10:
            tag_end += 10
        body = data[tag_end:]
        if body[-128:-125] == b"TAG":
            body = body[:-128]
        return ("mp3", body)
    if data[:4] == b"fLaC":
        offset = 4
        while offset + 4 <= len(data):
            header = data[offset]
            last = header & 0x80
            length = int.from_bytes(data[offset + 1:offset + 4], "big")
            offset += 4 + length
            if last:
                return ("flac", data[offset:])
        return None
    if len(data) > 8 and data[4:8] in (b"ftyp", b"moov", b"mdat", b"free", b"skip"):
        offset = 0
        body: bytes | None = None
        while offset + 8 <= len(data):
            size = int.from_bytes(data[offset:offset + 4], "big")
            kind = data[offset + 4:offset + 8]
            header = 8
            if size == 1:
                size = int.from_bytes(data[offset + 8:offset + 16], "big")
                header = 16
            elif size == 0:
                size = len(data) - offset
            if kind == b"mdat" and body is None:
                body = data[offset + header:offset + size]
            offset += size
        if body is not None:
            return ("m4a", body)
        return None
    return None


async def pull_from_device(remote_name: str, destination: Path) -> None:
    from pymobiledevice3.lockdown import create_using_usbmux
    from pymobiledevice3.services.house_arrest import HouseArrestService

    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown, BUNDLE)
    try:
        remote = f"/Documents/Download/Music/{remote_name}"
        await svc.pull(remote, str(destination))
    finally:
        await svc.close()


def main() -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--remote-name")
    group.add_argument("--local-path")
    parser.add_argument("--fixture", required=True)
    parser.add_argument("--expect-title")
    parser.add_argument("--expect-artist")
    parser.add_argument("--expect-album")
    parser.add_argument("--out")
    args = parser.parse_args()

    fixture = Path(args.fixture)
    if not fixture.is_file():
        print(f"missing fixture: {fixture}", file=sys.stderr)
        return 1
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(args.local_path) if args.local_path else Path(tmp) / "pulled"
        if args.remote_name:
            asyncio.run(pull_from_device(args.remote_name, target))
        if not target.is_file():
            print(f"missing device file: {target}", file=sys.stderr)
            return 1
        before = audio_body(fixture.read_bytes())
        after = audio_body(target.read_bytes())
        if before is None or after is None:
            print("无法切音频体（容器不认识）", file=sys.stderr)
            return 1
        container_before, body_before = before
        container_after, body_after = after
        tags = third_party_tags(target)
        proof = {
            "container": {"fixture": container_before, "writeback": container_after},
            "audio_body": {
                "fixture_sha256": sha256(body_before),
                "writeback_sha256": sha256(body_after),
                "fixture_bytes": len(body_before),
                "writeback_bytes": len(body_after),
                "unchanged": body_before == body_after,
            },
            "third_party_tags": tags,
            "expected": {
                "title": args.expect_title,
                "artist": args.expect_artist,
                "album": args.expect_album,
            },
            "file": {
                "remote_name": args.remote_name,
                "local_path": str(target) if args.local_path else None,
                "bytes": target.stat().st_size,
            },
        }
        checks = [
            ("audio_body_unchanged", body_before == body_after),
            ("third_party_can_read", tags.get("ok") is True),
        ]
        if args.expect_title is not None:
            checks.append(("title_matches", tags.get("title") == args.expect_title))
        if args.expect_artist is not None:
            checks.append(("artist_matches", tags.get("artist") == args.expect_artist))
        if args.expect_album is not None:
            checks.append(("album_matches", tags.get("album") == args.expect_album))
        proof["checks"] = dict(checks)
        proof["verdict"] = "PASS" if all(value for _, value in checks) else "FAIL"
        text = json.dumps(proof, ensure_ascii=False, indent=2)
        if args.out:
            out = Path(args.out)
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_text(text, encoding="utf-8")
            print(f"wrote {out}")
        print(text)
        return 0 if proof["verdict"] == "PASS" else 2


if __name__ == "__main__":
    raise SystemExit(main())
