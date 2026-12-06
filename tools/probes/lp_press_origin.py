"""量 LP 每次按压"第一帧亮带的中心 x"和"左右边缘"，判断扩散原点是否跟着手指走。

用法：
  python tools/probes/lp_press_origin.py <video> --bg-map "18:22,58:60,92:94,122:124,152:154"
  （每项 bg:frame，bg 取该次按压前的一帧）
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def band_edges(gray_row, lo=8.0, min_len=60):
    xs = np.where(gray_row > lo)[0]
    if xs.size < min_len:
        return None
    sp = np.where(np.diff(xs) > 6)[0]
    seg = max(np.split(xs, sp + 1), key=len)
    if seg[-1] - seg[0] < min_len:
        return None
    return int(seg[0]), int(seg[-1])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--pairs", required=True, help="bg:frame,bg:frame,...")
    ap.add_argument("--scan", type=int, default=418, help="扫描线 y（LP 行顶下方）")
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY).astype(np.float32))
    cap.release()

    for pair in args.pairs.split(","):
        bg_i, fi = [int(x) for x in pair.split(":")]
        d = frames[fi][args.scan, :] - frames[bg_i][args.scan, :]
        e = band_edges(d)
        if not e:
            print(f"f{fi}: -")
            continue
        print(f"f{fi} ({fi/30:.2f}s)  L={e[0]:3d} R={e[1]:3d} W={e[1]-e[0]+1:3d} "
              f"center={(e[0]+e[1])//2}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
