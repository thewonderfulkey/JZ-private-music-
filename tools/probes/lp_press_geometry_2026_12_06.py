"""LP 点击反馈动画逐帧几何测量（2026-12-06）。

目的：回答两个问题
1. LP 的高亮是**一层**还是两层（是否存在“先高亮底、再二次扩散”的两级亮度）；
2. 扩散方向是**左右（水平）**还是**上下/径向**。

做法：
- 逐帧灰度；
- 以“按压前最后一帧”为背景，算 delta 图；
- 在按压行带内，按列求平均亮度得到水平剖面，按行求平均得到垂直剖面；
- 输出每个爆发事件的：帧号、delta 像素数、bbox（宽/高）、水平剖面左右边缘、垂直剖面上下边缘。

用法：
  python tools/probes/lp_press_geometry_2026_12_06.py <video> [--fps 30]
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def load_gray(path: str):
    cap = cv2.VideoCapture(path)
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    frames = []
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        frames.append(cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY))
    cap.release()
    return frames, fps


def bursts(diffs, thresh):
    """把连续的高差分帧聚成一个事件。"""
    events = []
    cur = None
    for i, d in enumerate(diffs):
        if d > thresh:
            if cur is None:
                cur = [i, i, d]
            else:
                cur[1] = i
                cur[2] = max(cur[2], d)
        else:
            if cur is not None:
                events.append(cur)
                cur = None
    if cur is not None:
        events.append(cur)
    return events


def profile_edges(profile, base, frac=0.5):
    """返回 delta 剖面超过峰值 frac 的区间（起, 止）。"""
    delta = profile.astype(np.float32) - base.astype(np.float32)
    peak = float(np.max(delta)) if delta.size else 0.0
    if peak <= 0.5:
        return None
    mask = delta >= peak * frac
    idx = np.where(mask)[0]
    if idx.size == 0:
        return None
    return int(idx[0]), int(idx[-1]), peak


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--fps", type=float, default=0, help="仅用于时间换算")
    ap.add_argument("--thresh", type=float, default=2.0, help="帧间平均差阈值")
    args = ap.parse_args()

    frames, fps = load_gray(args.video)
    if not frames:
        print("no frames")
        return 1
    h, w = frames[0].shape
    print(f"{w}x{h} @ {fps:.2f}fps  frames={len(frames)}  dur={len(frames)/fps:.2f}s")

    diffs = [0.0]
    for i in range(1, len(frames)):
        diffs.append(float(np.mean(np.abs(frames[i].astype(np.int16) - frames[i - 1].astype(np.int16)))))

    evs = bursts(diffs, args.thresh)
    print(f"bursts(> {args.thresh}): {len(evs)}")
    for e in evs:
        s, t, peak = e
        print(f"  {s/fps:6.2f}s - {t/fps:6.2f}s  ({t-s+1} frames, peak={peak:.2f})")

    # 每个事件：背景取事件前 2 帧，量 delta 的几何
    for e in evs:
        s, t, peak = e
        if s == 0:
            continue
        bg = frames[max(0, s - 2)]
        print(f"\n=== event {s/fps:.2f}s-{t/fps:.2f}s ===")
        span = range(s, min(t + 1, s + 40))
        for i in span:
            delta = np.abs(frames[i].astype(np.int16) - bg.astype(np.int16))
            mask = delta > 10
            ys, xs = np.where(mask)
            if ys.size < 30:
                continue
            x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
            rows = delta[y0:y1 + 1, :]
            cols = delta[y0:y1 + 1, x0:x1 + 1]
            hprof = cols.mean(axis=0)
            vprof = rows.mean(axis=1)
            he = profile_edges(hprof, np.zeros_like(hprof), 0.5)
            ve = profile_edges(vprof, np.zeros_like(vprof), 0.5)
            hs = f"{he[0]+x0}..{he[1]+x0}" if he else "-"
            vs = f"{ve[0]+y0}..{ve[1]+y0}" if ve else "-"
            print(f"  f{i:4d} {i/fps:6.2f}s n={ys.size:6d} bbox x{x0}-{x1} y{y0}-{y1} "
                  f"W={x1-x0+1:3d} H={y1-y0+1:3d} h50={hs:12s} v50={vs:12s}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
