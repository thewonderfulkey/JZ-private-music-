"""在录屏里找"一条行高的带子亮起来"的事件（起始帧 / 结束帧 / 行带 y 范围）。

用途：先定位按压瞬间，再用 strip / 剖面脚本细量。
判据：相邻两帧在 x 中部的行均值差 > thresh，连续高度在 lo..hi 之间。

用法：
  python tools/probes/press_event_scan.py <video> [--thresh 2.5] [--lo 24] [--hi 110]
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--thresh", type=float, default=2.5)
    ap.add_argument("--lo", type=int, default=24)
    ap.add_argument("--hi", type=int, default=110)
    ap.add_argument("--x0", type=int, default=60)
    ap.add_argument("--x1", type=int, default=480)
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.video)
    means = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        g = cv2.cvtColor(f, cv2.COLOR_BGR2GRAY)
        means.append(g[:, args.x0:args.x1].mean(axis=1).astype(np.float32))
    cap.release()
    fps = 30.0
    print(f"frames={len(means)}")

    events = []
    cur = None
    for i in range(1, len(means)):
        d = means[i] - means[i - 1]
        mask = d > args.thresh
        bands = []
        y = 40
        while y < len(mask):
            if mask[y]:
                s = y
                while y < len(mask) and mask[y]:
                    y += 1
                if args.lo <= (y - s) <= args.hi:
                    bands.append((s, y - 1, float(d[s:y].mean())))
            else:
                y += 1
        if bands:
            y0, y1, strength = max(bands, key=lambda b: b[2])
            if cur and i - cur["end"] <= 2 and abs(y0 - cur["y0"]) <= 10:
                cur["end"] = i
                cur["peak"] = max(cur["peak"], strength)
            else:
                if cur:
                    events.append(cur)
                cur = {"start": i, "end": i, "y0": y0, "y1": y1, "peak": strength}
    if cur:
        events.append(cur)

    print(f"events={len(events)}")
    for e in events:
        dur = (e["end"] - e["start"] + 1) / fps
        print(f"  {e['start']/fps:6.2f}s-{e['end']/fps:6.2f}s ({dur:4.2f}s, "
              f"{e['end']-e['start']+1:2d}f) y={e['y0']}..{e['y1']} peak={e['peak']:.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
