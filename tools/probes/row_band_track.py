"""按"低饱和中灰"掩膜逐帧找行高亮带，输出左右边缘 / 高度 / 灰度 / 圆角证据。

用于把"我们的按压高亮"和"LP 的按压高亮"放在同一套尺子上量：
- 左右边缘（→ 宽度曲线、扩散方向）
- 上下边缘（→ 高度是否变化）
- 带内灰度（→ 层数、透明度）
- 顶部行与中间行的左右边缘差（→ 圆角半径）

用法：
  python tools/probes/row_band_track.py <video> --frames 0:120 [--lo 22] [--hi 95]
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--frames", default="0:9999")
    ap.add_argument("--lo", type=int, default=22)
    ap.add_argument("--hi", type=int, default=95)
    ap.add_argument("--min-h", type=int, default=50)
    ap.add_argument("--max-h", type=int, default=150)
    ap.add_argument("--coverage", type=float, default=0.45)
    args = ap.parse_args()

    f0, f1 = [int(v) for v in args.frames.split(":")]
    cap = cv2.VideoCapture(args.video)
    idx = 0
    print("frame  time    y0  y1   H   L   R    W   gray  topEdge(s) midEdge(s) r")
    while True:
        ok, f = cap.read()
        if not ok:
            break
        if idx < f0 or idx >= f1:
            idx += 1
            continue
        bgr = f.astype(np.int16)
        gray = bgr.mean(axis=2)
        sat = bgr.max(axis=2) - bgr.min(axis=2)
        mask = (gray >= args.lo) & (gray <= args.hi) & (sat <= 26)
        cov = mask[:, 20:520].mean(axis=1)
        rows = np.where(cov > args.coverage)[0]
        if rows.size < args.min_h:
            idx += 1
            continue
        splits = np.where(np.diff(rows) > 3)[0]
        seg = max(np.split(rows, splits + 1), key=len)
        y0, y1 = int(seg[0]), int(seg[-1])
        h = y1 - y0 + 1
        if not (args.min_h <= h <= args.max_h):
            idx += 1
            continue

        def edges_at(yy: int):
            xs = np.where(mask[yy, :])[0]
            if xs.size < 20:
                return None
            sp = np.where(np.diff(xs) > 4)[0]
            s = max(np.split(xs, sp + 1), key=len)
            if s[-1] - s[0] < 30:
                return None
            return int(s[0]), int(s[-1])

        mid = edges_at((y0 + y1) // 2)
        if not mid:
            idx += 1
            continue
        top = edges_at(min(y0 + 3, y1))
        width = mid[1] - mid[0] + 1
        g = float(gray[y0:y1 + 1, mid[0]:mid[1] + 1][mask[y0:y1 + 1, mid[0]:mid[1] + 1]].mean()) \
            if mask[y0:y1 + 1, mid[0]:mid[1] + 1].any() else 0.0
        top_s = f"{top[0]}-{top[1]}" if top else "-"
        r = "-"
        if top:
            r = f"L+{top[0]-mid[0]} R-{mid[1]-top[1]}"
        print(f"{idx:4d} {idx/30:6.2f}  {y0:4d} {y1:4d} {h:4d} {mid[0]:3d} {mid[1]:3d} "
              f"{width:4d}  {g:5.1f}  {top_s:9s} {mid[0]}-{mid[1]:3d}   {r}")
        idx += 1
    cap.release()
    return 0


if __name__ == "__main__":
    sys.exit(main())
