#!/usr/bin/env python3
"""生成 M5 片 3 真机走查用的「带标签」导入夹具（3 秒正弦波 + 歌名/歌手/专辑）。

真机走查流程：`python tools/dev/make_import_fixtures.py` → `device_push_import.py --push ...`
推送到 App 的「JZ 音乐」目录 → App 内「从 App 目录导入」。

ffmpeg 查找：环境变量 JZ_FFMPEG → imageio_ffmpeg → PATH。
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parent / "import-fixtures"

SINE = "sine=frequency=440:sample_rate=44100:duration=3"

TRACKS = [
    ("导入测试一", "测试歌手甲", "导入专辑", "mp3"),
    ("导入测试二", "测试歌手乙", "导入专辑", "mp3"),
    ("导入测试三", "测试歌手丙", "导入专辑", "mp3"),
    ("无损测试一", "测试歌手丁", "无损专辑", "flac"),
    ("旁车测试一", "测试歌手戊", "旁车专辑", "wav"),
]

# 专项夹具（--special）：
#  - h1：与真机已有在线下载《你比从前快乐》（程小实，184s）同歌名/歌手/时长 → 验证本地与在线去重；
#  - c2：与在线搜索可命中的真歌《晴天》（周杰伦，269s）同元数据 → 验证「重新匹配」真的命中后
#        手填锁定的歌名不被覆盖（需真实网络）。
SPECIAL_TRACKS = [
    ("jzimp-h1-你比从前快乐", "你比从前快乐", "程小实", "", "mp3", 184),
    ("jzimp-c2-晴天匹配", "晴天", "周杰伦", "叶惠美", "mp3", 269),
]

CODECS = {
    "mp3": ["-c:a", "libmp3lame", "-b:a", "96k", "-id3v2_version", "4"],
    "flac": ["-c:a", "flac"],
    "wav": ["-c:a", "pcm_s16le"],
}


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


def main() -> int:
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--special", action="store_true",
                        help="同时生成 H 去重 / C2 真歌重新匹配两个专项夹具")
    args = parser.parse_args()

    ffmpeg = find_ffmpeg()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for index, (title, artist, album, ext) in enumerate(TRACKS, start=1):
        target = OUT_DIR / f"jzimp-{index:02d}-{title}.{ext}"
        command = [
            ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", SINE,
            *CODECS[ext],
            "-metadata", f"title={title}",
            "-metadata", f"artist={artist}",
            "-metadata", f"album={album}",
            str(target),
        ]
        subprocess.run(command, check=True)
        print(f"wrote {target.name} ({target.stat().st_size} B)")
    if args.special:
        for stem, title, artist, album, ext, duration in SPECIAL_TRACKS:
            target = OUT_DIR / f"{stem}.{ext}"
            command = [
                ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
                "-f", "lavfi", "-i", f"sine=frequency=440:sample_rate=44100:duration={duration}",
                *CODECS[ext],
                "-metadata", f"title={title}",
                "-metadata", f"artist={artist}",
                "-metadata", f"album={album}",
                str(target),
            ]
            subprocess.run(command, check=True)
            print(f"wrote {target.name} ({target.stat().st_size} B, {duration}s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
