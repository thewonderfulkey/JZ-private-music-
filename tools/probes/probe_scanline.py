"""打印某帧在指定竖线/横线上的灰度，用来找"行卡片的真实边界"和"高亮带的边界"。

用法：
  python tools/probes/probe_scanline.py <video> --frame 4 --col 300 --rows 590:780
  python tools/probes/probe_scanline.py <video> --frame 4 --row 700 --cols 0:540
"""
from __future__ import annotations

import argparse
import sys

import cv2


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--frame", type=int, required=True)
    ap.add_argument("--col", type=int)
    ap.add_argument("--row", type=int)
    ap.add_argument("--rows", default="0:1168")
    ap.add_argument("--cols", default="0:540")
    ap.add_argument("--step", type=int, default=1)
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.video)
    idx = 0
    frame = None
    while True:
        ok, f = cap.read()
        if not ok:
            break
        if idx == args.frame:
            frame = f
            break
        idx += 1
    cap.release()
    if frame is None:
        print("frame not found")
        return 1

    def g(y, x):
        b, gg, r = frame[y, x]
        return int((int(r) + int(gg) + int(b)) / 3)

    if args.col is not None:
        a, b = [int(v) for v in args.rows.split(":")]
        prev = None
        for y in range(a, b, args.step):
            v = g(y, args.col)
            mark = ""
            if prev is not None and abs(v - prev) >= 6:
                mark = f"  <== {prev}->{v}"
            print(f"y={y:4d} {v:3d}{mark}")
            prev = v
    if args.row is not None:
        a, b = [int(v) for v in args.cols.split(":")]
        print("---")
        for x in range(a, b, args.step):
            print(f"x={x:4d} {g(args.row, x):3d}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
