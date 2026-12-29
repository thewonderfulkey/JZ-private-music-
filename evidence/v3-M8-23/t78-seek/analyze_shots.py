# -*- coding: utf-8 -*-
"""同刻取证分析：按 ui_content_probe.py 的 meta.shots[].capture_time，在采集音频里取 1s 窗
与参考音频做波形互相关，输出每个截屏时刻的「实际音频内容位置」。

用法：
    python analyze_shots.py --rtp x.rtp --meta x.meta.json --ref ref.flac [--search-hi 260]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
from scipy.signal import correlate, resample_poly

import analyze_probe as ap


def content_at(capture16: np.ndarray, ref16: np.ndarray, t_capture: float,
               seg_len: float = 1.0, search_lo: float = 0.0, search_hi: float = 260.0):
    a = int(t_capture * 16000)
    seg = capture16[a:a + int(seg_len * 16000)]
    if len(seg) < 8000:
        return None
    r = ref16[int(search_lo * 16000):int(search_hi * 16000)]
    c = correlate(r, seg, mode="valid")
    k = int(np.argmax(c))
    win = r[k:k + len(seg)]
    corr = float(c[k] / np.sqrt(np.sum(seg ** 2) * np.sum(win ** 2) + 1e-9))
    return k / 16000 + search_lo, corr, float(np.sqrt(np.mean(seg ** 2)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--rtp", required=True)
    p.add_argument("--meta", required=True)
    p.add_argument("--ref", required=True)
    p.add_argument("--search-hi", type=float, default=260.0)
    args = p.parse_args()
    meta = json.loads(Path(args.meta).read_text(encoding="utf-8"))
    mono, sr = ap.decode_rtp_to_array(Path(args.rtp))
    cap16 = resample_poly(mono, 16000, sr).astype(np.float32)
    ref16 = ap.load_ref(Path(args.ref))
    out = {"meta": meta, "shots": []}
    for shot in meta.get("shots", []):
        if "path" not in shot:
            continue
        got = content_at(cap16, ref16, shot["capture_time"], search_hi=args.search_hi)
        if not got:
            continue
        content, corr, rms = got
        row = {"path": shot["path"], "capture_time": shot["capture_time"],
               "content_sec": content, "corr": corr, "rms": rms}
        out["shots"].append(row)
        print(f"{Path(shot['path']).name}: capture={shot['capture_time']:.3f}s "
              f"content={content:.2f}s corr={corr:.3f} rms={rms:.4f}")
    Path(str(args.rtp)).with_suffix(".shots.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
