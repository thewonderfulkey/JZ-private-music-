# -*- coding: utf-8 -*-
"""TIMER 音频证据分析：解码 pymobiledevice3 start-audio-stream 的 RTP 文件（4 字节长度前缀 + RTP），
统计每 1 秒 RMS/峰值，用于证明「播放中有声 / 定时停后数字静音」。

用法：
    python timer_audio_analyze.py <in.rtp> [out.json]
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from pymobiledevice3.remote.core_device.aac_eld import AACELDDecoder, AAC_ELD_ASC_48K_STEREO_480
from pymobiledevice3.remote.core_device.rtp import rtp_payload

SR = 48000


def decode_rtp(path: Path) -> tuple[np.ndarray, int]:
    data = path.read_bytes()
    off = 0
    decoder = AACELDDecoder(AAC_ELD_ASC_48K_STEREO_480)
    chunks = []
    audio_packets = 0
    while off + 4 <= len(data):
        length = int.from_bytes(data[off:off + 4], "big")
        off += 4
        packet = data[off:off + length]
        off += length
        if len(packet) < 12 or (packet[1] & 0x7F) != 101:
            continue
        payload = rtp_payload(packet)
        if not payload:
            continue
        try:
            out = decoder.decode(payload)
        except Exception:  # noqa: BLE001
            continue
        if out:
            chunks.append(out)
            audio_packets += 1
    raw = b"".join(chunks)
    stereo = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    mono = stereo.reshape(-1, 2).mean(axis=1) if stereo.size % 2 == 0 else stereo
    return mono, audio_packets


def rms_windows(x: np.ndarray, seconds: int = 1) -> list[dict]:
    out = []
    win = SR * seconds
    for i in range(0, max(1, len(x) - win + 1), win):
        seg = x[i:i + win]
        out.append({
            "from": i / SR,
            "to": (i + len(seg)) / SR,
            "rms": round(float(np.sqrt(np.mean(seg ** 2))), 6),
            "peak": round(float(np.max(np.abs(seg))), 6),
        })
    return out


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: timer_audio_analyze.py <in.rtp> [out.json]")
        return 2
    rtp = Path(sys.argv[1])
    mono, packets = decode_rtp(rtp)
    summary = {
        "rtp": str(rtp),
        "audio_packets": packets,
        "decoded_seconds": round(mono.size / SR, 3),
        "overall_rms": round(float(np.sqrt(np.mean(mono ** 2))), 6) if mono.size else 0.0,
        "overall_peak": round(float(np.max(np.abs(mono))), 6) if mono.size else 0.0,
        "windows": rms_windows(mono),
    }
    if len(sys.argv) >= 3:
        Path(sys.argv[2]).write_text(json.dumps(summary, ensure_ascii=False, indent=2),
                                     encoding="utf-8")
    print(json.dumps({k: summary[k] for k in
                      ("audio_packets", "decoded_seconds", "overall_rms", "overall_peak")},
                     ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
