#!/usr/bin/env python3
"""量播放页标签行是否居中（T83 验收工具）。

用法（仓库根目录，需 Pillow + numpy）：
    python tools/dev/measure_tag_row_center.py <screenshot> --top 1630 --bottom 1730 [--threshold 75]

做法：在给定竖向带内，把亮度 > threshold 的像素当作标签胶囊/文字（深色播放页背景通常低于该值），
按列统计；取至少 5 个像素的列的最小/最大 x 作为标签行左右边界，与图片中线比较。
输出 JSON：left/right/center/image_center/delta_px/pass（|delta| <= 2px）。
仅用于验收取证，不参与产品逻辑；截图分辨率按 iPhone 15（1179x2556）验证。
"""
from __future__ import annotations

import argparse
import json
import sys

try:
    import numpy as np
    from PIL import Image
except Exception as exc:  # noqa: BLE001
    raise SystemExit(f"需要 Pillow 与 numpy：{exc}")


def measure(path: str, top: int, bottom: int, threshold: int) -> dict:
    image = Image.open(path).convert("RGB")
    array = np.asarray(image).astype(int)
    band = array[top:bottom, :, :]
    mask = band.max(axis=2) > threshold
    cols = np.where(mask.sum(axis=0) >= 5)[0]
    if len(cols) == 0:
        raise SystemExit("带内没有找到标签像素；检查 --top/--bottom 或 --threshold")
    left, right = int(cols.min()), int(cols.max())
    center = (left + right) / 2
    image_center = array.shape[1] / 2
    delta = center - image_center
    return {
        "image": path,
        "image_size": [array.shape[1], array.shape[0]],
        "band_y": [top, bottom],
        "threshold": threshold,
        "left": left,
        "right": right,
        "center": center,
        "image_center": image_center,
        "delta_px": delta,
        "pass": abs(delta) <= 2,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("image")
    parser.add_argument("--top", type=int, default=1630)
    parser.add_argument("--bottom", type=int, default=1730)
    parser.add_argument("--threshold", type=int, default=75)
    args = parser.parse_args()
    result = measure(args.image, args.top, args.bottom, args.threshold)
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
