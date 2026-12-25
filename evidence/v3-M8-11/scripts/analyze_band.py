#!/usr/bin/env python3
"""逐帧量测歌曲行亮带：中心/左右边缘亮度随时间变化（扩散=中心先暗、边缘后暗）。"""
from __future__ import annotations

import glob
import statistics
import sys
from pathlib import Path

from PIL import Image


def series(folder: str, y0: float, y1: float) -> None:
    files = sorted(glob.glob(folder + "/f_*.png"))
    if not files:
        raise SystemExit(f"no frames in {folder}")
    print(f"{folder}: {len(files)} frames")
    print("idx | left-edge | center | right-edge")
    for i, f in enumerate(files):
        im = Image.open(f).convert("L")
        w, h = im.size

        def mean(x0: float, x1: float) -> float:
            box = im.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1)))
            return round(statistics.mean(box.getdata()), 1)

        left = mean(0.008, 0.03)
        center = mean(0.45, 0.55)
        right = mean(0.97, 0.992)
        print(f"{i + 1:03d} | {left:9.1f} | {center:6.1f} | {right:10.1f}")


if __name__ == "__main__":
    folder = sys.argv[1]
    y0 = float(sys.argv[2])
    y1 = float(sys.argv[3])
    series(folder, y0, y1)
