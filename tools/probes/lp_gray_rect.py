"""直接按“低饱和中灰”掩膜量 LP 行高亮的矩形边界（排除文字/封面干扰）。

LP 的按压高亮是一块不透明的灰色圆角矩形（约 RGB 55-65），
文字是更亮的白灰、封面是彩色、行底色接近黑。
本脚本在指定行带内取 25<=灰度<=110 且低饱和的像素，求其 bbox 与平均色，
逐帧打印左/右边缘与宽度——用来判断扩散方向（左→右 / 中心→两边 / 上下）。

用法：
  python tools/probes/lp_gray_rect.py <video> --y 400:480 --frames 18:40
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--y", default="400:480")
    ap.add_argument("--frames", default="0:60")
    ap.add_argument("--lo", type=int, default=25)
    ap.add_argument("--hi", type=int, default=110)
    ap.add_argument("--minpx", type=int, default=200)
    args = ap.parse_args()

    y0, y1 = [int(v) for v in args.y.split(":")]
    f0, f1 = [int(v) for v in args.frames.split(":")]

    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(f)
    cap.release()

    print("frame  time    left right  W    top bot  H   meanGray  px")
    for i in range(f0, min(f1, len(frames))):
        bgr = frames[i][y0:y1, :].astype(np.int16)
        b, g, r = bgr[:, :, 0], bgr[:, :, 1], bgr[:, :, 2]
        gray = (r + g + b) / 3.0
        sat = np.max(bgr, axis=2) - np.min(bgr, axis=2)
        mask = (gray >= args.lo) & (gray <= args.hi) & (sat <= 22)
        n = int(mask.sum())
        if n < args.minpx:
            print(f"{i:4d} {i/30:6.2f}s  (no rect) px={n}")
            continue
        ys, xs = np.where(mask)
        left, right = int(xs.min()), int(xs.max())
        top, bottom = int(ys.min()) + y0, int(ys.max()) + y0
        print(f"{i:4d} {i/30:6.2f}s  {left:3d} {right:5d} {right-left+1:4d}  "
              f"{top:4d} {bottom:4d} {bottom-top+1:4d}  {gray[mask].mean():6.1f}  {n}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
