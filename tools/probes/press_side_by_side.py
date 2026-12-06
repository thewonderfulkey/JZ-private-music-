"""把 LP 与我们的按压帧按同一高度并排，用来肉眼比对"圆角 + 铺开形状"。

用法：
  python tools/probes/press_side_by_side.py <LP视频> <我们的视频> <out.png>
      --lp "22,23,24" --our "5,6,7" --lp-y 395:490 --our-y 600:770
"""
from __future__ import annotations

import argparse
import sys

import cv2
import numpy as np


def load(path):
    cap = cv2.VideoCapture(path)
    out = []
    while True:
        ok, f = cap.read()
        if not ok:
            break
        out.append(f)
    cap.release()
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("lp")
    ap.add_argument("ours")
    ap.add_argument("out")
    ap.add_argument("--lp-frames", default="22,23,24")
    ap.add_argument("--our-frames", default="5,6,7")
    ap.add_argument("--lp-y", default="395:490")
    ap.add_argument("--our-y", default="600:770")
    ap.add_argument("--gain", type=float, default=2.4)
    args = ap.parse_args()

    lpf = load(args.lp)
    our = load(args.ours)
    lp_ids = [int(x) for x in args.lp_frames.split(",")]
    our_ids = [int(x) for x in args.our_frames.split(",")]
    ly0, ly1 = [int(v) for v in args.lp_y.split(":")]
    oy0, oy1 = [int(v) for v in args.our_y.split(":")]

    rows = []
    for lid, oid in zip(lp_ids, our_ids):
        a = lpf[lid][ly0:ly1, :]
        b = our[oid][oy0:oy1, :]
        # 统一到同样高度
        h = 200
        a = cv2.resize(a, (int(a.shape[1] * h / a.shape[0]), h), interpolation=cv2.INTER_NEAREST)
        b = cv2.resize(b, (int(b.shape[1] * h / b.shape[0]), h), interpolation=cv2.INTER_NEAREST)
        pad = np.zeros((h, 8, 3), np.uint8)
        row = np.hstack([a, pad, b])
        row = np.clip(row.astype(np.float32) * args.gain, 0, 255).astype(np.uint8)
        bar = np.zeros((22, row.shape[1], 3), np.uint8)
        cv2.putText(bar, f"LP f{lid}  |  ours f{oid}", (6, 16),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)
        rows.append(np.vstack([bar, row, np.zeros((6, row.shape[1], 3), np.uint8)]))

    out = np.vstack(rows)
    cv2.imwrite(args.out, out)
    print("ok", out.shape)
    return 0


if __name__ == "__main__":
    sys.exit(main())
