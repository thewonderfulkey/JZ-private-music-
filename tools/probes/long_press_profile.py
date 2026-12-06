"""逐帧量"长按亮区"的宽度：亮区（>=bright）与底色（wash..bright）各占多宽。

用来把 LP 的长按和我们的长按放在同一把尺子上：
- 亮区左右边缘 → 亮区宽度曲线（是不是一直在长）
- 底色覆盖范围 → 整行是不是先铺满

用法：
  python tools/probes/long_press_profile.py <video> --frames 168:216 --y 500
      [--bright 60] [--wash 20] [--bg 168]
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def span(gray_row, lo, hi):
    xs = np.where((gray_row >= lo) & (gray_row <= hi))[0]
    if xs.size < 20:
        return None
    sp = np.where(np.diff(xs) > 6)[0]
    seg = max(np.split(xs, sp + 1), key=len)
    if seg[-1] - seg[0] < 30:
        return None
    return int(seg[0]), int(seg[-1])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--frames", default="0:60")
    ap.add_argument("--y", type=int, required=True)
    ap.add_argument("--bg", type=int, default=-1, help="背景帧；给了就先减背景")
    ap.add_argument("--bright", type=int, default=60)
    ap.add_argument("--wash", type=int, default=20)
    args = ap.parse_args()

    f0, f1 = [int(v) for v in args.frames.split(":")]
    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY).astype(np.float32))
    cap.release()

    base = frames[args.bg][args.y, :] if args.bg >= 0 else np.zeros(540, np.float32)
    print("frame  time   bright(>=%d)      wash(%d..%d)      width  bright%%" % (args.bright, args.wash, args.bright))
    for i in range(f0, min(f1, len(frames))):
        row = frames[i][args.y, :] - base
        b = span(row, args.bright, 999)
        w = span(row, args.wash, args.bright - 1)
        bw = (b[1] - b[0] + 1) if b else 0
        print(f"{i:4d} {i/30:6.2f}  {('%d-%d' % b) if b else '-':15s} "
              f"{('%d-%d' % w) if w else '-':15s} {bw:4d}  {bw/540*100:5.1f}%")
    return 0


if __name__ == "__main__":
    sys.exit(main())
