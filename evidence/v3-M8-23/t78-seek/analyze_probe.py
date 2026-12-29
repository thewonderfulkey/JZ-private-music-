# -*- coding: utf-8 -*-
"""分析 seek 探针：RTP → wav，找首个有声时刻，对参考 FLAC 求内容位置，算点击播放时真实落点。

用法：
    python analyze_probe.py --rtp <x.rtp> --meta <x.meta.json> --ref <ref.flac> [--ui 37.0]
"""
from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path

import numpy as np
from scipy.signal import correlate, resample_poly


def decode_rtp_to_array(rtp: Path):
    from pymobiledevice3.remote.core_device.aac_eld import AACELDDecoder, AAC_ELD_ASC_48K_STEREO_480
    from pymobiledevice3.remote.core_device.rtp import rtp_payload
    data = rtp.read_bytes()
    off = 0
    decoder = AACELDDecoder(AAC_ELD_ASC_48K_STEREO_480)
    chunks = []
    while off + 4 <= len(data):
        length = int.from_bytes(data[off:off + 4], "big")
        off += 4
        packet = data[off:off + length]
        off += length
        payload = rtp_payload(packet)
        if not payload:
            continue
        try:
            out = decoder.decode(payload)
        except Exception:  # noqa: BLE001
            continue
        if out:
            chunks.append(out)
    raw = b"".join(chunks)
    stereo = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    mono = stereo.reshape(-1, 2).mean(axis=1) if stereo.size % 2 == 0 else stereo
    return mono, 48000


def load_ref(path: Path):
    import imageio_ffmpeg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    proc = subprocess.run([ff, "-v", "error", "-i", str(path), "-ac", "1", "-ar", "16000",
                           "-f", "f32le", "-"], capture_output=True)
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.decode(errors="ignore")[:200])
    return np.frombuffer(proc.stdout, dtype=np.float32).copy()


def content_at(capture16: np.ndarray, ref16: np.ndarray, t_capture: float,
               seg_len: float = 1.5, search_lo: float = 0.0, search_hi: float = 70.0):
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
    p.add_argument("--ui", type=float, default=None)
    args = p.parse_args()
    meta = json.loads(Path(args.meta).read_text())
    mono, sr = decode_rtp_to_array(Path(args.rtp))
    cap16 = resample_poly(mono, 16000, sr).astype(np.float32)
    ref16 = load_ref(Path(args.ref))
    # 首个连续 50ms 有声窗口（阈值 -45 dBFS）
    win = 800
    onset = None
    for i in range(0, max(0, len(cap16) - win), 400):
        if float(np.sqrt(np.mean(cap16[i:i + win] ** 2))) > 0.006:
            onset = i / 16000
            break
    if onset is None:
        print("no onset")
        return
    delay = meta["delay_actual"]
    print(f"capture_dur={len(cap16)/16000:.2f}s onset={onset:.3f}s "
          f"tap_delay={delay:.3f}s packets={meta['packets']}")
    results = []
    for delta in (0.05, 0.6, 1.6, 2.6, 3.6, 4.6):
        t = onset + delta
        got = content_at(cap16, ref16, t)
        if not got:
            continue
        content, corr, rms = got
        # 点击播放时刻（capture 时间轴 = delay）的内容位置
        landing = content - (t - delay)
        results.append((delta, content, corr, rms, landing))
        print(f"  t=onset+{delta:.2f} content={content:.2f}s corr={corr:.3f} rms={rms:.4f} "
              f"=> landing={landing:.2f}s")
    best = max(results, key=lambda x: x[2])
    print(f"RESULT content_at_onset={best[1]:.2f}s corr={best[2]:.3f} "
          f"landing={best[4]:.2f}s" + (f" ui_target={args.ui:.2f}s "
          f"delta={best[4]-args.ui:+.2f}s" if args.ui is not None else ""))
    out = {"meta": meta, "onset_sec": onset,
           "content_at_onset": best[1], "corr": best[2], "landing_sec": best[4],
           "ui_target": args.ui,
           "delta_sec": None if args.ui is None else best[4] - args.ui,
           "samples": [{"offset": r[0], "content": r[1], "corr": r[2],
                        "rms": r[3], "landing": r[4]} for r in results]}
    Path(str(args.rtp)).with_suffix(".analysis.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
