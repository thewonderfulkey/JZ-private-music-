#!/usr/bin/env python3
"""生成 `JZDomainTests/Fixtures/Tags/` 的写回夹具（1 秒 440Hz 正弦 + 小封面）。

为什么需要它：写回测试要比对「音频体一字节不改」，夹具必须是真容器（真 ID3v2、
真 fLaC、真 MP4 atom），不能拿手拼字节冒充；同一个脚本可重跑，换机器也能复现。

用例（v3-M5 S3 写回，FR-LIB-005）：
  tag_fixture.mp3             64k MP3，开头带 ffmpeg 写的 ID3v2.4
  tag_fixture.flac            FLAC，带 VORBIS_COMMENT（ENCODER）与 PADDING
  tag_fixture.m4a             AAC 64k，`+faststart`：moov 在 mdat 之前 → 测 stco 整体移位
  tag_fixture_moov_tail.m4a   AAC 64k，moov 在 mdat 之后 → 测「不用移位」分支
  tag_fixture.wav             PCM，只写旁车（不原地写）
  cover.jpg                   16x16 JPEG 封面（MP3 APIC / FLAC PICTURE / MP4 covr 共用）

ffmpeg 查找顺序：环境变量 JZ_FFMPEG → `imageio_ffmpeg.get_ffmpeg_exe()` → PATH 里的 ffmpeg。
每个文件断言 < 100KB（夹具要能进仓库，别把大文件提交进来）。

用法（仓库根目录）：python tools/dev/make_tag_fixtures.py
"""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = REPO_ROOT / "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Tags"

MAX_FIXTURE_BYTES = 100 * 1024
SIZE_WARNING = 100  # KB，只在日志里提示

SINE = "sine=frequency=440:sample_rate=44100:duration=1"


def find_ffmpeg() -> str:
    configured = os.environ.get("JZ_FFMPEG")
    if configured:
        return configured
    try:
        import imageio_ffmpeg  # type: ignore
    except ImportError:
        imageio_ffmpeg = None
    if imageio_ffmpeg is not None:
        bundled = imageio_ffmpeg.get_ffmpeg_exe()
        if bundled and Path(bundled).is_file():
            return bundled
    from_path = shutil.which("ffmpeg")
    if from_path:
        return from_path
    raise SystemExit("找不到 ffmpeg：设置 JZ_FFMPEG，或 pip install imageio-ffmpeg")


def run(ffmpeg: str, args: list[str]) -> None:
    command = [ffmpeg, "-hide_banner", "-loglevel", "error", "-y", *args]
    print("$", " ".join(command))
    subprocess.run(command, check=True)


def encode(ffmpeg: str, source: str, target: Path, codec_args: list[str]) -> None:
    run(ffmpeg, ["-f", "lavfi", "-i", source, *codec_args, "-map_metadata", "-1",
                 str(target)])


def make_cover(ffmpeg: str, target: Path) -> None:
    run(ffmpeg, ["-f", "lavfi", "-i", "color=c=0x3366cc:s=16x16",
                 "-frames:v", "1", "-q:v", "6", str(target)])


def describe(path: Path) -> None:
    size = path.stat().st_size
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    print(f"  {path.name:<28} {size:>7} B  sha256={digest[:16]}…")
    assert size < MAX_FIXTURE_BYTES, f"{path.name} 超过 100KB，夹具必须够小"


def main() -> int:
    ffmpeg = find_ffmpeg()
    print(f"ffmpeg: {ffmpeg}")
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    encode(ffmpeg, SINE, OUT_DIR / "tag_fixture.mp3",
           ["-c:a", "libmp3lame", "-b:a", "64k", "-id3v2_version", "4"])
    encode(ffmpeg, SINE, OUT_DIR / "tag_fixture.flac",
           ["-c:a", "flac", "-compression_level", "5"])
    encode(ffmpeg, SINE, OUT_DIR / "tag_fixture.m4a",
           ["-c:a", "aac", "-b:a", "64k", "-movflags", "+faststart"])
    encode(ffmpeg, SINE, OUT_DIR / "tag_fixture_moov_tail.m4a",
           ["-c:a", "aac", "-b:a", "64k"])
    run(ffmpeg, ["-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=1",
                 "-ac", "1", "-c:a", "pcm_s16le", "-map_metadata", "-1",
                 str(OUT_DIR / "tag_fixture.wav")])
    make_cover(ffmpeg, OUT_DIR / "cover.jpg")

    print("生成完成：")
    for name in ("tag_fixture.mp3", "tag_fixture.flac", "tag_fixture.m4a",
                 "tag_fixture_moov_tail.m4a", "tag_fixture.wav", "cover.jpg"):
        describe(OUT_DIR / name)
    print(f"目录：{OUT_DIR}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
