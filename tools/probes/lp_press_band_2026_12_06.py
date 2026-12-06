"""LP 单行按压高亮：行带检测 + 宽度/亮度剖面（2026-12-06，第二版）。

第一版用全帧差分，被翻页/滚动淹没。这一版只找“一条约一行高的带子突然变亮”：

1. 逐帧灰度 → 每个 y 的横向平均亮度（只取 x 中部 60..480，避开边缘）；
2. 行差分 d(y) = mean_i(y) - mean_{i-1}(y)；取 d > +2.5 的连续段，高度 25..90px 视为候选；
3. 以事件首帧前一帧为背景，量该带内：
   - 水平剖面（按列平均 delta）→ 左/右边缘（50% 峰值）与宽度；
   - 带内中心 20% 与边缘 20% 的平均 delta → 判断“层”（中心明显高于边缘 = 两层/热斑；接近 = 一层均匀）；
   - 垂直剖面 → 高度是否恒定。

用法：
  python tools/probes/lp_press_band_2026_12_06.py <video> [--max-events 8]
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


def row_means(frame, x0=60, x1=480):
    return frame[:, x0:x1].mean(axis=1).astype(np.float32)


def find_bands(delta_row, y_min=60, y_max=1160, lo=25, hi=90, thresh=2.5):
    """返回 [(y0, y1, strength)]：连续变亮行段。"""
    mask = delta_row > thresh
    bands = []
    y = y_min
    while y < min(y_max, mask.size):
        if mask[y]:
            start = y
            while y < min(y_max, mask.size) and mask[y]:
                y += 1
            if lo <= (y - start) <= hi:
                bands.append((start, y - 1, float(delta_row[start:y].mean())))
        else:
            y += 1
    bands.sort(key=lambda b: -b[2])
    return bands


def profile_edges(prof, frac=0.5):
    peak = float(np.max(prof)) if prof.size else 0.0
    if peak <= 1.0:
        return None
    idx = np.where(prof >= peak * frac)[0]
    if idx.size == 0:
        return None
    return int(idx[0]), int(idx[-1]), peak


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--max-events", type=int, default=10)
    args = ap.parse_args()

    frames, fps = load_gray(args.video)
    if len(frames) < 3:
        print("not enough frames")
        return 1
    h, w = frames[0].shape
    print(f"{w}x{h} @ {fps:.2f}fps frames={len(frames)} dur={len(frames)/fps:.2f}s")

    means = [row_means(f) for f in frames]

    # 事件种子：帧 i 相对 i-1 出现行带变亮
    seeds = []
    for i in range(1, len(frames)):
        d = means[i] - means[i - 1]
        bands = find_bands(d)
        if bands:
            y0, y1, strength = bands[0]
            seeds.append((i, y0, y1, strength))
    # 合并相邻种子
    events = []
    for s in seeds:
        if events and s[0] - events[-1][-1][0] <= 2 and abs(s[1] - events[-1][-1][1]) < 12:
            events[-1].append(s)
        else:
            events.append([s])

    print(f"events: {len(events)}")
    shown = 0
    for ev in events:
        start = ev[0][0]
        # 取出现次数最多的行带
        counts = {}
        for s in ev:
            counts[(s[1], s[2])] = counts.get((s[1], s[2]), 0) + 1
        (y0, y1) = max(counts.items(), key=lambda kv: kv[1])[0]
        if start < 2:
            continue
        bg = frames[start - 1]
        bg_band = bg[y0:y1 + 1, :].astype(np.float32)
        print(f"\n=== event @ {start/fps:6.2f}s  band y={y0}..{y1} (h={y1-y0+1}) ===")
        last_end = start
        for i in range(start, min(start + 30, len(frames))):
            band = frames[i][y0:y1 + 1, :].astype(np.float32)
            delta = band - bg_band
            hprof = delta.mean(axis=0)
            vprof = delta.mean(axis=1)
            e = profile_edges(hprof, 0.5)
            if not e:
                break
            x0, x1, hp = e
            ve = profile_edges(vprof, 0.5)
            vy = f"{ve[0]}-{ve[1]}" if ve else "-"
            # 层判断：带内去掉两端各 15%，看中心 20% 与左右 20% 的 delta 比
            width = x1 - x0 + 1
            c0, c1 = x0 + int(width * 0.4), x0 + int(width * 0.6)
            l0, l1 = x0, x0 + int(width * 0.2)
            r0, r1 = x1 - int(width * 0.2), x1
            center = float(delta[:, c0:c1].mean())
            left = float(delta[:, l0:l1].mean())
            right = float(delta[:, r0:r1].mean())
            ratio = center / max((left + right) / 2, 0.01)
            peaks = np.percentile(hprof[hprof > 1], [50, 90]) if np.any(hprof > 1) else [0, 0]
            print(f"  f{i:4d} {i/fps:6.2f}s  W={width:3d} x{x0}-{x1}  vH={vy:8s} "
                  f"core={center:5.1f} edgeL={left:5.1f} edgeR={right:5.1f} ratio={ratio:4.2f} "
                  f"p50={peaks[0]:4.1f} p90={peaks[1]:4.1f}")
            last_end = i
        shown += 1
        if shown >= args.max_events:
            break
    return 0


if __name__ == "__main__":
    sys.exit(main())
