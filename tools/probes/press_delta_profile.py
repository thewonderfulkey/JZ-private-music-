"""用"按压前那一帧"作背景，逐帧求亮带的几何：左右边缘、上下边缘、逐行圆角轮廓。

比颜色掩膜可靠：不会把封面/文字当成亮带，也能量出"顶部一行比中间一行内缩多少"（= 圆角半径）。

用法：
  python tools/probes/press_delta_profile.py <video> --bg 4 --frames 4:14 --y 600:770
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def run_of(mask_row, min_len=20):
    xs = np.where(mask_row)[0]
    if xs.size < min_len:
        return None
    sp = np.where(np.diff(xs) > 4)[0]
    seg = max(np.split(xs, sp + 1), key=len)
    if seg[-1] - seg[0] < min_len:
        return None
    return int(seg[0]), int(seg[-1])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--bg", type=int, required=True)
    ap.add_argument("--frames", default="0:60")
    ap.add_argument("--y", default="0:1168")
    ap.add_argument("--thresh", type=float, default=8.0)
    args = ap.parse_args()

    f0, f1 = [int(v) for v in args.frames.split(":")]
    y0, y1 = [int(v) for v in args.y.split(":")]

    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY).astype(np.float32))
    cap.release()

    bg = frames[args.bg][y0:y1, :]
    for i in range(f0, min(f1, len(frames))):
        if i == args.bg:
            continue
        d = frames[i][y0:y1, :] - bg
        rows = np.where(d.mean(axis=1) > 1.0)[0]
        if rows.size < 20:
            print(f"f{i:4d} {i/30:6.2f}s  -")
            continue
        top, bot = int(rows.min()), int(rows.max())
        h = bot - top + 1
        probes = [top + 2, top + 8, (top + bot) // 2, bot - 8, bot - 2]
        edges = []
        for p in probes:
            r = run_of(d[p, :] > args.thresh)
            edges.append(f"{r[0]}-{r[1]}" if r else "-")
        mid = run_of(d[(top + bot) // 2, :] > args.thresh)
        width = (mid[1] - mid[0] + 1) if mid else 0
        print(f"f{i:4d} {i/30:6.2f}s  y{y0+top}-{y0+bot} H={h:3d}  "
              f"edges(top+2/top+8/mid/bot-8/bot-2): {' | '.join(edges)}  W={width}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
