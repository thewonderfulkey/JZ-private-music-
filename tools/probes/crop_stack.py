"""把视频指定帧区间、指定 y 范围裁出来，逐帧竖向叠成一张带帧号的长图。

用法：
  python tools/probes/crop_stack.py <video> <out.png> --frames 10:40 --y 100:320 [--scale 2]
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("out")
    ap.add_argument("--frames", default="0:30", help="start:end（含 start，不含 end）")
    ap.add_argument("--y", default="0:200", help="裁切 y0:y1")
    ap.add_argument("--scale", type=float, default=1.0)
    ap.add_argument("--every", type=int, default=1)
    args = ap.parse_args()

    try:
        f0, f1 = [int(x) for x in args.frames.split(":")]
        y0, y1 = [int(x) for x in args.y.split(":")]
    except ValueError:
        print("bad range")
        return 2

    cap = cv2.VideoCapture(args.video)
    idx = 0
    tiles = []
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        if f0 <= idx < f1 and (idx - f0) % args.every == 0:
            tile = frame[y0:y1, :].copy()
            if args.scale != 1.0:
                tile = cv2.resize(tile, None, fx=args.scale, fy=args.scale,
                                  interpolation=cv2.INTER_NEAREST)
            bar = np.zeros((22, tile.shape[1], 3), dtype=np.uint8)
            cv2.putText(bar, f"f{idx}  {idx/30:.2f}s", (6, 16),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)
            tiles.append(np.vstack([bar, tile]))
        idx += 1
    cap.release()
    if not tiles:
        print("no frames")
        return 1
    out = np.vstack(tiles)
    cv2.imwrite(args.out, out)
    print(f"{len(tiles)} frames -> {args.out} ({out.shape[1]}x{out.shape[0]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
