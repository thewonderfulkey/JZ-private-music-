#!/usr/bin/env python3
"""分析 scroll_capture.py 产出的 frames：屏幕有效更新率 + 头图宽度变化曲线（M8-18 / T52）。

用法：python evidence/v3-M8-18/scripts/analyze_scroll.py <capture-dir> [duration_seconds]

输出 analysis.json：
- frames / avg_fps（按传入时长）
- width_changes：每帧（变化帧）的 art_w
- changed_frames：整屏（列表区域）发生更新的帧数；相邻「静止帧」比例 → 有效更新率
- active_window：从第一次整屏变化到最后一次（滚动 + 回弹）的帧区间，统计该区间内「有变化帧 / 总帧」
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2
import numpy as np


def main() -> int:
    d = Path(sys.argv[1])
    duration = float(sys.argv[2]) if len(sys.argv) > 2 else None
    files = sorted((d / "frames").glob("*.png"))
    if not files:
        print("no frames")
        return 1
    imgs = []
    for f in files:
        g = cv2.imread(str(f), cv2.IMREAD_GRAYSCALE)
        imgs.append(cv2.GaussianBlur(g, (5, 5), 0))
    h, w = imgs[0].shape
    # 观察区域：避开状态栏，覆盖头部 + 列表（y 8%..88%）
    y0, y1 = int(0.08 * h), int(0.88 * h)
    diffs = [0.0]
    for i in range(1, len(imgs)):
        a = imgs[i - 1][y0:y1].astype(np.float32)
        b = imgs[i][y0:y1].astype(np.float32)
        diffs.append(float(np.abs(a - b).mean()))
    changed = [i for i, v in enumerate(diffs) if v > 0.25]
    rows = json.loads((d / "measurements.json").read_text(encoding="utf-8"))
    widths = [r["art_w"] for r in rows]
    width_changes = [i for i in range(1, len(widths)) if widths[i] != widths[i - 1]]
    # 动态窗口：第一次到最后一帧有整屏变化
    active = (min(changed), max(changed)) if changed else (0, 0)
    span = max(1, active[1] - active[0] + 1)
    active_changed = [i for i in changed if active[0] <= i <= active[1]]
    fps = (len(files) / duration) if duration else None
    result = {
        "frames": len(files),
        "duration_s": duration,
        "avg_fps": round(fps, 2) if fps else None,
        "active_window_frames": [active[0], active[1]],
        "active_span_frames": span,
        "active_changed_frames": len(active_changed),
        "active_update_ratio": round(len(active_changed) / span, 3),
        "active_effective_hz": round(len(active_changed) / (span / fps), 2) if fps else None,
        "whole_changed_frames": len(changed),
        "width_change_frames": len(width_changes),
        "width_values_at_changes": [widths[i] for i in width_changes],
        "distinct_widths": sorted(set(widths)),
        "max_consecutive_static_frames": max(
            [0] + [b - a - 1 for a, b in zip([0] + changed, changed + [len(files)])] ),
    }
    (d / "analysis.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n",
                                     encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
