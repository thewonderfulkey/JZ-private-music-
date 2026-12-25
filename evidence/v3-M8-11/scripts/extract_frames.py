#!/usr/bin/env python3
"""从录屏抽帧：extract_frames.py <video> <outdir> [fps]"""
import subprocess, sys
from pathlib import Path
import imageio_ffmpeg
video, outdir = sys.argv[1], sys.argv[2]
fps = sys.argv[3] if len(sys.argv) > 3 else "30"
Path(outdir).mkdir(parents=True, exist_ok=True)
ff = imageio_ffmpeg.get_ffmpeg_exe()
subprocess.run([ff, "-hide_banner", "-loglevel", "error", "-i", video, "-vf", f"fps={fps}", f"{outdir}/f_%04d.png"], check=True)
print(len(list(Path(outdir).glob("f_*.png"))), "frames ->", outdir)
