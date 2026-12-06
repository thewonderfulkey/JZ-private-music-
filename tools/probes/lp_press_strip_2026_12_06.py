"""把 LP 短按/长按的高亮帧裁成对比度增强的长条，并在左右边缘画参考线。

用途：给老板看的取证图——一眼看清高亮是"整行高、只往左右长"的单层亮带。

用法：
  python tools/probes/lp_press_strip_2026_12_06.py <video> <out.png> --frames 20:35 --y 395:490
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def band_edges(gray_row, lo=15, hi=95):
    """在一条"没有文字/封面"的扫描线上找亮带：连续段、长度 >= 40px。"""
    hit = np.where((gray_row >= lo) & (gray_row <= hi))[0]
    if hit.size < 40:
        return None
    splits = np.where(np.diff(hit) > 5)[0]
    seg = max(np.split(hit, splits + 1), key=len)
    if seg[-1] - seg[0] < 40:
        return None
    return int(seg[0]), int(seg[-1])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("out")
    ap.add_argument("--frames", default="20:35")
    ap.add_argument("--y", default="395:490")
    ap.add_argument("--scan", type=int, default=-1,
                    help="扫描线在裁切图中的偏移（默认 y0+23，即行顶下方无文字处）")
    ap.add_argument("--gain", type=float, default=4.2)
    ap.add_argument("--scale", type=float, default=1.8)
    args = ap.parse_args()

    f0, f1 = [int(v) for v in args.frames.split(":")]
    y0, y1 = [int(v) for v in args.y.split(":")]
    scan = args.scan if args.scan >= 0 else min(23, (y1 - y0) - 1)

    cap = cv2.VideoCapture(args.video)
    frames = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        frames.append(f)
    cap.release()

    tiles = []
    for i in range(f0, min(f1, len(frames))):
        src = frames[i]
        crop = np.clip(src[y0:y1, :].astype(np.float32) * args.gain, 0, 255).astype(np.uint8)
        gray_row = cv2.cvtColor(src[y0:y1, :], cv2.COLOR_BGR2GRAY)[scan, :].astype(np.float32)
        edges = band_edges(gray_row)
        crop = cv2.resize(crop, None, fx=args.scale, fy=args.scale,
                          interpolation=cv2.INTER_NEAREST)
        if edges:
            for x in edges:
                xx = int(x * args.scale)
                cv2.line(crop, (xx, 0), (xx, crop.shape[0] - 1), (60, 60, 255), 1)
            width = edges[1] - edges[0] + 1
            label = (f"f{i} {i/30:.2f}s  L={edges[0]} R={edges[1]} "
                     f"W={width} ({width/540*100:.0f}%)")
        else:
            label = f"f{i} {i/30:.2f}s  -"
        bar = np.zeros((22, crop.shape[1], 3), dtype=np.uint8)
        cv2.putText(bar, label, (6, 16), cv2.FONT_HERSHEY_SIMPLEX, 0.5,
                    (255, 255, 255), 1, cv2.LINE_AA)
        tiles.append(np.vstack([bar, crop, np.zeros((4, crop.shape[1], 3), np.uint8)]))

    out = np.vstack(tiles)
    cv2.imwrite(args.out, out)
    print(f"{len(tiles)} frames -> {args.out} ({out.shape[1]}x{out.shape[0]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
