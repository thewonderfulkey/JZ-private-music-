"""量 LP 行按压高亮的几何：每帧的左右边缘、上下边缘、中心/边缘亮度、是否两级。

背景帧取“无高亮”的一帧；对每帧在行带内算 delta 图：
- 水平剖面（按列平均）→ 50%/80% 峰值的左右边缘 → 宽度；
- 垂直剖面（按行平均）→ 上下边缘 → 高度；
- 中心 10% 与左右 10% 的平均 delta → 判断是否有第二层（中心明显更亮）。

用法：
  python tools/probes/lp_highlight_shape.py <video> --bg 0 --y 400:480 --frames 18:36
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def edges(prof, frac):
    peak = float(np.max(prof)) if prof.size else 0.0
    if peak <= 1.0:
        return None
    idx = np.where(prof >= peak * frac)[0]
    if idx.size == 0:
        return None
    return int(idx[0]), int(idx[-1])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--bg", type=int, default=0, help="背景帧号")
    ap.add_argument("--y", default="400:480")
    ap.add_argument("--frames", default="0:60")
    ap.add_argument("--step", type=int, default=1)
    args = ap.parse_args()

    y0, y1 = [int(v) for v in args.y.split(":")]
    f0, f1 = [int(v) for v in args.frames.split(":")]

    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY).astype(np.float32))
    cap.release()

    bg = frames[args.bg][y0:y1, :]
    print(f"n={len(frames)}  band y={y0}..{y1}")
    print("frame   time    W50(x0-x1)      W80        H50(y0-y1)     core  edgeL  edgeR  peak")
    for i in range(f0, min(f1, len(frames)), args.step):
        band = frames[i][y0:y1, :]
        d = band - bg
        hp = d.mean(axis=0)
        vp = d.mean(axis=1)
        e50 = edges(hp, 0.5)
        e80 = edges(hp, 0.8)
        v50 = edges(vp, 0.5)
        if not e50:
            print(f"{i:4d} {i/30:6.2f}s  (no highlight)")
            continue
        w = e50[1] - e50[0] + 1
        w80 = (e80[1] - e80[0] + 1) if e80 else 0
        h = (v50[1] - v50[0] + 1) if v50 else 0
        cx0, cx1 = e50[0] + int(w * 0.45), e50[0] + int(w * 0.55) + 1
        lx0, lx1 = e50[0], e50[0] + max(1, int(w * 0.1))
        rx0, rx1 = max(0, e50[1] - int(w * 0.1)), e50[1] + 1
        core = float(d[:, cx0:cx1].mean())
        el = float(d[:, lx0:lx1].mean())
        er = float(d[:, rx0:rx1].mean())
        peak = float(np.max(hp))
        print(f"{i:4d} {i/30:6.2f}s  {w:3d}({e50[0]:3d}-{e50[1]:3d})  {w80:3d}  "
              f"{h:3d}({(v50[0]+y0) if v50 else 0:3d}-{(v50[1]+y0) if v50 else 0:3d})  "
              f"{core:5.1f} {el:5.1f} {er:5.1f} {peak:5.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
