"""测长按亮区前缘的形状：逐行找"亮区->底色"的分界 x，判断是直线还是圆弧。

扫若干行（避开文字），输出边界 x；再用最小二乘拟合圆，给出半径与圆心。

用法：
  python tools/probes/edge_curve_fit.py <video> --frames 186,190,194 --x-from 250 --x-to 540
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def boundary(gray_row, x_from, x_to, hi, lo):
    """返回从 x_from 往右扫，最后一次 >=hi 的 x（亮区右界）。"""
    seg = gray_row[x_from:x_to]
    idx = np.where(seg >= hi)[0]
    if idx.size == 0:
        return None
    # 只认连续段：从第一个 >=hi 开始
    start = idx[0]
    x = start
    while x + 1 < seg.size and seg[x + 1] >= hi:
        x += 1
    return x_from + x


def fit_circle(pts):
    pts = np.array(pts, dtype=float)
    if len(pts) < 4:
        return None
    x = pts[:, 0]
    y = pts[:, 1]
    A = np.c_[2 * x, 2 * y, np.ones(len(x))]
    b = x ** 2 + y ** 2
    sol, *_ = np.linalg.lstsq(A, b, rcond=None)
    cx, cy, c = sol
    r = np.sqrt(c + cx ** 2 + cy ** 2)
    return cx, cy, r


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--frames", default="186,190,194")
    ap.add_argument("--x-from", type=int, default=250)
    ap.add_argument("--x-to", type=int, default=540)
    ap.add_argument("--hi", type=int, default=70)
    ap.add_argument("--rows", default="414:486")
    args = ap.parse_args()

    y0, y1 = [int(v) for v in args.rows.split(":")]
    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY).astype(np.float32))
    cap.release()

    for fid in [int(v) for v in args.frames.split(",")]:
        g = frames[fid]
        pts = []
        print(f"--- f{fid} {fid/30:.2f}s ---")
        for y in range(y0, y1, 4):
            b = boundary(g[y], args.x_from, args.x_to, args.hi, 0)
            if b is not None:
                pts.append((b, y))
                print(f"  y={y:3d} x={b:3d}")
        fit = fit_circle(pts)
        if fit:
            cx, cy, r = fit
            sag = None
            print(f"  拟合圆: 圆心=({cx:.0f},{cy:.0f}) 半径={r:.0f}px")
        else:
            print("  点不够，拟合不出圆")
    return 0


if __name__ == "__main__":
    sys.exit(main())
